/* ============================================================
 * M-mode CSR 组
 *
 * 实现范围（对应 docs/PLAN.md 阶段 1 / 阶段 4）：
 *   mstatus  —— 只保留 MIE / MPIE；MPP 恒为 2'b11（本核只有 M 模式）
 *   misa     —— 只读，仅置位 I 扩展、MXL=1（32 位）
 *   mie/mip  —— 中断使能 / 挂起。阶段 1 先做成可读写寄存器，
 *               阶段 4 再把 MTIP/MEIP 接到定时器与外设。
 *   mtvec    —— WARL：mode 只接受 0(直接)/1(向量)，其余钳到 0
 *   mepc     —— WARL：IALIGN=32，低 2 位强制为 0
 *   mcause / mtval / mscratch —— 全 32 位可读写
 *   mcycle / minstret（含高 32 位）—— 只读计数器
 *   mvendorid / marchid / mimpid / mhartid —— 只读 0
 *
 * 读不存在的 CSR 会把 rvalid 拉低，由 core 转成非法指令异常。
 * （RISC-V 规定：访问不存在的 CSR 是非法指令，不是访问 fault。）
 * ============================================================ */

`include "rv32i_defs.svh"

module csr_file (
    input logic clk,
    input logic rst_n,

    /* ---- 组合读 ---- */
    input  logic [11:0] raddr,
    output logic [31:0] rdata,
    output logic        rvalid,

    /* ---- 同步写（CSR 指令）---- */
    input logic        wr_en,
    input logic [11:0] wr_addr,
    input logic [31:0] wr_data,

    /* ---- 陷入 ---- */
    input logic        trap_en,
    input logic [31:0] trap_cause,
    input logic [31:0] trap_epc,
    input logic [31:0] trap_tval,

    /* ---- mret ---- */
    input logic mret_en,

    /* ---- 计数器：本周期是否 retire 了一条指令 ---- */
    input logic retire,

    /* ---- 供 core 使用的输出 ---- */
    output logic [31:0] mtvec,
    output logic [31:0] mepc,
    output logic        mstatus_mie,
    output logic [31:0] mie,
    output logic [31:0] mip
);

  /* ---------------- 状态 ---------------- */
  logic        mstatus_mie_q;
  logic        mstatus_mpie_q;
  logic [31:0] mtvec_q;
  logic [31:0] mepc_q;
  logic [31:0] mcause_q;
  logic [31:0] mtval_q;
  logic [31:0] mscratch_q;
  logic [31:0] mie_q;
  logic [31:0] mip_q;

  logic [63:0] mcycle_q;
  logic [63:0] minstret_q;

  /* mstatus 读值：
     bit3=MIE, bit7=MPIE, bit12:11=MPP(恒 11)，其余 0 */
  logic [31:0] mstatus_rd;
  assign mstatus_rd  = {19'b0, 2'b11, 3'b0, mstatus_mpie_q, 3'b0, mstatus_mie_q, 3'b0};

  assign mtvec       = mtvec_q;
  assign mepc        = mepc_q;
  assign mstatus_mie = mstatus_mie_q;
  assign mie         = mie_q;
  assign mip         = mip_q;

  /* ---------------- 组合读 ---------------- */
  always_comb begin
    rvalid = 1'b1;
    case (raddr)
      `CSR_MSTATUS:   rdata = mstatus_rd;
      `CSR_MISA:      rdata = `MISA_VALUE;
      `CSR_MIE:       rdata = mie_q;
      `CSR_MTVEC:     rdata = mtvec_q;
      `CSR_MSCRATCH:  rdata = mscratch_q;
      `CSR_MEPC:      rdata = mepc_q;
      `CSR_MCAUSE:    rdata = mcause_q;
      `CSR_MTVAL:     rdata = mtval_q;
      `CSR_MIP:       rdata = mip_q;
      `CSR_MCYCLE:    rdata = mcycle_q[31:0];
      `CSR_MINSTRET:  rdata = minstret_q[31:0];
      `CSR_MCYCLEH:   rdata = mcycle_q[63:32];
      `CSR_MINSTRETH: rdata = minstret_q[63:32];
      `CSR_MVENDORID: rdata = 32'h0;
      `CSR_MARCHID:   rdata = 32'h0;
      `CSR_MIMPID:    rdata = 32'h0;
      `CSR_MHARTID:   rdata = 32'h0;
      default: begin
        rdata  = 32'h0;
        rvalid = 1'b0;
      end
    endcase
  end

  /* WARL 写入值 */
  logic [31:0] mtvec_wr;
  assign mtvec_wr = {wr_data[31:2], (wr_data[1:0] <= 2'd1) ? wr_data[1:0] : 2'b00};

  /* ---------------- 时序更新 ---------------- */
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mstatus_mie_q  <= 1'b0;
      mstatus_mpie_q <= 1'b0;
      mtvec_q        <= 32'h0;
      mepc_q         <= 32'h0;
      mcause_q       <= 32'h0;
      mtval_q        <= 32'h0;
      mscratch_q     <= 32'h0;
      mie_q          <= 32'h0;
      mip_q          <= 32'h0;
      mcycle_q       <= 64'h0;
      minstret_q     <= 64'h0;
    end else begin
      /* 计数器 */
      mcycle_q <= mcycle_q + 64'd1;
      if (retire) minstret_q <= minstret_q + 64'd1;

      /* 陷入优先于 CSR 写；两者不会同周期发生（core 保证） */
      if (trap_en) begin
        mepc_q         <= trap_epc;
        mcause_q       <= trap_cause;
        mtval_q        <= trap_tval;
        mstatus_mpie_q <= mstatus_mie_q;
        mstatus_mie_q  <= 1'b0;
      end else if (mret_en) begin
        mstatus_mie_q  <= mstatus_mpie_q;
        mstatus_mpie_q <= 1'b1;
      end else if (wr_en) begin
        case (wr_addr)
          `CSR_MSTATUS: begin
            mstatus_mie_q  <= wr_data[`MSTATUS_MIE];
            mstatus_mpie_q <= wr_data[`MSTATUS_MPIE];
          end
          `CSR_MIE:      mie_q <= wr_data;
          `CSR_MTVEC:    mtvec_q <= mtvec_wr;
          `CSR_MSCRATCH: mscratch_q <= wr_data;
          /* mepc 低 2 位强制 0（IALIGN=32） */
          `CSR_MEPC:     mepc_q <= {wr_data[31:2], 2'b00};
          `CSR_MCAUSE:   mcause_q <= wr_data;
          `CSR_MTVAL:    mtval_q <= wr_data;
          `CSR_MIP:      mip_q <= wr_data;
          default:       ;  /* 只读 CSR 的写入已在 core 侧拦下 */
        endcase
      end
    end
  end

endmodule
