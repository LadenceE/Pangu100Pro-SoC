/* ============================================================
 * RV32I 单周期处理器核（阶段 1 基线，保留用于 A/B 对比）
 *
 * 顶层是 rv32i_core.sv 的包装模块，用 PIPELINED 参数选择实现。
 * 本文件是 PIPELINED=0 的那一支。
 *
 * 一个周期完成 取指 -> 译码 -> 执行 -> 访存 -> 写回。
 * 因此存储模型必须是**组合读**（见 sim/model/mem_async.sv）：
 * 同步读的 SRAM 在单周期结构下取指就要占一个周期，做不成单周期。
 * 阶段 2 流水线化时会换成同步读（或直接挂 Cache）。
 *
 * 本模块只依赖 decoder / alu / regfile / imm_gen / csr_file，
 * 这些子模块在阶段 2 可原样搬到流水线的各级复用。
 *
 * 异常优先级（高 -> 低）：
 *   取指访问 fault > 非法指令 > EBREAK > ECALL >
 *   指令地址错位 > 载入地址错位 > 存储地址错位 >
 *   载入访问 fault > 存储访问 fault
 * 异常在"本周期"生效：压制寄存器写与存储器写，PC 跳 mtvec。
 * ============================================================ */

`include "rv32i_defs.svh"

module rv32i_single (
    input logic clk,
    input logic rst_n,

    /* ---- 指令端口（组合读）---- */
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    input  logic        imem_error,

    /* ---- 数据端口（组合读 + 时钟写）---- */
    output logic [31:0] dmem_addr,
    output logic        dmem_we,
    output logic [ 7:0] dmem_be,
    output logic [63:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_error,

    /* ---- 观测（testbench 用）---- */
    output logic [31:0] dbg_pc,
    output logic        dbg_commit,
    output logic        dbg_trap
);

  /* ============================================================
   * 1. 取指
   * ============================================================ */
  logic [31:0] pc_q, pc_next;
  logic [31:0] inst;

  assign imem_addr = pc_q;
  assign inst      = imem_rdata;

  logic [31:0] pc_plus4;
  assign pc_plus4 = pc_q + 32'd4;

  /* ============================================================
   * 2. 译码
   * ============================================================ */
  logic [4:0] rs1, rs2, rd;
  logic [2:0] imm_type;
  logic [4:0] alu_op;
  logic opa_sel, opb_sel;
  logic       reg_we;
  logic [1:0] wb_sel;
  logic mem_read, mem_write;
  logic [1:0] mem_size;
  logic       mem_unsigned;
  logic [2:0] branch_op;
  logic jump, jump_reg;
  logic [ 1:0] csr_op;
  logic [11:0] csr_addr;
  logic        csr_uimm;
  logic is_ecall, is_ebreak, is_mret, is_fence_i;
  logic illegal;

  decoder u_decoder (
      .inst        (inst),
      .rs1         (rs1),
      .rs2         (rs2),
      .rd          (rd),
      .imm_type    (imm_type),
      .alu_op      (alu_op),
      .opa_sel     (opa_sel),
      .opb_sel     (opb_sel),
      .reg_we      (reg_we),
      .wb_sel      (wb_sel),
      .mem_read    (mem_read),
      .mem_write   (mem_write),
      .mem_size    (mem_size),
      .mem_unsigned(mem_unsigned),
      .branch_op   (branch_op),
      .jump        (jump),
      .jump_reg    (jump_reg),
      .csr_op      (csr_op),
      .csr_addr    (csr_addr),
      .csr_uimm    (csr_uimm),
      .is_ecall    (is_ecall),
      .is_ebreak   (is_ebreak),
      .is_mret     (is_mret),
      .is_fence_i  (is_fence_i),
      .illegal     (illegal)
  );

  /* ============================================================
   * 3. 寄存器堆
   *
   * 注意：trap 必须先声明再使用，否则会被当成隐式 wire
   * （iverilog 会警告 implicit definition of wire 'trap'，
   *  且隐式网线与后面声明的 logic 可能不是同一个对象）。
   * ============================================================ */
  logic trap;
  logic [31:0] trap_cause, trap_tval, trap_epc, trap_target;

  logic [31:0] rs1_val, rs2_val;
  logic [31:0] wb_data;

  regfile u_regfile (
      .clk    (clk),
      .rst_n  (rst_n),
      .we     (reg_we & ~trap),
      .waddr  (rd),
      .wdata  (wb_data),
      .raddr_a(rs1),
      .rdata_a(rs1_val),
      .raddr_b(rs2),
      .rdata_b(rs2_val)
  );

  /* ============================================================
   * 4. 立即数与操作数
   * ============================================================ */
  logic [31:0] imm;
  imm_gen u_imm_gen (
      .inst    (inst),
      .imm_type(imm_type),
      .imm     (imm)
  );

  logic [31:0] opa, opb;
  assign opa = opa_sel ? pc_q : rs1_val;
  assign opb = opb_sel ? imm : rs2_val;

  /* ============================================================
   * 5. ALU
   * ============================================================ */
  logic [31:0] alu_y;
  logic        alu_zero;

  alu u_alu (
      .a   (opa),
      .b   (opb),
      .op  (alu_op),
      .y   (alu_y),
      .zero(alu_zero)
  );

  /* ============================================================
   * 6. 分支与跳转
   * ============================================================ */
  logic br_taken;
  always_comb begin
    case (branch_op)
      `BR_EQ:  br_taken = (rs1_val == rs2_val);
      `BR_NE:  br_taken = (rs1_val != rs2_val);
      `BR_LT:  br_taken = ($signed(rs1_val) < $signed(rs2_val));
      `BR_GE:  br_taken = ($signed(rs1_val) >= $signed(rs2_val));
      `BR_LTU: br_taken = (rs1_val < rs2_val);
      `BR_GEU: br_taken = (rs1_val >= rs2_val);
      default: br_taken = 1'b0;
    endcase
  end

  /* 有无控制转移 */
  logic redirect;
  assign redirect = jump | br_taken;

  /* 控制转移目标 */
  logic [31:0] pc_target;
  always_comb begin
    if (jump && jump_reg) begin
      /* JALR：最低位清零，这是规范要求 */
      pc_target = (rs1_val + imm) & 32'hFFFF_FFFE;
    end else begin
      /* JAL 与 BRANCH 都用 pc + imm */
      pc_target = pc_q + imm;
    end
  end

  /* IALIGN=32，目标必须 4 字节对齐 */
  logic inst_misaligned;
  assign inst_misaligned = redirect & (pc_target[1:0] != 2'b00);

  /* ============================================================
   * 7. 访存
   * ============================================================ */
  assign dmem_addr = alu_y;

  /* 载入：存储器返回"从 dmem_addr 起的连续 4 字节窗口"，
     所以最低字节就是目标字节，无需移位对齐 —— 非对齐访问天然成立。 */
  logic [31:0] load_data;

  always_comb begin
    case (mem_size)
      `MSIZE_B:
      load_data = mem_unsigned ? {24'b0, dmem_rdata[7:0]} : {{24{dmem_rdata[7]}}, dmem_rdata[7:0]};
      `MSIZE_H:
      load_data = mem_unsigned ? {16'b0, dmem_rdata[15:0]}
                                         : {{16{dmem_rdata[15]}}, dmem_rdata[15:0]};
      default: load_data = dmem_rdata;
    endcase
  end

  /* 存储：字节使能与数据都相对"包含 d_addr 的对齐字"，按 addr[1:0] 左移。
     8 位使能 + 64 位数据让非对齐的 SW/SH 能跨字一次写入。
     对应的存储器实现见 sim/model/mem_async.sv。 */
  logic [ 1:0] addr_lsb;
  logic [ 7:0] be_base;
  logic [ 7:0] store_be;
  logic [63:0] store_wdata;

  assign addr_lsb = alu_y[1:0];

  always_comb begin
    case (mem_size)
      `MSIZE_B: be_base = 8'h01;
      `MSIZE_H: be_base = 8'h03;
      default:  be_base = 8'h0F;
    endcase
  end

  assign store_be    = be_base << addr_lsb;
  assign store_wdata = {rs2_val, rs2_val} << (8 * addr_lsb);

  /* ============================================================
   * 8. CSR
   * ============================================================ */
  logic [31:0] csr_rdata;
  logic        csr_rvalid;
  logic [31:0] csr_mtvec, csr_mepc;
  logic csr_mstatus_mie;
  logic [31:0] csr_mie, csr_mip;

  /* 立即数形式用 rs1 字段做 5 位零扩展 */
  logic [31:0] csr_src;
  assign csr_src = csr_uimm ? {27'b0, inst[19:15]} : rs1_val;

  logic [31:0] csr_wdata;
  always_comb begin
    case (csr_op)
      `CSR_RW: csr_wdata = csr_src;
      `CSR_RS: csr_wdata = csr_rdata | csr_src;
      `CSR_RC: csr_wdata = csr_rdata & ~csr_src;
      default: csr_wdata = 32'h0;
    endcase
  end

  /* 访问不存在的 CSR = 非法指令 */
  logic csr_illegal;
  assign csr_illegal = (csr_op != `CSR_NONE) & ~csr_rvalid;

  /* CSRRW 总是写；CSRRS/CSRRC 在源为 0 时不写（规范要求，无副作用） */
  logic csr_we;
  assign csr_we = (csr_op != `CSR_NONE) & ~trap & ((csr_op == `CSR_RW) | (csr_src != 32'h0));

  /* ============================================================
   * 9. 异常判定
   * ============================================================ */
  always_comb begin
    trap       = 1'b1;
    trap_epc   = pc_q;
    trap_cause = `EXC_ILLEGAL;
    trap_tval  = inst;

    if (imem_error) begin
      trap_cause = `EXC_INST_ACCESS;
      trap_tval  = pc_q;
    end else if (illegal | csr_illegal) begin
      trap_cause = `EXC_ILLEGAL;
      trap_tval  = inst;
    end else if (is_ebreak) begin
      trap_cause = `EXC_BREAKPOINT;
      trap_tval  = 32'h0;
    end else if (is_ecall) begin
      trap_cause = `EXC_ECALL_M;
      trap_tval  = 32'h0;
    end else if (inst_misaligned) begin
      trap_cause = `EXC_INST_MISALIGNED;
      trap_tval  = pc_target;
    end else if (dmem_error & mem_read) begin
      trap_cause = `EXC_LOAD_ACCESS;
      trap_tval  = alu_y;
    end else if (dmem_error & mem_write) begin
      trap_cause = `EXC_STORE_ACCESS;
      trap_tval  = alu_y;
    end else begin
      trap = 1'b0;
    end
  end

  /* 异常一律走 mtvec 的 direct 分支（向量分支只对中断有效） */
  assign trap_target = {csr_mtvec[31:2], 2'b00};

  /* ============================================================
   * 10. CSR 文件
   * ============================================================ */
  csr_file u_csr (
      .clk        (clk),
      .rst_n      (rst_n),
      .raddr      (csr_addr),
      .rdata      (csr_rdata),
      .rvalid     (csr_rvalid),
      .wr_en      (csr_we),
      .wr_addr    (csr_addr),
      .wr_data    (csr_wdata),
      .trap_en    (trap),
      .trap_cause (trap_cause),
      .trap_epc   (trap_epc),
      .trap_tval  (trap_tval),
      .mret_en    (is_mret),
      .retire     ((~trap) & rst_n),
      /* 单周期基线不实现中断 —— 它是 ISA 正确性的黄金参考，
         中断在流水线上验证。这里显式接地，避免悬空引 X。 */
      .irq_timer_i(1'b0),
      .irq_ext_i  (1'b0),
      .mtvec      (csr_mtvec),
      .mepc       (csr_mepc),
      .mstatus_mie(csr_mstatus_mie),
      .mie        (csr_mie),
      .mip        (csr_mip)
  );

  /* ============================================================
   * 11. 写回
   * ============================================================ */
  always_comb begin
    case (wb_sel)
      `WB_ALU: wb_data = alu_y;
      `WB_MEM: wb_data = load_data;
      `WB_PC4: wb_data = pc_plus4;
      `WB_CSR: wb_data = csr_rdata;
      default: wb_data = alu_y;
    endcase
  end

  /* ============================================================
   * 12. PC 更新
   * ============================================================ */
  always_comb begin
    if (trap) pc_next = trap_target;
    else if (is_mret) pc_next = csr_mepc;
    else if (redirect) pc_next = pc_target;
    else pc_next = pc_plus4;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc_q <= `RESET_VECTOR;
    else pc_q <= pc_next;
  end

  /* 存储器写：异常时压制 */
  assign dmem_we    = mem_write & ~trap;
  assign dmem_be    = store_be;
  assign dmem_wdata = store_wdata;

  /* ============================================================
   * 13. 观测
   * ============================================================ */
  assign dbg_pc     = pc_q;
  assign dbg_commit = ~trap;
  assign dbg_trap   = trap;

endmodule
