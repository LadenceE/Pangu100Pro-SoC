/* ============================================================
 * RV32I 核 testbench
 *
 * 适配 riscv-tests 的约定：
 *   测试结束时会执行
 *       sw TESTNUM, tohost, t5
 *       sw zero,   tohost+4, t5
 *   即"先写结果，再写高半字 0 表示这是最终值"。
 *   本 TB 监测对 tohost+4 的写，一旦发生就读 tohost：
 *       tohost == 1  -> PASS
 *       tohost >  1  -> FAIL，值是失败的测试编号
 *
 * 运行： vvp build/sim/tb_rv32i_core.vvp +HEX=build/riscv-tests/rv32ui-p-add.hex
 * ============================================================ */

`timescale 1ns / 1ps
`default_nettype none

module tb_rv32i_core #(
    /* 1 = 五级流水线（主实现），0 = 单周期基线。
       由编译期 -Ptb_rv32i_core.IMPL=<n> 指定。 */
    parameter int IMPL = 1
);

  localparam logic        [31:0] BASE           = 32'h8000_0000;
  localparam int unsigned        MEM_BYTES      = 64 * 1024;
  // tohost 的地址不能硬编码！
  // riscv-tests 的 link.ld 是 `. = ALIGN(0x1000); .tohost : ...`，
  // 一旦 .text.init 超过 0x1000 字节，tohost 就会被推到 0x8000_2000
  // （rv32ui-p-ld_st 的 .text.init = 0x103c 就是这种情况）。
  // 因此由 scripts/run_riscv_tests.sh 从 ELF 符号表读出，用 +TOHOST= 传入。
  localparam logic        [31:0] TOHOST_DEFAULT = BASE + 32'h1000;
  logic [31:0] tohost;
  localparam int unsigned MAX_CYCLES = 500_000;

  logic clk = 1'b0;
  logic rst_n = 1'b0;

  /* 核 <-> 存储 */
  logic [31:0] imem_addr, imem_rdata;
  logic imem_error;
  logic [31:0] dmem_addr, dmem_rdata;
  logic [63:0] dmem_wdata;
  logic dmem_we, dmem_error;
  logic [ 7:0] dmem_be;

  logic [31:0] dbg_pc;
  logic dbg_commit, dbg_trap;

  string              hex_path;
  string              test_name;

  logic               done = 1'b0;
  logic        [31:0] result = 32'h0;
  int unsigned        n = 0;

  /* 冒险事件计数（阶段 3 验收：证明 load-use 停顿与分支冲刷确实发生） */
  int unsigned        cnt_load_use = 0;
  int unsigned        cnt_flush = 0;
  int unsigned        cnt_redirect = 0;
  int unsigned        cnt_retire = 0;
  logic               metrics_en = 1'b0;
  int unsigned        metrics_arg = 0;

  mem_async #(
      .MEM_BYTES(MEM_BYTES),
      .BASE     (BASE)
  ) u_mem (
      .clk    (clk),
      .i_addr (imem_addr),
      .i_rdata(imem_rdata),
      .i_error(imem_error),
      .d_addr (dmem_addr),
      .d_we   (dmem_we),
      .d_be   (dmem_be),
      .d_wdata(dmem_wdata),
      .d_rdata(dmem_rdata),
      .d_error(dmem_error)
  );

  /* 中断源：可编程定时器 + 外部中断电平。
     +IRQ_AT=<n> / +IRQ_EXT=<n>：第 n 个周期起拉高（0 = 不拉）。
     这样不用额外外设就能测中断路径。 */
  logic        irq_timer = 1'b0;
  logic        irq_ext = 1'b0;
  int unsigned irq_at = 0;
  int unsigned irq_ext_at = 0;
  int unsigned irq_dbg_arg = 0;
  logic        irq_dbg_en = 1'b0;
  int unsigned cyc_win = 0;
  int unsigned cyc_win_n = 0;
  int unsigned cyc_cnt = 0;

  always_ff @(posedge clk) begin
    if (rst_n) begin
      cyc_cnt <= cyc_cnt + 1;
      if (irq_at != 0 && cyc_cnt >= irq_at) irq_timer <= 1'b1;
      if (irq_ext_at != 0 && cyc_cnt >= irq_ext_at) irq_ext <= 1'b1;
    end
  end

  rv32i_core #(
      .PIPELINED(IMPL != 0)
  ) u_core (
      .clk        (clk),
      .rst_n      (rst_n),
      .imem_addr  (imem_addr),
      .imem_rdata (imem_rdata),
      .imem_error (imem_error),
      .dmem_addr  (dmem_addr),
      .dmem_we    (dmem_we),
      .dmem_be    (dmem_be),
      .dmem_wdata (dmem_wdata),
      .dmem_rdata (dmem_rdata),
      .dmem_error (dmem_error),
      .irq_timer_i(irq_timer),
      .irq_ext_i  (irq_ext),
      .dbg_pc     (dbg_pc),
      .dbg_commit (dbg_commit),
      .dbg_trap   (dbg_trap)
  );

  always #5 clk = ~clk;

  /* ============================================================
   * 环形 trace：只保留最后 TRACE_DEPTH 条，失败时打印回溯
   * （比全量 trace 有用得多——失败点通常在末尾几拍）
   * ============================================================ */
  localparam int unsigned TRACE_DEPTH = 256;

  logic        [31:0] tr_pc      [TRACE_DEPTH];
  logic        [31:0] tr_inst    [TRACE_DEPTH];
  logic               tr_trap    [TRACE_DEPTH];
  logic               tr_we      [TRACE_DEPTH];
  logic        [ 4:0] tr_rd      [TRACE_DEPTH];
  logic        [31:0] tr_wd      [TRACE_DEPTH];

  int unsigned        tr_cnt = 0;

  always_ff @(posedge clk) begin
    if (rst_n && !done) begin
      tr_pc[tr_cnt%TRACE_DEPTH] <= dbg_pc;
      tr_inst[tr_cnt%TRACE_DEPTH] <= imem_rdata;
      tr_trap[tr_cnt%TRACE_DEPTH] <= dbg_trap;
      tr_cnt <= tr_cnt + 1;
    end
  end

  task automatic dump_trace();
    int unsigned n_show;
    int unsigned base;
    n_show = (tr_cnt < TRACE_DEPTH) ? tr_cnt : TRACE_DEPTH;
    base   = tr_cnt - n_show;
    $display("  --- 失败前最后 %0d 条 ---", n_show);
    for (int unsigned i = 0; i < n_show; i++) begin
      int unsigned k;
      k = (base + i) % TRACE_DEPTH;
      $display("    PC=%08x I=%08x%s", tr_pc[k], tr_inst[k], tr_trap[k] ? "  <TRAP>" : "");
    end
  endtask

  /* 失败时打印寄存器堆快照：定位"哪个寄存器值不对"最直接。
     u_dut 在 generate 块里，层次路径依实现而不同，故两边各写一份。 */
  generate
    if (IMPL != 0) begin : g_dbg
      /* 中断触发日志（+IRQ_DBG=1）：看每次 take 的 PC / cause / 目标 */
      logic irq_dbg;
      assign irq_dbg = irq_dbg_en;

      /* 按周期窗口的全量 trace（+CYC_WIN=<起始周期> +CYC_N=<条数>）:
     环缓冲只有 256 条，长跑时看不到关键窗口 */
      always_ff @(posedge clk) begin
        if (rst_n && cyc_win != 0 && cyc_cnt >= cyc_win && cyc_cnt < cyc_win + cyc_win_n)
          $display(
              "  [C%0d] PC=%08x I=%08x v=%b trap=%b",
              cyc_cnt,
              dbg_pc,
              imem_rdata,
              u_core.g_pipe.u_dut.id_valid_q,
              dbg_trap
          );
      end


      always_ff @(posedge clk) begin
        if (rst_n && irq_dbg && u_core.g_pipe.u_dut.int_take)
          $display(
              "  [IRQ] cyc=%0d epc=%08x cause=%0d target=%08x (IF=%08x EX=%08x ID=%08x)",
              cyc_cnt,
              u_core.g_pipe.u_dut.int_epc,
              u_core.g_pipe.u_dut.irq_cause,
              u_core.g_pipe.u_dut.irq_target,
              u_core.g_pipe.u_dut.pc_q,
              u_core.g_pipe.u_dut.ex_pc_q,
              u_core.g_pipe.u_dut.id_pc_q
          );
      end

      always_ff @(posedge clk) begin
        if (rst_n && metrics_en) begin
          if (u_core.g_pipe.u_dut.load_use_stall) cnt_load_use <= cnt_load_use + 1;
          if (u_core.g_pipe.u_dut.flush_ifid) cnt_flush <= cnt_flush + 1;
          if (u_core.g_pipe.u_dut.ex_do_redirect) cnt_redirect <= cnt_redirect + 1;
          if (u_core.g_pipe.u_dut.wb_valid_q) cnt_retire <= cnt_retire + 1;
        end
      end

      task automatic dump_regs();
        $display("  --- 寄存器堆 ---");
        for (int unsigned i = 1; i < 32; i++) begin
          $write("    x%-2d=%08x", i, u_core.g_pipe.u_dut.u_regfile.regs[i]);
          if (i % 4 == 0) $write("\n");
        end
        $write("\n");
        $display("    mcause=%08x  mepc=%08x  mtvec=%08x", u_core.g_pipe.u_dut.u_csr.mcause_q,
                 u_core.g_pipe.u_dut.u_csr.mepc_q, u_core.g_pipe.u_dut.u_csr.mtvec_q);
      endtask
    end else begin : g_dbg
      task automatic dump_regs();
        $display("  --- 寄存器堆 ---");
        for (int unsigned i = 1; i < 32; i++) begin
          $write("    x%-2d=%08x", i, u_core.g_single.u_dut.u_regfile.regs[i]);
          if (i % 4 == 0) $write("\n");
        end
        $write("\n");
        $display("    mcause=%08x  mepc=%08x  mtvec=%08x", u_core.g_single.u_dut.u_csr.mcause_q,
                 u_core.g_single.u_dut.u_csr.mepc_q, u_core.g_single.u_dut.u_csr.mtvec_q);
      endtask
    end
  endgenerate

  /* 存储日志（+TRACE_STORE=1 打开）：排查"写没落盘"类问题 */
  logic        trace_store = 1'b0;
  int unsigned trace_store_en = 0;
  always_ff @(posedge clk) begin
    if (rst_n && trace_store && dmem_we)
      $display("  STORE addr=%08x be=%02b data=%016x", dmem_addr, dmem_be, dmem_wdata);
  end

  /* 完成检测：对 tohost+4 的写表示"结果已定" */
  always_ff @(posedge clk) begin
    if (rst_n && !done && dmem_we && (dmem_addr == (tohost + 32'd4))) begin
      done   <= 1'b1;
      result <= u_mem.peek(tohost);
    end
  end

  initial begin
    if (!$value$plusargs("HEX=%s", hex_path)) begin
      $display("FATAL: 缺少 +HEX=<path> 参数");
      $fatal(1);
    end

    if ($value$plusargs("IRQ_AT=%d", irq_at));
    if ($value$plusargs("CYC_WIN=%d", cyc_win));
    if ($value$plusargs("CYC_N=%d", cyc_win_n));
    if ($value$plusargs("IRQ_DBG=%d", irq_dbg_arg)) begin
      irq_dbg_en = (irq_dbg_arg != 0);
    end
    if ($value$plusargs("IRQ_EXT=%d", irq_ext_at));

    if ($value$plusargs("METRICS=%d", metrics_arg)) begin
      metrics_en = (metrics_arg != 0);
    end

    if ($value$plusargs("TRACE_STORE=%d", trace_store_en)) begin
      trace_store = (trace_store_en != 0);
    end

    tohost = TOHOST_DEFAULT;
    if ($value$plusargs("TOHOST=%d", tohost));  // 有则覆盖

    /* 取文件名当测试名，便于批量脚本汇总 */
    test_name = hex_path;
    for (int i = 0; i < hex_path.len(); i++) begin
      if (hex_path[i] == "/") test_name = hex_path.substr(i + 1, hex_path.len() - 1);
    end

    u_mem.load_hex(hex_path);

    /* 复位：低有效，保持 4 个周期 */
    rst_n = 1'b0;
    repeat (4) @(posedge clk);
    @(negedge clk);
    rst_n = 1'b1;

    /* 跑到结束或超时（#1 让 NBA 更新可见，避免与 always_ff 竞争） */
    while (!done && n < MAX_CYCLES) begin
      @(posedge clk);
      #1;
      n++;
    end

    if (!done) begin
      $display("RESULT %s : TIMEOUT  最后PC=0x%08x  已跑 %0d 周期", test_name, dbg_pc, n);
      dump_trace();
      g_dbg.dump_regs();
      $fatal(1);
    end

    if (metrics_en) begin
      $display("METRICS load_use_stall=%0d  flush=%0d  redirect=%0d  retire=%0d", cnt_load_use,
               cnt_flush, cnt_redirect, cnt_retire);
    end

    if (result == 32'd1) begin
      $display("RESULT %s : PASS  (%0d 周期)", test_name, n);
    end else begin
      $display("RESULT %s : FAIL  tohost=%0d (0x%08x)  (%0d 周期)", test_name, result, result, n);
      dump_trace();
      g_dbg.dump_regs();
      $fatal(1);
    end

    $finish;
  end

endmodule

`default_nettype wire
