/* ============================================================
 * 阶段 0：仿真流程冒烟测试
 *
 * 此时 CPU 尚未实现（rtl/ 仍为空），本测试**不验证 CPU 功能**，
 * 只验证仿真链路是通的：
 *
 *   1. hex 镜像能被存储模型正确装载
 *   2. 复位向量处是一条真实指令（非全 0 / 非全 1）
 *   3. .tohost 落在 RAM 内且初值为 0
 *   4. 指令端口同步读时序正确（1 周期延迟）
 *   5. 数据端口字节使能写入正确
 *
 * 对应 docs/PLAN.md 阶段 0 的"仿真流程贯通"验收。
 * 真正的 CPU 功能测试从阶段 1 开始，见 sim/tb/ 后续新增文件。
 *
 * 运行： make sim
 * ============================================================ */

`timescale 1ns / 1ps
`default_nettype none

module tb_flow_smoke;

  localparam logic        [31:0] BASE      = 32'h8000_0000;
  localparam int unsigned        MEM_BYTES = 64 * 1024;

  // 字节使能写测试用的临时地址：RAM 末端向下 8KB，位于栈窗口
  //（末端向下 4KB）之外。校验前会先清零，故结果与镜像内容无关。
  localparam logic        [31:0] SCRATCH   = BASE + 32'(MEM_BYTES) - 32'h2000;

  logic         clk = 1'b0;

  logic         i_en = 1'b0;
  logic  [31:0] i_addr = BASE;
  logic  [31:0] i_rdata;

  logic         d_en = 1'b0;
  logic         d_we = 1'b0;
  logic  [ 3:0] d_be = 4'hF;
  logic  [31:0] d_addr = BASE;
  logic  [31:0] d_wdata = 32'h0;
  logic  [31:0] d_rdata;

  int           errors = 0;
  string        hex_path;
  logic  [31:0] w;

  mem_model #(
      .MEM_BYTES(MEM_BYTES),
      .BASE     (BASE)
  ) dut (
      .clk    (clk),
      .i_en   (i_en),
      .i_addr (i_addr),
      .i_rdata(i_rdata),
      .d_en   (d_en),
      .d_we   (d_we),
      .d_be   (d_be),
      .d_addr (d_addr),
      .d_wdata(d_wdata),
      .d_rdata(d_rdata)
  );

  always #5 clk = ~clk;

  initial begin
    $display("==============================================");
    $display(" 阶段0 仿真流程冒烟测试");
    $display("==============================================");

    if (!$value$plusargs("HEX=%s", hex_path)) begin
      $display("FATAL: 缺少 +HEX=<path> 参数");
      $fatal(1);
    end
    $display("  HEX        = %s", hex_path);
    $display("  BASE       = 0x%08x", BASE);

    dut.load_hex(hex_path);
    $display("  镜像已装载");

    /* --- 1. 复位向量 --- */
    w = dut.peek(BASE);
    $display("  [0x%08x] = 0x%08x", BASE, w);
    if (w === 32'h0000_0000 || w === 32'hffff_ffff) begin
      $display("  FAIL 复位向量为空，hex 可能没装载成功");
      errors++;
    end else begin
      $display("  OK   复位向量非空");
    end

    /* --- 2. tohost 初值 --- */
    w = dut.tohost_addr();
    $display("  [0x%08x] = 0x%08x  (.tohost)", w, dut.peek(w));
    if (dut.peek(w) !== 32'h0000_0000) begin
      $display("  FAIL .tohost 初值应为 0");
      errors++;
    end else begin
      $display("  OK   .tohost 初值为 0");
    end

    /* --- 3. 前 8 条指令 --- */
    $display("  --- 镜像前 8 个字（应为合法 RV32I） ---");
    for (int unsigned k = 0; k < 8; k++) begin
      $display("    [%0d] 0x%08x", k, dut.peek(BASE + 32'(4 * k)));
    end

    /* --- 4. 指令端口同步读时序 --- */
    i_en   = 1'b1;
    i_addr = BASE;
    @(posedge clk);
    #1;
    if (i_rdata !== dut.peek(BASE)) begin
      $display("  FAIL 指令端口同步读时序不符，得到 0x%08x", i_rdata);
      errors++;
    end else begin
      $display("  OK   指令端口同步读正常 (0x%08x)", i_rdata);
    end

    /* --- 5. 字节使能写 ---
       注意：必须**先用全字写清零**再校验，不能假设该地址初值为 0。
       SCRATCH 取 RAM 末端之下、栈窗口（_stack_top 向下 4KB）之外，
       但即便镜像将来长到这里，先清零也保证结果与镜像内容无关。
       （曾经这里直接假设高半字为 0，hello 侥幸通过、coremark 就失败。） */
    d_en   = 1'b1;
    d_we   = 1'b1;
    d_addr = SCRATCH;

    /* 5a. 全字清零 */
    d_be    = 4'hF;
    d_wdata = 32'h0000_0000;
    @(posedge clk);
    #1;
    w = dut.peek(SCRATCH);
    if (w !== 32'h0000_0000) begin
      $display("  FAIL 全字写清零失败，得到 0x%08x", w);
      errors++;
    end else begin
      $display("  OK   全字写清零 (0x%08x)", w);
    end

    /* 5b. 低半字使能 */
    d_be    = 4'b0011;
    d_wdata = 32'hDEAD_BEEF;
    @(posedge clk);
    #1;
    w = dut.peek(SCRATCH);
    if (w !== 32'h0000_BEEF) begin
      $display("  FAIL 低半字使能写异常，得到 0x%08x（期望 0x0000beef）", w);
      errors++;
    end else begin
      $display("  OK   低半字使能写 (0x%08x)", w);
    end

    /* 5c. 高半字使能：验证另一半字节通道，且不清掉 5b 的结果 */
    d_be    = 4'b1100;
    d_wdata = 32'h1234_5678;
    @(posedge clk);
    #1;
    w = dut.peek(SCRATCH);
    if (w !== 32'h1234_BEEF) begin
      $display("  FAIL 高半字使能写异常，得到 0x%08x（期望 0x1234beef）", w);
      errors++;
    end else begin
      $display("  OK   高半字使能写 (0x%08x)", w);
    end

    /* 5d. 单字节使能：最高字节 */
    d_be    = 4'b1000;
    d_wdata = 32'hAA00_0000;
    @(posedge clk);
    #1;
    w = dut.peek(SCRATCH);
    if (w !== 32'hAA34_BEEF) begin
      $display("  FAIL 单字节使能写异常，得到 0x%08x（期望 0xaa34beef）", w);
      errors++;
    end else begin
      $display("  OK   单字节使能写 (0x%08x)", w);
    end

    /* --- 汇总 --- */
    $display("----------------------------------------------");
    if (errors == 0) begin
      $display(" *** 仿真流程冒烟测试 PASS ***");
    end else begin
      $display(" *** 仿真流程冒烟测试 FAIL（%0d 项）***", errors);
      $fatal(1);
    end
    $display("==============================================");
    $finish;
  end

endmodule

`default_nettype wire
