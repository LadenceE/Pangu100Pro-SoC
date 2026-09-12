/* ============================================================
 * 主译码器（纯组合）
 *
 * 输入一条指令，输出全部控制信号。不包含任何状态，
 * 因此阶段 2 流水线化时本模块可以原样搬到 ID 级复用。
 *
 * 非法指令判定覆盖：
 *   - 未知 opcode
 *   - LOAD/STORE 的非法 funct3
 *   - BRANCH 的非法 funct3
 *   - JALR 的 funct3 != 000
 *   - OP / OP-IMM 的非法 funct7（如 SLLI 的 shamt 高位非 0）
 *   - SYSTEM 的保留编码（funct3 = 100，非 ECALL/EBREAK/MRET/WFI）
 * 注意：地址错位与访问 fault 不在这里判，它们依赖运行时的地址值，
 *       放在 rv32i_core 的访存路径上。
 * ============================================================ */

`include "rv32i_defs.svh"

module decoder (
    input logic [31:0] inst,

    /* 字段 */
    output logic [4:0] rs1,
    output logic [4:0] rs2,
    output logic [4:0] rd,

    /* 立即数 */
    output logic [2:0] imm_type,

    /* 执行 */
    output logic [4:0] alu_op,
    output logic       opa_sel,
    output logic       opb_sel,

    /* 写回 */
    output logic       reg_we,
    output logic [1:0] wb_sel,

    /* 访存 */
    output logic       mem_read,
    output logic       mem_write,
    output logic [1:0] mem_size,
    output logic       mem_unsigned,

    /* 控制流 */
    output logic [2:0] branch_op,
    output logic       jump,
    output logic       jump_reg,

    /* CSR */
    output logic [ 1:0] csr_op,
    output logic [11:0] csr_addr,
    output logic        csr_uimm,

    /* 系统 */
    output logic is_ecall,
    output logic is_ebreak,
    output logic is_mret,
    output logic is_fence_i,

    /* 非法指令 */
    output logic illegal
);

  logic [6:0] opcode;
  logic [2:0] funct3;
  logic [6:0] funct7;

  assign opcode   = inst[6:0];
  assign funct3   = inst[14:12];
  assign funct7   = inst[31:25];

  assign rs1      = inst[19:15];
  assign rs2      = inst[24:20];
  assign rd       = inst[11:7];
  assign csr_addr = inst[31:20];

  always_comb begin
    /* ---- 默认：全部无效 ---- */
    imm_type     = `IMM_NONE;
    alu_op       = `ALU_ADD;
    opa_sel      = `OPA_RS1;
    opb_sel      = `OPB_IMM;
    reg_we       = 1'b0;
    wb_sel       = `WB_ALU;
    mem_read     = 1'b0;
    mem_write    = 1'b0;
    mem_size     = `MSIZE_W;
    mem_unsigned = 1'b0;
    branch_op    = `BR_NONE;
    jump         = 1'b0;
    jump_reg     = 1'b0;
    csr_op       = `CSR_NONE;
    csr_uimm     = 1'b0;
    is_ecall     = 1'b0;
    is_ebreak    = 1'b0;
    is_mret      = 1'b0;
    is_fence_i   = 1'b0;
    illegal      = 1'b0;

    case (opcode)

      /* ---------------- LUI ---------------- */
      7'b0110111: begin
        imm_type = `IMM_U;
        alu_op   = `ALU_PASS_B;
        reg_we   = 1'b1;
      end

      /* ---------------- AUIPC ---------------- */
      7'b0010111: begin
        imm_type = `IMM_U;
        alu_op   = `ALU_ADD;
        opa_sel  = `OPA_PC;
        reg_we   = 1'b1;
      end

      /* ---------------- JAL ---------------- */
      7'b1101111: begin
        imm_type = `IMM_J;
        reg_we   = 1'b1;
        wb_sel   = `WB_PC4;
        jump     = 1'b1;
        jump_reg = 1'b0;
      end

      /* ---------------- JALR ---------------- */
      7'b1100111: begin
        if (funct3 == 3'b000) begin
          imm_type = `IMM_I;
          alu_op   = `ALU_ADD;
          opb_sel  = `OPB_IMM;
          reg_we   = 1'b1;
          wb_sel   = `WB_PC4;
          jump     = 1'b1;
          jump_reg = 1'b1;
        end else begin
          illegal = 1'b1;
        end
      end

      /* ---------------- BRANCH ---------------- */
      7'b1100011: begin
        imm_type = `IMM_B;
        case (funct3)
          3'b000:  branch_op = `BR_EQ;
          3'b001:  branch_op = `BR_NE;
          3'b100:  branch_op = `BR_LT;
          3'b101:  branch_op = `BR_GE;
          3'b110:  branch_op = `BR_LTU;
          3'b111:  branch_op = `BR_GEU;
          default: illegal = 1'b1;
        endcase
      end

      /* ---------------- LOAD ---------------- */
      7'b0000011: begin
        imm_type = `IMM_I;
        alu_op   = `ALU_ADD;
        opb_sel  = `OPB_IMM;
        mem_read = 1'b1;
        reg_we   = 1'b1;
        wb_sel   = `WB_MEM;
        case (funct3)
          3'b000: begin
            mem_size     = `MSIZE_B;
            mem_unsigned = 1'b0;
          end
          3'b001: begin
            mem_size     = `MSIZE_H;
            mem_unsigned = 1'b0;
          end
          3'b010: begin
            mem_size     = `MSIZE_W;
            mem_unsigned = 1'b0;
          end
          3'b100: begin
            mem_size     = `MSIZE_B;
            mem_unsigned = 1'b1;
          end
          3'b101: begin
            mem_size     = `MSIZE_H;
            mem_unsigned = 1'b1;
          end
          default: illegal = 1'b1;
        endcase
      end

      /* ---------------- STORE ---------------- */
      7'b0100011: begin
        imm_type  = `IMM_S;
        alu_op    = `ALU_ADD;
        opb_sel   = `OPB_IMM;
        mem_write = 1'b1;
        case (funct3)
          3'b000:  mem_size = `MSIZE_B;
          3'b001:  mem_size = `MSIZE_H;
          3'b010:  mem_size = `MSIZE_W;
          default: illegal = 1'b1;
        endcase
      end

      /* ---------------- OP-IMM ---------------- */
      7'b0010011: begin
        imm_type = `IMM_I;
        opb_sel  = `OPB_IMM;
        reg_we   = 1'b1;
        case (funct3)
          3'b000:  alu_op = `ALU_ADD;  // ADDI
          3'b010:  alu_op = `ALU_SLT;  // SLTI
          3'b011:  alu_op = `ALU_SLTU;  // SLTIU
          3'b100:  alu_op = `ALU_XOR;  // XORI
          3'b110:  alu_op = `ALU_OR;  // ORI
          3'b111:  alu_op = `ALU_AND;  // ANDI
          3'b001: begin  // SLLI：RV32I 要求 funct7 == 0
            if (funct7 == 7'b0000000) alu_op = `ALU_SLL;
            else illegal = 1'b1;
          end
          3'b101: begin  // SRLI / SRAI
            if (funct7 == 7'b0000000) alu_op = `ALU_SRL;
            else if (funct7 == 7'b0100000) alu_op = `ALU_SRA;
            else illegal = 1'b1;
          end
          default: illegal = 1'b1;
        endcase
      end

      /* ---------------- OP ----------------
         R 型两个操作数都来自寄存器，必须显式把 opb_sel 改成 OPB_RS2。
         默认值是 OPB_IMM（服务于 I 型），漏掉这行会让 add 变成 rs1+0。 */
      7'b0110011: begin
        reg_we  = 1'b1;
        opb_sel = `OPB_RS2;
        case (funct3)
          3'b000: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_ADD;
            else if (funct7 == 7'b0100000) alu_op = `ALU_SUB;
            else illegal = 1'b1;
          end
          3'b001: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_SLL;
            else illegal = 1'b1;
          end
          3'b010: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_SLT;
            else illegal = 1'b1;
          end
          3'b011: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_SLTU;
            else illegal = 1'b1;
          end
          3'b100: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_XOR;
            else illegal = 1'b1;
          end
          3'b101: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_SRL;
            else if (funct7 == 7'b0100000) alu_op = `ALU_SRA;
            else illegal = 1'b1;
          end
          3'b110: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_OR;
            else illegal = 1'b1;
          end
          3'b111: begin
            if (funct7 == 7'b0000000) alu_op = `ALU_AND;
            else illegal = 1'b1;
          end
          default: illegal = 1'b1;
        endcase
      end

      /* ---------------- MISC-MEM ---------------- */
      7'b0001111: begin
        case (funct3)
          3'b000:  ;  /* FENCE：顺序执行且无 Cache，视为 nop */
          3'b001:  is_fence_i = 1'b1;  /* FENCE.I：同上 */
          default: illegal = 1'b1;
        endcase
      end

      /* ---------------- SYSTEM ---------------- */
      7'b1110011: begin
        case (funct3)
          3'b000: begin
            case (inst[31:20])
              12'h000: is_ecall = 1'b1;
              12'h001: is_ebreak = 1'b1;
              12'h302: is_mret = 1'b1;
              12'h105: ;  /* WFI：本核无睡眠，视为 nop */
              default: illegal = 1'b1;
            endcase
          end
          3'b001:  csr_op = `CSR_RW;
          3'b010:  csr_op = `CSR_RS;
          3'b011:  csr_op = `CSR_RC;
          3'b101: begin
            csr_op   = `CSR_RW;
            csr_uimm = 1'b1;
          end
          3'b110: begin
            csr_op   = `CSR_RS;
            csr_uimm = 1'b1;
          end
          3'b111: begin
            csr_op   = `CSR_RC;
            csr_uimm = 1'b1;
          end
          default: illegal = 1'b1;  /* 3'b100 保留 */
        endcase

        /* CSR 指令统一：读出旧值写回 rd */
        if (csr_op != `CSR_NONE) begin
          reg_we = 1'b1;
          wb_sel = `WB_CSR;
        end
      end

      default: illegal = 1'b1;

    endcase
  end

endmodule
