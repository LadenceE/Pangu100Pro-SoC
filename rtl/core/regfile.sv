/* ============================================================
 * 通用寄存器堆 —— 32 x 32bit，两读一写
 *
 * - x0 恒为 0：读端口直接返回 0，写端口忽略对 x0 的写。
 * - 读是组合逻辑，写是时钟上升沿。
 * - 同周期"写后读"由写回级的数据前递保证，不在这里做内部旁路
 *   （单周期核天然不发生；流水线核在阶段 3 用前递解决）。
 * - 复位时清零全部寄存器：riscv-tests 会先写后读，但清零可以
 *   让未初始化读变成确定值而不是 X，方便调试。
 * ============================================================ */

`include "rv32i_defs.svh"

module regfile (
    input logic clk,
    input logic rst_n,

    /* 写端口 */
    input logic        we,
    input logic [ 4:0] waddr,
    input logic [31:0] wdata,

    /* 读端口 A */
    input  logic [ 4:0] raddr_a,
    output logic [31:0] rdata_a,

    /* 读端口 B */
    input  logic [ 4:0] raddr_b,
    output logic [31:0] rdata_b
);

  logic [31:0] regs[32];

  assign rdata_a = (raddr_a == 5'd0) ? 32'h0 : regs[raddr_a];
  assign rdata_b = (raddr_b == 5'd0) ? 32'h0 : regs[raddr_b];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int unsigned i = 0; i < 32; i++) regs[i] <= 32'h0;
    end else if (we && (waddr != 5'd0)) begin
      regs[waddr] <= wdata;
    end
  end

endmodule
