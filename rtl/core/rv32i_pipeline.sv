/* ============================================================
 * RV32I 五级流水线核（IF / ID / EX / MEM / WB）
 *
 * 单发射、顺序执行。语义与 rv32i_single.sv 一致，
 * 目标是同一套 riscv-tests 在两个实现上都全 PASS。
 *
 * 冒险处理：
 *   - 数据前递：EX/MEM -> EX、MEM/WB -> EX（EX/MEM 优先）
 *   - load-use 停顿：load 在 EX、消费者在 ID 时停一拍
 *   - 控制冲刷：分支/跳转在 EX 解析，错误路径的 IF/ID 与 ID/EX 作废
 *   - 异常：指令类异常在 EX 判定，访存访问 fault 在 MEM 判定（更老，优先）
 *
 * 几个刻意的设计选择：
 *   1. **CSR 的读和写都放在 EX**。这样相邻两条 CSR 指令之间天然没有 RAW
 *      冒险 —— 前一条在 EX 末尾写入，后一条下一拍在 EX 读，看到的是新值。
 *      若把 CSR 写放到 MEM/WB，`csrw mepc; csrr x, mepc` 这类序列会读到旧值。
 *   2. **分支在 EX 解析**（而不是 ID）：代价是 taken 时冲刷 2 条指令，
 *      好处是分支条件直接复用前递后的操作数，不必在 ID 再搭一套旁路比较。
 *   3. **bubble 用 valid 位表示**，而不是靠清空全部控制信号 ——
 *      后者漏掉任何一位都会变成"幽灵写回"。valid 位更不容易出错。
 *   4. EX/MEM 的前递源**排除 load**：load 在 EX 的 ALU 结果是地址不是数据，
 *      靠 load-use 停顿把它推到 MEM/WB 再前递。
 * ============================================================ */

`include "rv32i_defs.svh"

module rv32i_pipeline (
    input logic clk,
    input logic rst_n,

    /* ---- 指令端口（组合读）---- */
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    input  logic        imem_error,

    /* ---- 数据端口 ---- */
    output logic [31:0] dmem_addr,
    output logic        dmem_we,
    output logic [ 7:0] dmem_be,
    output logic [63:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_error,

    /* ---- 中断请求（来自平台外设）---- */
    input logic irq_timer_i,
    input logic irq_ext_i,

    /* ---- 观测 ---- */
    output logic [31:0] dbg_pc,
    output logic        dbg_commit,
    output logic        dbg_trap
);

  /* ============================================================
   * 0. 全部流水线寄存器声明（先声明后使用，避免隐式 wire）
   * ============================================================ */

  /* IF */
  logic [31:0] pc_q, pc_next;

  /* IF/ID */
  logic [31:0] id_pc_q, id_inst_q;
  logic id_valid_q, id_imem_err_q;

  /* ID/EX */
  logic [31:0] ex_pc_q, ex_inst_q, ex_rs1_val_q, ex_rs2_val_q, ex_imm_q;
  logic [4:0] ex_rs1_q, ex_rs2_q, ex_rd_q, ex_alu_op_q;
  logic ex_opa_sel_q, ex_opb_sel_q, ex_reg_we_q;
  logic [1:0] ex_wb_sel_q;
  logic ex_mem_read_q, ex_mem_write_q, ex_mem_unsigned_q;
  logic [1:0] ex_mem_size_q;
  logic [2:0] ex_branch_op_q;
  logic ex_jump_q, ex_jump_reg_q;
  logic [ 1:0] ex_csr_op_q;
  logic [11:0] ex_csr_addr_q;
  logic        ex_csr_uimm_q;
  logic ex_is_ecall_q, ex_is_ebreak_q, ex_is_mret_q;
  logic ex_illegal_q, ex_imem_err_q, ex_valid_q;

  /* EX/MEM */
  logic [31:0] mem_pc_q, mem_alu_y_q, mem_csr_rdata_q;
  /* 存储数据必须是 64 位：非对齐的 SW 会跨越字边界，
     高 32 位是落到下一个字的那部分（与 dmem_be 的 8 位窗口对应）。 */
  logic [63:0] mem_store_data_q;
  logic [ 7:0] mem_store_be_q;
  logic [ 4:0] mem_rd_q;
  logic mem_reg_we_q, mem_mem_read_q, mem_mem_write_q, mem_mem_unsigned_q;
  logic [1:0] mem_mem_size_q, mem_wb_sel_q, mem_csr_op_q;
  logic mem_valid_q;

  /* MEM/WB */
  logic [31:0] wb_alu_y_q, wb_load_data_q, wb_pc_plus4_q, wb_csr_rdata_q;
  logic [4:0] wb_rd_q;
  logic wb_reg_we_q, wb_valid_q;
  logic [1:0] wb_wb_sel_q;

  /* ============================================================
   * 1. IF —— 取指
   * ============================================================ */
  logic [31:0] inst_f, pc_plus4_f;

  assign imem_addr = pc_q;
  assign inst_f    = imem_rdata;
  assign pc_plus4_f = pc_q + 32'd4;
  assign dbg_pc    = pc_q;

  /* ============================================================
   * 2. ID —— 译码 / 读寄存器 / 生成立即数
   * ============================================================ */
  logic [4:0] id_rs1, id_rs2, id_rd, id_alu_op;
  logic [2:0] id_imm_type, id_branch_op;
  logic id_opa_sel, id_opb_sel, id_reg_we;
  logic [1:0] id_wb_sel;
  logic id_mem_read, id_mem_write, id_mem_unsigned;
  logic [1:0] id_mem_size;
  logic id_jump, id_jump_reg;
  logic [ 1:0] id_csr_op;
  logic [11:0] id_csr_addr;
  logic        id_csr_uimm;
  logic id_is_ecall, id_is_ebreak, id_is_mret, id_is_fence_i, id_illegal;

  decoder u_decoder (
      .inst        (id_inst_q),
      .rs1         (id_rs1),
      .rs2         (id_rs2),
      .rd          (id_rd),
      .imm_type    (id_imm_type),
      .alu_op      (id_alu_op),
      .opa_sel     (id_opa_sel),
      .opb_sel     (id_opb_sel),
      .reg_we      (id_reg_we),
      .wb_sel      (id_wb_sel),
      .mem_read    (id_mem_read),
      .mem_write   (id_mem_write),
      .mem_size    (id_mem_size),
      .mem_unsigned(id_mem_unsigned),
      .branch_op   (id_branch_op),
      .jump        (id_jump),
      .jump_reg    (id_jump_reg),
      .csr_op      (id_csr_op),
      .csr_addr    (id_csr_addr),
      .csr_uimm    (id_csr_uimm),
      .is_ecall    (id_is_ecall),
      .is_ebreak   (id_is_ebreak),
      .is_mret     (id_is_mret),
      .is_fence_i  (id_is_fence_i),
      .illegal     (id_illegal)
  );

  logic [31:0] id_rs1_val, id_rs2_val, id_imm;
  logic [31:0] wb_wdata;
  logic        wb_reg_we;
  logic [ 4:0] wb_rd;

  /* WB -> ID 旁路（寄存器堆内部旁路的等价物）。
     覆盖"生产者已在 WB、消费者还在 ID 同一拍"这种 3 条指令距离的 RAW：
     寄存器堆是组合读 + 时钟写，消费者在周期 N 读的是旧值，
     而生产者的写在周期 N 结束时才落盘，EX 的前递网络此时已经够不着它了。
     放在这里而不是塞进 regfile，是为了不给单周期核制造组合环
     （单周期核里 wdata 由本次读出的值算出，内部旁路会成环）。 */
  logic [31:0] id_rs1_byp, id_rs2_byp;

  assign id_rs1_byp = (wb_reg_we & (wb_rd != 5'd0) & (wb_rd == id_rs1)) ? wb_wdata : id_rs1_val;
  assign id_rs2_byp = (wb_reg_we & (wb_rd != 5'd0) & (wb_rd == id_rs2)) ? wb_wdata : id_rs2_val;

  regfile u_regfile (
      .clk    (clk),
      .rst_n  (rst_n),
      .we     (wb_reg_we),
      .waddr  (wb_rd),
      .wdata  (wb_wdata),
      .raddr_a(id_rs1),
      .rdata_a(id_rs1_val),
      .raddr_b(id_rs2),
      .rdata_b(id_rs2_val)
  );

  imm_gen u_imm_gen (
      .inst    (id_inst_q),
      .imm_type(id_imm_type),
      .imm     (id_imm)
  );

  /* ============================================================
   * 3. EX —— 前递 / ALU / 分支 / CSR / 异常
   * ============================================================ */

  /* ---- 前递 ---- */
  logic fwd_a_from_mem, fwd_b_from_mem, fwd_a_from_wb, fwd_b_from_wb;
  logic [31:0] ex_rs1_fwd, ex_rs2_fwd;

  /* EX/MEM 的前递值必须按 wb_sel 选，不能直接用 mem_alu_y_q：
     JAL/JALR 写回的是 PC+4、CSR 读回的是 csr_rdata，都不是 ALU 结果。
     load 的数据虽然组合可得，但这里**刻意不前递**，由 load-use 停顿兜住 ——
     阶段 5 挂上同步读的 Cache 后数据不再当拍可得，这个停顿是必需的。 */
  logic [31:0] mem_fwd_data;
  always_comb begin
    case (mem_wb_sel_q)
      `WB_MEM: mem_fwd_data = mem_load_data;
      `WB_PC4: mem_fwd_data = mem_pc_q + 32'd4;
      `WB_CSR: mem_fwd_data = mem_csr_rdata_q;
      default: mem_fwd_data = mem_alu_y_q;
    endcase
  end

  assign fwd_a_from_mem = mem_valid_q & mem_reg_we_q & ~mem_mem_read_q
                        & (mem_rd_q != 5'd0) & (mem_rd_q == ex_rs1_q);
  assign fwd_b_from_mem = mem_valid_q & mem_reg_we_q & ~mem_mem_read_q
                        & (mem_rd_q != 5'd0) & (mem_rd_q == ex_rs2_q);

  /* MEM/WB 用最终写回值 wb_wdata —— 它对所有 wb_sel 都正确，
     包括 load（wb_alu_y_q 在 load 时是地址，是个经典陷阱）。 */
  assign fwd_a_from_wb = wb_valid_q & wb_reg_we_q & (wb_rd_q != 5'd0) & (wb_rd_q == ex_rs1_q);
  assign fwd_b_from_wb = wb_valid_q & wb_reg_we_q & (wb_rd_q != 5'd0) & (wb_rd_q == ex_rs2_q);

  always_comb begin
    /* EX/MEM 比 MEM/WB 新，优先级更高 */
    if (fwd_a_from_mem) ex_rs1_fwd = mem_fwd_data;
    else if (fwd_a_from_wb) ex_rs1_fwd = wb_wdata;
    else ex_rs1_fwd = ex_rs1_val_q;

    if (fwd_b_from_mem) ex_rs2_fwd = mem_fwd_data;
    else if (fwd_b_from_wb) ex_rs2_fwd = wb_wdata;
    else ex_rs2_fwd = ex_rs2_val_q;
  end

  /* ---- ALU ---- */
  logic [31:0] ex_opa, ex_opb, ex_alu_y;
  logic ex_alu_zero;

  assign ex_opa = ex_opa_sel_q ? ex_pc_q : ex_rs1_fwd;
  assign ex_opb = ex_opb_sel_q ? ex_imm_q : ex_rs2_fwd;

  alu u_alu (
      .a   (ex_opa),
      .b   (ex_opb),
      .op  (ex_alu_op_q),
      .y   (ex_alu_y),
      .zero(ex_alu_zero)
  );

  /* ---- 分支 ---- */
  logic ex_br_taken;
  always_comb begin
    case (ex_branch_op_q)
      `BR_EQ:  ex_br_taken = (ex_rs1_fwd == ex_rs2_fwd);
      `BR_NE:  ex_br_taken = (ex_rs1_fwd != ex_rs2_fwd);
      `BR_LT:  ex_br_taken = ($signed(ex_rs1_fwd) < $signed(ex_rs2_fwd));
      `BR_GE:  ex_br_taken = ($signed(ex_rs1_fwd) >= $signed(ex_rs2_fwd));
      `BR_LTU: ex_br_taken = (ex_rs1_fwd < ex_rs2_fwd);
      `BR_GEU: ex_br_taken = (ex_rs1_fwd >= ex_rs2_fwd);
      default: ex_br_taken = 1'b0;
    endcase
  end

  /* ---- 跳转目标 ---- */
  logic [31:0] ex_pc_plus4, ex_target;
  assign ex_pc_plus4 = ex_pc_q + 32'd4;

  always_comb begin
    if (ex_jump_q && ex_jump_reg_q) ex_target = (ex_rs1_fwd + ex_imm_q) & 32'hFFFF_FFFE;
    else ex_target = ex_pc_q + ex_imm_q;
  end

  logic ex_do_redirect;
  assign ex_do_redirect = ex_valid_q & (ex_jump_q | ex_br_taken);

  /* ---- CSR ---- */
  logic [31:0] ex_csr_rdata, ex_csr_src, ex_csr_wdata;
  logic ex_csr_rvalid, ex_csr_illegal;

  assign ex_csr_src = ex_csr_uimm_q ? {27'b0, ex_inst_q[19:15]} : ex_rs1_fwd;

  always_comb begin
    case (ex_csr_op_q)
      `CSR_RW: ex_csr_wdata = ex_csr_src;
      `CSR_RS: ex_csr_wdata = ex_csr_rdata | ex_csr_src;
      `CSR_RC: ex_csr_wdata = ex_csr_rdata & ~ex_csr_src;
      default: ex_csr_wdata = 32'h0;
    endcase
  end

  assign ex_csr_illegal = (ex_csr_op_q != `CSR_NONE) & ~ex_csr_rvalid;

  /* ---- 指令地址错位 ---- */
  logic ex_inst_misaligned;
  assign ex_inst_misaligned = ex_do_redirect & (ex_target[1:0] != 2'b00);

  /* ---- EX 阶段异常 ---- */
  logic ex_trap;
  logic [31:0] ex_trap_cause, ex_trap_tval;

  always_comb begin
    ex_trap       = 1'b1;
    ex_trap_cause = `EXC_ILLEGAL;
    ex_trap_tval  = ex_inst_q;

    if (~ex_valid_q) begin
      ex_trap = 1'b0;  /* bubble 不产生异常 */
    end else if (ex_imem_err_q) begin
      ex_trap_cause = `EXC_INST_ACCESS;
      ex_trap_tval  = ex_pc_q;
    end else if (ex_illegal_q | ex_csr_illegal) begin
      ex_trap_cause = `EXC_ILLEGAL;
      ex_trap_tval  = ex_inst_q;
    end else if (ex_is_ebreak_q) begin
      ex_trap_cause = `EXC_BREAKPOINT;
      ex_trap_tval  = 32'h0;
    end else if (ex_is_ecall_q) begin
      ex_trap_cause = `EXC_ECALL_M;
      ex_trap_tval  = 32'h0;
    end else if (ex_inst_misaligned) begin
      ex_trap_cause = `EXC_INST_MISALIGNED;
      ex_trap_tval  = ex_target;
    end else begin
      ex_trap = 1'b0;
    end
  end

  /* ---- 存储数据/字节使能（在 EX 备好，随流水线带到 MEM）---- */
  logic [ 7:0] ex_store_be;
  logic [63:0] ex_store_wdata;

  always_comb begin
    case (ex_mem_size_q)
      `MSIZE_B: ex_store_be = 8'h01;
      `MSIZE_H: ex_store_be = 8'h03;
      default:  ex_store_be = 8'h0F;
    endcase
  end

  assign ex_store_wdata = {ex_rs2_fwd, ex_rs2_fwd} << (8 * ex_alu_y[1:0]);

  /* ============================================================
   * 4. MEM —— 数据访存
   * ============================================================ */
  assign dmem_addr  = mem_alu_y_q;
  assign dmem_wdata = mem_store_data_q;
  assign dmem_be    = mem_store_be_q;

  logic mem_trap;
  logic [31:0] mem_trap_cause, mem_trap_tval;

  always_comb begin
    mem_trap       = 1'b1;
    mem_trap_cause = `EXC_LOAD_ACCESS;
    mem_trap_tval  = mem_alu_y_q;

    if (~mem_valid_q) begin
      mem_trap = 1'b0;  /* bubble */
    end else if (dmem_error & mem_mem_read_q) begin
      mem_trap_cause = `EXC_LOAD_ACCESS;
    end else if (dmem_error & mem_mem_write_q) begin
      mem_trap_cause = `EXC_STORE_ACCESS;
    end else begin
      mem_trap = 1'b0;
    end
  end

  assign dmem_we = mem_valid_q & mem_mem_write_q & ~mem_trap;

  /* 载入数据对齐与符号/零扩展 */
  logic [31:0] mem_load_data;
  always_comb begin
    case (mem_mem_size_q)
      `MSIZE_B:
      mem_load_data = mem_mem_unsigned_q ? {24'b0, dmem_rdata[7:0]}
                                                   : {{24{dmem_rdata[7]}}, dmem_rdata[7:0]};
      `MSIZE_H:
      mem_load_data = mem_mem_unsigned_q ? {16'b0, dmem_rdata[15:0]}
                                                   : {{16{dmem_rdata[15]}}, dmem_rdata[15:0]};
      default: mem_load_data = dmem_rdata;
    endcase
  end

  /* ============================================================
   * 5. WB —— 写回
   * ============================================================ */
  always_comb begin
    case (wb_wb_sel_q)
      `WB_ALU: wb_wdata = wb_alu_y_q;
      `WB_MEM: wb_wdata = wb_load_data_q;
      `WB_PC4: wb_wdata = wb_pc_plus4_q;
      `WB_CSR: wb_wdata = wb_csr_rdata_q;
      default: wb_wdata = wb_alu_y_q;
    endcase
  end

  assign wb_reg_we  = wb_valid_q & wb_reg_we_q;
  assign wb_rd      = wb_rd_q;
  assign dbg_commit = wb_valid_q;

  /* ============================================================
   * 6. CSR 文件（读 + 写都在 EX）
   * ============================================================ */
  logic [31:0] csr_mtvec, csr_mepc, csr_mie, csr_mip;
  logic csr_mstatus_mie;
  logic irq_pending;
  logic [31:0] irq_cause;

  /* MEM 的异常比 EX 的老，优先 */
  logic csr_trap_en;
  logic [31:0] csr_trap_cause, csr_trap_epc, csr_trap_tval;

  /* ---- 中断提交 ----
     接受的时机与恢复点必须自洽，这里踩过两个坑：

     坑 1（off-by-one，静默跳过一条指令）：
       最初写成 `mepc = pc_q` 且 `flush_ifid`。但流水线年龄是
       WB > MEM > EX > ID(id_pc_q) > IF(pc_q) —— pc_q 那条【更年轻】，
       而 flush_ifid 清掉的却是 ID 里更老的 id_pc_q。
       结果：恢复点指向更年轻的那条，ID 那条永远不会执行。

     坑 2（CSR 写序错乱）：
       在 IF 接受中断时，更老的 `csrs mstatus` 可能还在 ID 级，
       它下一拍才写 mstatus，会把 trap 刚清掉的 MIE 又置回 1，
       导致中断连发、mepc 被覆盖。

     现在的做法：**在 MEM 有指令完成时接受**。此刻"最老的未执行指令"
     就是 EX/ID/IF 里最老的那条，把它作为恢复点，并把 EX/ID/IF 全部冲掉。
     这样：
       - 比它老的指令（MEM/WB）都已提交，不会再改 CSR、也不会再异常
       - 恢复点就是被冲掉的最老指令，不重不漏
       - EX 级那条会被重新取指执行，所以它的 CSR 写必须压掉（见 ex_csr_we）
     参考实现：lowRISC Ibex 在指令边界提交并保存未执行指令的 PC；
     NEORV32 只在恰好一拍宽的 S_EXECUTE 判定；VexRiscv 排空流水后从末级注入。 */
  logic [31:0] int_epc;
  assign int_epc = ex_valid_q ? ex_pc_q : id_valid_q ? id_pc_q : pc_q;

  logic int_take;
  /* 注意：不排除 ex_trap / ex_do_redirect —— 它们属于 EX 级那条指令，
     它比正在完成的 MEM 指令【年轻】，会被冲掉并重新取指执行，
     所以它的异常/跳转这次都不该生效。中断优先级高于 EX 级的一切。 */
  assign int_take = irq_pending & mem_valid_q & ~mem_trap & ~stall;

  assign csr_trap_en = mem_trap | ex_trap | int_take;
  assign csr_trap_cause = mem_trap  ? mem_trap_cause
                        : int_take  ? (`MCAUSE_INT_BIT | irq_cause)
                                    : ex_trap_cause;
  assign csr_trap_epc = mem_trap ? mem_pc_q : int_take ? int_epc : ex_pc_q;
  assign csr_trap_tval = mem_trap ? mem_trap_tval : ex_trap ? ex_trap_tval : 32'h0;

  /* CSR 写：bubble / 本指令异常 / 被更老指令的异常冲掉时都不写。
     CSRRW 总是写；CSRRS/CSRRC 在源为 0 时不写（规范要求，无副作用）。 */
  logic ex_csr_we;
  assign ex_csr_we = ex_valid_q & (ex_csr_op_q != `CSR_NONE)
                   & ~ex_trap & ~mem_trap & ~int_take
                   & ((ex_csr_op_q == `CSR_RW) | (ex_csr_src != 32'h0));

  csr_file u_csr (
      .clk          (clk),
      .rst_n        (rst_n),
      .raddr        (ex_csr_addr_q),
      .rdata        (ex_csr_rdata),
      .rvalid       (ex_csr_rvalid),
      .wr_en        (ex_csr_we),
      .wr_addr      (ex_csr_addr_q),
      .wr_data      (ex_csr_wdata),
      .trap_en      (csr_trap_en),
      .trap_cause   (csr_trap_cause),
      .trap_epc     (csr_trap_epc),
      .trap_tval    (csr_trap_tval),
      .mret_en      (ex_valid_q & ex_is_mret_q & ~mem_trap & ~int_take),
      .retire       (wb_valid_q),
      .irq_timer_i  (irq_timer_i),
      .irq_ext_i    (irq_ext_i),
      .irq_pending_o(irq_pending),
      .irq_cause_o  (irq_cause),
      .mtvec        (csr_mtvec),
      .mepc         (csr_mepc),
      .mstatus_mie  (csr_mstatus_mie),
      .mie          (csr_mie),
      .mip          (csr_mip)
  );

  /* ============================================================
   * 7. 冒险检测与冲刷
   * ============================================================ */
  logic load_use_stall, stall;
  assign load_use_stall = ex_valid_q & ex_mem_read_q & (ex_rd_q != 5'd0)
                        & id_valid_q
                        & ((ex_rd_q == id_rs1) | (ex_rd_q == id_rs2));
  assign stall = load_use_stall;

  logic mem_redirect;
  assign mem_redirect = mem_trap;

  /* 凡是让 PC 偏离 PC+4 的情形都必须冲刷年轻指令。
     ⚠️ 这里曾经漏了 mret：mret 改了 PC 却没冲刷，导致它后面的
     **错误路径指令继续流进 EX**，若那条恰好是非法指令就会触发伪异常。
     riscv-tests 的 ma_fetch 正是故意在 mret 之后紧跟一条 unimp 来抓这个 ——
     它检查的是 mret 之后【不应】发生任何异常。 */
  logic ex_mret_redirect, ex_redirect_any;
  assign ex_mret_redirect = ex_valid_q & ex_is_mret_q & ~mem_trap;
  assign ex_redirect_any  = ex_do_redirect | ex_trap | ex_mret_redirect;

  logic flush_ifid, flush_idex, flush_exmem;
  /* 中断要冲掉 EX/ID/IF 三级 —— 它们都比正在完成的 MEM 指令年轻，
     会被重新取指执行（恢复点就是其中最老的那条）。 */
  assign flush_ifid = mem_redirect | ex_redirect_any | int_take;
  assign flush_exmem = mem_redirect | ex_trap | int_take;
  assign flush_idex = mem_redirect | ex_redirect_any | stall | int_take;

  assign dbg_trap = csr_trap_en;

  /* ============================================================
   * 8. PC 控制
   * ============================================================ */
  logic [31:0] trap_target, irq_target;

  /* mtvec.mode = 0（直接）：异常与中断都跳 BASE
     mtvec.mode = 1（向量）：**异常仍跳 BASE**，只有中断跳 BASE + 4×cause。
     这是规范原文语义，容易写成"异常也向量化"——那是错的。 */
  assign trap_target = {csr_mtvec[31:2], 2'b00};
  assign irq_target  = (csr_mtvec[1:0] == 2'b01)
                     ? ({csr_mtvec[31:2], 2'b00} + {irq_cause[4:0], 2'b00})
                     : {csr_mtvec[31:2], 2'b00};

  always_comb begin
    /* 优先级：MEM 的异常最老 -> 中断（只冲年轻指令）
       -> EX 的异常/跳转/mret（它们都属于会被冲掉的那条，这次不生效） */
    if (mem_redirect) pc_next = trap_target;
    else if (int_take) pc_next = irq_target;
    else if (ex_trap) pc_next = trap_target;
    else if (ex_do_redirect) pc_next = ex_target;
    else if (ex_valid_q & ex_is_mret_q) pc_next = csr_mepc;
    else if (stall) pc_next = pc_q;  /* 停顿：PC 保持 */
    else pc_next = pc_plus4_f;
  end

  /* ============================================================
   * 9. 流水线寄存器更新
   * ============================================================ */
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pc_q               <= `RESET_VECTOR;

      id_pc_q            <= 32'h0;
      id_inst_q          <= 32'h0;
      id_valid_q         <= 1'b0;
      id_imem_err_q      <= 1'b0;

      ex_pc_q            <= 32'h0;
      ex_inst_q          <= 32'h0;
      ex_rs1_val_q       <= 32'h0;
      ex_rs2_val_q       <= 32'h0;
      ex_imm_q           <= 32'h0;
      ex_rs1_q           <= 5'd0;
      ex_rs2_q           <= 5'd0;
      ex_rd_q            <= 5'd0;
      ex_alu_op_q        <= `ALU_ADD;
      ex_opa_sel_q       <= `OPA_RS1;
      ex_opb_sel_q       <= `OPB_IMM;
      ex_reg_we_q        <= 1'b0;
      ex_wb_sel_q        <= `WB_ALU;
      ex_mem_read_q      <= 1'b0;
      ex_mem_write_q     <= 1'b0;
      ex_mem_size_q      <= `MSIZE_W;
      ex_mem_unsigned_q  <= 1'b0;
      ex_branch_op_q     <= `BR_NONE;
      ex_jump_q          <= 1'b0;
      ex_jump_reg_q      <= 1'b0;
      ex_csr_op_q        <= `CSR_NONE;
      ex_csr_addr_q      <= 12'h0;
      ex_csr_uimm_q      <= 1'b0;
      ex_is_ecall_q      <= 1'b0;
      ex_is_ebreak_q     <= 1'b0;
      ex_is_mret_q       <= 1'b0;
      ex_illegal_q       <= 1'b0;
      ex_imem_err_q      <= 1'b0;
      ex_valid_q         <= 1'b0;

      mem_pc_q           <= 32'h0;
      mem_alu_y_q        <= 32'h0;
      mem_store_data_q   <= 64'h0;
      mem_store_be_q     <= 8'h0;
      mem_rd_q           <= 5'd0;
      mem_reg_we_q       <= 1'b0;
      mem_mem_read_q     <= 1'b0;
      mem_mem_write_q    <= 1'b0;
      mem_mem_size_q     <= `MSIZE_W;
      mem_mem_unsigned_q <= 1'b0;
      mem_wb_sel_q       <= `WB_ALU;
      mem_csr_rdata_q    <= 32'h0;
      mem_csr_op_q       <= `CSR_NONE;
      mem_valid_q        <= 1'b0;

      wb_alu_y_q         <= 32'h0;
      wb_load_data_q     <= 32'h0;
      wb_pc_plus4_q      <= 32'h0;
      wb_csr_rdata_q     <= 32'h0;
      wb_rd_q            <= 5'd0;
      wb_reg_we_q        <= 1'b0;
      wb_wb_sel_q        <= `WB_ALU;
      wb_valid_q         <= 1'b0;

    end else begin
      /* ---------- PC ---------- */
      pc_q <= pc_next;

      /* ---------- IF/ID ---------- */
      if (flush_ifid) begin
        id_valid_q    <= 1'b0;
        id_imem_err_q <= 1'b0;
        id_pc_q       <= 32'h0;
        id_inst_q     <= 32'h0;
      end else if (!stall) begin
        id_pc_q       <= pc_q;
        id_inst_q     <= inst_f;
        id_valid_q    <= 1'b1;
        id_imem_err_q <= imem_error;
      end

      /* ---------- ID/EX ---------- */
      if (flush_idex) begin
        ex_valid_q <= 1'b0;
      end else begin
        ex_valid_q        <= id_valid_q;
        ex_pc_q           <= id_pc_q;
        ex_inst_q         <= id_inst_q;
        ex_rs1_val_q      <= id_rs1_byp;
        ex_rs2_val_q      <= id_rs2_byp;
        ex_imm_q          <= id_imm;
        ex_rs1_q          <= id_rs1;
        ex_rs2_q          <= id_rs2;
        ex_rd_q           <= id_rd;
        ex_alu_op_q       <= id_alu_op;
        ex_opa_sel_q      <= id_opa_sel;
        ex_opb_sel_q      <= id_opb_sel;
        ex_reg_we_q       <= id_reg_we;
        ex_wb_sel_q       <= id_wb_sel;
        ex_mem_read_q     <= id_mem_read;
        ex_mem_write_q    <= id_mem_write;
        ex_mem_size_q     <= id_mem_size;
        ex_mem_unsigned_q <= id_mem_unsigned;
        ex_branch_op_q    <= id_branch_op;
        ex_jump_q         <= id_jump;
        ex_jump_reg_q     <= id_jump_reg;
        ex_csr_op_q       <= id_csr_op;
        ex_csr_addr_q     <= id_csr_addr;
        ex_csr_uimm_q     <= id_csr_uimm;
        ex_is_ecall_q     <= id_is_ecall;
        ex_is_ebreak_q    <= id_is_ebreak;
        ex_is_mret_q      <= id_is_mret;
        ex_illegal_q      <= id_illegal;
        ex_imem_err_q     <= id_imem_err_q;
      end

      /* ---------- EX/MEM ---------- */
      if (flush_exmem) begin
        mem_valid_q     <= 1'b0;
        mem_mem_write_q <= 1'b0;
        mem_reg_we_q    <= 1'b0;
      end else begin
        mem_valid_q        <= ex_valid_q;
        mem_pc_q           <= ex_pc_q;
        mem_alu_y_q        <= ex_alu_y;
        mem_store_data_q   <= ex_store_wdata;
        mem_store_be_q     <= ex_store_be << ex_alu_y[1:0];
        mem_rd_q           <= ex_rd_q;
        /* 本指令自己异常时不写回寄存器 */
        mem_reg_we_q       <= ex_reg_we_q & ~ex_trap;
        mem_mem_read_q     <= ex_mem_read_q;
        mem_mem_write_q    <= ex_mem_write_q;
        mem_mem_size_q     <= ex_mem_size_q;
        mem_mem_unsigned_q <= ex_mem_unsigned_q;
        mem_wb_sel_q       <= ex_wb_sel_q;
        mem_csr_rdata_q    <= ex_csr_rdata;
        mem_csr_op_q       <= ex_csr_op_q;
      end

      /* ---------- MEM/WB ---------- */
      wb_valid_q     <= mem_valid_q & ~mem_trap;
      wb_alu_y_q     <= mem_alu_y_q;
      wb_load_data_q <= mem_load_data;
      wb_pc_plus4_q  <= mem_pc_q + 32'd4;
      wb_csr_rdata_q <= mem_csr_rdata_q;
      wb_rd_q        <= mem_rd_q;
      wb_reg_we_q    <= mem_reg_we_q;
      wb_wb_sel_q    <= mem_wb_sel_q;
    end
  end

endmodule
