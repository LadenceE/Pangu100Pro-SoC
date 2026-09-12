/* ============================================================
 * 立即数生成
 *
 * RV32I 的六种立即数编码。注意符号扩展与各位的错位：
 *   I: inst[31:20]
 *   S: inst[31:25] : inst[11:7]
 *   B: inst[31] : inst[7] : inst[30:25] : inst[11:8] : 0
 *   J: inst[31] : inst[19:12] : inst[20] : inst[30:21] : 0
 *   U: inst[31:12] : 0
 * 全部按有符号数做符号扩展到 32 位（U 型除外，它天然是高位）。
 * ============================================================ */

`include "rv32i_defs.svh"

module imm_gen (
    input  logic [31:0] inst,
    input  logic [ 2:0] imm_type,
    output logic [31:0] imm
);

  always_comb begin
    case (imm_type)
      `IMM_I:  imm = {{20{inst[31]}}, inst[31:20]};
      `IMM_S:  imm = {{20{inst[31]}}, inst[31:25], inst[11:7]};
      `IMM_B:  imm = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
      `IMM_J:  imm = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
      `IMM_U:  imm = {inst[31:12], 12'b0};
      default: imm = 32'h0;  /* IMM_NONE */
    endcase
  end

endmodule
