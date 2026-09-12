/* ============================================================
 * 算术逻辑单元
 *
 * 纯组合。SLT/SLTU 输出 0/1 而不是比较结果的符号位，
 * 这样写回通路不需要额外处理。
 * 移位量取 b[4:0]，符合 RV32 的 5 位移位量语义。
 * ============================================================ */

`include "rv32i_defs.svh"

module alu (
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [ 4:0] op,
    output logic [31:0] y,
    output logic        zero
);

  logic [4:0] shamt;
  assign shamt = b[4:0];

  always_comb begin
    case (op)
      `ALU_ADD:    y = a + b;
      `ALU_SUB:    y = a - b;
      `ALU_SLL:    y = a << shamt;
      `ALU_SLT:    y = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
      `ALU_SLTU:   y = (a < b) ? 32'd1 : 32'd0;
      `ALU_XOR:    y = a ^ b;
      `ALU_SRL:    y = a >> shamt;
      `ALU_SRA:    y = $signed(a) >>> shamt;
      `ALU_OR:     y = a | b;
      `ALU_AND:    y = a & b;
      `ALU_PASS_B: y = b;
      default:     y = 32'h0;
    endcase
  end

  assign zero = (y == 32'h0);

endmodule
