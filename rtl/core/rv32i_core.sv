/* ============================================================
 * RV32I 核顶层包装
 *
 * 用 PIPELINED 参数在两种实现之间选择：
 *   PIPELINED = 1 -> rv32i_pipeline（五级流水线，主实现）
 *   PIPELINED = 0 -> rv32i_single  （单周期基线，保留用于 A/B 对比）
 *
 * 两者端口完全一致，因此 testbench、存储器模型、riscv-tests 运行脚本
 * 都可以共用一套。切换方式：
 *     iverilog -Ptb_rv32i_core.IMPL=0 ...    # 编译出单周期版本
 *
 * 保留单周期版本的价值：它是阶段 1 已验收的"黄金参考"，
 * 流水线出问题时可以用同一套测试快速定位是实现问题还是新引入的问题。
 * ============================================================ */

module rv32i_core #(
    parameter bit PIPELINED = 1'b1
) (
    input logic clk,
    input logic rst_n,

    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    input  logic        imem_error,

    output logic [31:0] dmem_addr,
    output logic        dmem_we,
    output logic [ 7:0] dmem_be,
    output logic [63:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_error,

    /* ---- 中断请求（来自平台外设）---- */
    input logic irq_timer_i,
    input logic irq_ext_i,

    output logic [31:0] dbg_pc,
    output logic        dbg_commit,
    output logic        dbg_trap
);

  generate
    if (PIPELINED) begin : g_pipe
      rv32i_pipeline u_dut (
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
          .irq_timer_i(irq_timer_i),
          .irq_ext_i  (irq_ext_i),
          .dbg_pc     (dbg_pc),
          .dbg_commit (dbg_commit),
          .dbg_trap   (dbg_trap)
      );
    end else begin : g_single
      rv32i_single u_dut (
          .clk       (clk),
          .rst_n     (rst_n),
          .imem_addr (imem_addr),
          .imem_rdata(imem_rdata),
          .imem_error(imem_error),
          .dmem_addr (dmem_addr),
          .dmem_we   (dmem_we),
          .dmem_be   (dmem_be),
          .dmem_wdata(dmem_wdata),
          .dmem_rdata(dmem_rdata),
          .dmem_error(dmem_error),
          .dbg_pc    (dbg_pc),
          .dbg_commit(dbg_commit),
          .dbg_trap  (dbg_trap)
      );
    end
  endgenerate

endmodule
