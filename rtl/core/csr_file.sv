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

    /* ---- 中断请求（来自平台外设，低有效电平）----
       MTIP / MEIP 由硬件驱动；MSIP 是 mip 里软件可写的那一位。
       参考 Ibex 的做法：mip 是**纯组合**的，这样 WFI 之类才能靠它唤醒。 */
    input logic irq_timer_i,  /* -> mip.MTIP (bit 7)  */
    input logic irq_ext_i,    /* -> mip.MEIP (bit 11) */

    /* ---- 供 core 使用的输出 ---- */
    output logic [31:0] mtvec,
    output logic [31:0] mepc,
    output logic        mstatus_mie,
    output logic [31:0] mie,
    output logic [31:0] mip,

    /* ---- 中断判定结果（给 core 用）---- */
    output logic        irq_pending_o,
    output logic [31:0] irq_cause_o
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
  logic [31:0] mip_q;  /* 只存软件可写的 MSIP，其余位来自硬件输入 */

  /* mip 的哪些位是软件可写的：只有 MSIP(bit3) */
  localparam logic [31:0] MIP_SW_MASK = 32'h0000_0008;

  logic [63:0] mcycle_q;
  logic [63:0] minstret_q;

  /* PMP：只实现 CSR 与 WARL 语义，**不做地址匹配（enforcement）**。
     参数量 G=0 即 4 字节粒度，所以 pmpaddr 全 32 位可写可读。
     对 M 模式来说未加锁（L=0）的 PMP 项本就不参与检查，而本核只有 M 模式，
     因此"不实现 enforcement"的实际影响极小 —— 但这是**已知简化**，
     不假装实现了，见 docs/PLAN.md。
     riscv-tests 的 rv32mi-p-pmpaddr 只考 CSR 边界行为（G-1 位），
     在规定 G=0 时它自己就会 pass。 */
  logic [31:0] pmpcfg_q        [ 4];
  logic [31:0] pmpaddr_q       [16];

  /* mcountinhibit：只实现 CY(bit0) 与 IR(bit2) */
  logic [31:0] mcountinhibit_q;

  /* mstatus 读值：
     bit3=MIE, bit7=MPIE, bit12:11=MPP(恒 11)，其余 0 */
  logic [31:0] mstatus_rd;
  assign mstatus_rd  = {19'b0, 2'b11, 3'b0, mstatus_mpie_q, 3'b0, mstatus_mie_q, 3'b0};

  assign mtvec       = mtvec_q;
  assign mepc        = mepc_q;
  assign mstatus_mie = mstatus_mie_q;
  assign mie         = mie_q;
  /* mip 组合而成：MSIP 来自寄存器，MTIP/MEIP 直接来自硬件输入。
     这样"外设拉高 -> 中断挂起"是零延迟的组合通路。 */
  logic [31:0] mip_comb;
  assign mip_comb = (mip_q & MIP_SW_MASK)
                  | (irq_timer_i ? 32'h0000_0080 : 32'h0000_0000)
                  | (irq_ext_i   ? 32'h0000_0800 : 32'h0000_0000);
  assign mip = mip_comb;

  /* ---- 中断判定 ----
     全局使能 mstatus.MIE 与每类使能 mie.* 相与，再按规范规定的优先级仲裁：
     多个 M 模式中断同时挂起时，处理优先级【递降】为 MEI > MSI > MTI。
     （这点反直觉但是规范原文；参考 Ibex 的实现一致。） */
  logic irq_take_req;
  logic [4:0] irq_code;

  always_comb begin
    irq_take_req = 1'b1;
    if (mie_q[`IRQ_M_EXT] & mip_comb[`IRQ_M_EXT]) begin
      irq_code = `IRQ_M_EXT;
    end else if (mie_q[`IRQ_M_SOFT] & mip_comb[`IRQ_M_SOFT]) begin
      irq_code = `IRQ_M_SOFT;
    end else if (mie_q[`IRQ_M_TIMER] & mip_comb[`IRQ_M_TIMER]) begin
      irq_code = `IRQ_M_TIMER;
    end else begin
      irq_take_req = 1'b0;
      irq_code     = 5'd0;
    end
  end

  assign irq_pending_o = mstatus_mie_q & irq_take_req;
  assign irq_cause_o   = {27'b0, irq_code};

  /* ---------------- 组合读 ---------------- */
  always_comb begin
    rvalid = 1'b1;
    case (raddr)
      `CSR_MSTATUS:       rdata = mstatus_rd;
      `CSR_MISA:          rdata = `MISA_VALUE;
      `CSR_MIE:           rdata = mie_q;
      `CSR_MTVEC:         rdata = mtvec_q;
      `CSR_MSCRATCH:      rdata = mscratch_q;
      `CSR_MEPC:          rdata = mepc_q;
      `CSR_MCAUSE:        rdata = mcause_q;
      `CSR_MTVAL:         rdata = mtval_q;
      `CSR_MIP:           rdata = mip_q;
      `CSR_MCYCLE:        rdata = mcycle_q[31:0];
      `CSR_MINSTRET:      rdata = minstret_q[31:0];
      `CSR_MCYCLEH:       rdata = mcycle_q[63:32];
      `CSR_MINSTRETH:     rdata = minstret_q[63:32];
      /* Zicntr 非特权计数器：mcycle/minstret 的只读镜像 */
      `CSR_CYCLE:         rdata = mcycle_q[31:0];
      `CSR_INSTRET:       rdata = minstret_q[31:0];
      `CSR_CYCLEH:        rdata = mcycle_q[63:32];
      `CSR_INSTRETH:      rdata = minstret_q[63:32];
      `CSR_MCOUNTINHIBIT: rdata = mcountinhibit_q;
      `CSR_MVENDORID:     rdata = 32'h0;
      `CSR_MARCHID:       rdata = 32'h0;
      `CSR_MIMPID:        rdata = 32'h0;
      `CSR_MHARTID:       rdata = 32'h0;
      default: begin
        if ((raddr >= `CSR_PMPCFG0) && (raddr <= `CSR_PMPCFG3)) begin
          rdata = pmpcfg_q[raddr[1:0]];
        end else if ((raddr >= `CSR_PMPADDR0) && (raddr <= `CSR_PMPADDR15)) begin
          rdata = pmpaddr_q[raddr[3:0]];
        end else if ((raddr >= `CSR_TSELECT) && (raddr <= `CSR_TCONTROL)) begin
          /* Sdtrig：硬连线为"无触发器"。tselect 恒 0 表示只有 1 个触发器且
             type=0（不存在）；tdata1/2/3 读出 0 也是 type=0。写入不保留，
             这是合法的 WARL 行为。riscv-tests 的 rv32mi-p-breakpoint
             会据此自动跳过各断点阶段。 */
          rdata = 32'h0;
        end else begin
          rdata  = 32'h0;
          rvalid = 1'b0;
        end
      end
    endcase
  end

  /* WARL 写入值 */
  logic [31:0] mtvec_wr;
  assign mtvec_wr = {wr_data[31:2], (wr_data[1:0] <= 2'd1) ? wr_data[1:0] : 2'b00};

  /* ---------------- 时序更新 ---------------- */
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mstatus_mie_q   <= 1'b0;
      mstatus_mpie_q  <= 1'b0;
      mtvec_q         <= 32'h0;
      mepc_q          <= 32'h0;
      mcause_q        <= 32'h0;
      mtval_q         <= 32'h0;
      mscratch_q      <= 32'h0;
      mie_q           <= 32'h0;
      mip_q           <= 32'h0;
      mcycle_q        <= 64'h0;
      minstret_q      <= 64'h0;
      mcountinhibit_q <= 32'h0;
      for (int unsigned i = 0; i < 4; i++) pmpcfg_q[i] <= 32'h0;
      for (int unsigned i = 0; i < 16; i++) pmpaddr_q[i] <= 32'h0;
    end else begin
      /* ---- 计数器 ----
         写入与自增必须统一成**单一 64 位赋值**，不能"全宽自增 + 半宽写入"混用：
         那样写 minstreth 时高 32 位被替换、低 32 位却仍在自增，拼出来的值
         是错位的（instret_overflow 的 test 3 正是抓这个）。
         语义上：任何对 minstret/minstreth 的写都抑制本拍自增 ——
         规范要求"写入的值就是下一条指令读到的值"，所以写 instreth 也抑制自增。 */
      if (wr_en && (wr_addr == `CSR_MINSTRET)) begin
        minstret_q <= {minstret_q[63:32], wr_data};
      end else if (wr_en && (wr_addr == `CSR_MINSTRETH)) begin
        minstret_q <= {wr_data, minstret_q[31:0]};
      end else if (retire && !mcountinhibit_q[2]) begin
        minstret_q <= minstret_q + 64'd1;
      end

      if (wr_en && (wr_addr == `CSR_MCYCLE)) begin
        mcycle_q <= {mcycle_q[63:32], wr_data};
      end else if (wr_en && (wr_addr == `CSR_MCYCLEH)) begin
        mcycle_q <= {wr_data, mcycle_q[31:0]};
      end else if (!mcountinhibit_q[0]) begin
        mcycle_q <= mcycle_q + 64'd1;
      end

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
          `CSR_MIE:           mie_q <= wr_data;
          `CSR_MTVEC:         mtvec_q <= mtvec_wr;
          `CSR_MSCRATCH:      mscratch_q <= wr_data;
          /* mepc 低 2 位强制 0（IALIGN=32） */
          `CSR_MEPC:          mepc_q <= {wr_data[31:2], 2'b00};
          `CSR_MCAUSE:        mcause_q <= wr_data;
          `CSR_MCOUNTINHIBIT: mcountinhibit_q <= wr_data & 32'h0000_0005;
          `CSR_MTVAL:         mtval_q <= wr_data;
          `CSR_MIP:           mip_q <= wr_data;
          default: begin
            if ((wr_addr >= `CSR_PMPCFG0) && (wr_addr <= `CSR_PMPCFG3)) begin
              pmpcfg_q[wr_addr[1:0]] <= wr_data;
            end else if ((wr_addr >= `CSR_PMPADDR0) && (wr_addr <= `CSR_PMPADDR15)) begin
              pmpaddr_q[wr_addr[3:0]] <= wr_data;
            end
            /* tselect/tdata* 写入直接丢弃（硬连线为无触发器） */
          end
        endcase
      end
    end
  end

endmodule
