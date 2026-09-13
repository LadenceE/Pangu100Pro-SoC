/* ============================================================
 * RV32I 核心公共定义
 *
 * 刻意用 `localparam` + `logic` 向量而不是 SystemVerilog 的
 * package / typedef enum：
 *   - Icarus 12 与 Verilator 5 都支持 package，但 PDS ADS 综合器
 *     的 SV 支持程度本机无法验证（还没拿到 License），
 *     所以选兼容性最大的写法。
 *   - 头文件用 `include 引入，避免 package 的编译顺序问题。
 * ============================================================ */

`ifndef RV32I_DEFS_SVH
`define RV32I_DEFS_SVH

/* ---------- ALU 操作 ---------- */
`define ALU_ADD      5'd0
`define ALU_SUB      5'd1
`define ALU_SLL      5'd2
`define ALU_SLT      5'd3
`define ALU_SLTU     5'd4
`define ALU_XOR      5'd5
`define ALU_SRL      5'd6
`define ALU_SRA      5'd7
`define ALU_OR       5'd8
`define ALU_AND      5'd9
`define ALU_PASS_B   5'd10   /* 直接传 B（用于 LUI） */

/* ---------- 立即数类型 ---------- */
`define IMM_I        3'd0
`define IMM_S        3'd1
`define IMM_B        3'd2
`define IMM_J        3'd3
`define IMM_U        3'd4
`define IMM_NONE     3'd5    /* 立即数为 0 */

/* ---------- 写回源 ---------- */
`define WB_ALU       2'd0
`define WB_MEM       2'd1
`define WB_PC4       2'd2    /* JAL/JALR 的返回地址 */
`define WB_CSR       2'd3

/* ---------- 操作数 A 源 ---------- */
`define OPA_RS1      1'b0
`define OPA_PC       1'b1

/* ---------- 操作数 B 源 ---------- */
`define OPB_RS2      1'b0
`define OPB_IMM      1'b1

/* ---------- CSR 操作 ---------- */
`define CSR_NONE     2'd0
`define CSR_RW       2'd1    /* csrrw / csrrwi */
`define CSR_RS       2'd2    /* csrrs / csrrsi */
`define CSR_RC       2'd3    /* csrrc / csrrci */

/* ---------- 访存宽度 ---------- */
`define MSIZE_B      2'd0
`define MSIZE_H      2'd1
`define MSIZE_W      2'd2

/* ---------- 分支条件 ---------- */
`define BR_NONE      3'd0    /* 不是分支指令 */
`define BR_EQ        3'd1
`define BR_NE        3'd2
`define BR_LT        3'd3    /* 有符号 */
`define BR_GE        3'd4    /* 有符号 */
`define BR_LTU       3'd5    /* 无符号 */
`define BR_GEU       3'd6    /* 无符号 */

/* ---------- 异常原因（mcause）----------
 * 高位置 1 表示中断；这里只定义异常（同步）原因。
 * 中断原因在阶段 4 加入。 */
`define EXC_INST_MISALIGNED   32'd0
`define EXC_INST_ACCESS       32'd1
`define EXC_ILLEGAL           32'd2
`define EXC_BREAKPOINT        32'd3
`define EXC_LOAD_MISALIGNED   32'd4
`define EXC_LOAD_ACCESS       32'd5
`define EXC_STORE_MISALIGNED  32'd6
`define EXC_STORE_ACCESS      32'd7
`define EXC_ECALL_M           32'd11

/* 中断位（mcause 最高位） */
`define MCAUSE_INT_BIT        32'h8000_0000

/* ---------- CSR 地址 ---------- */
`define CSR_MSTATUS    12'h300
`define CSR_MISA       12'h301
`define CSR_MIE        12'h304
`define CSR_MTVEC      12'h305
`define CSR_MSCRATCH   12'h340
`define CSR_MEPC       12'h341
`define CSR_MCAUSE     12'h342
`define CSR_MTVAL      12'h343
`define CSR_MIP        12'h344
`define CSR_MCYCLE     12'hB00
`define CSR_MINSTRET   12'hB02
`define CSR_MCYCLEH    12'hB80
`define CSR_MINSTRETH  12'hB82
`define CSR_MCOUNTINHIBIT 12'h320

/* PMP（只实现 CSR 与 WARL 语义，见 csr_file.sv 顶部的说明） */
`define CSR_PMPCFG0    12'h3A0
`define CSR_PMPCFG3    12'h3A3
`define CSR_PMPADDR0   12'h3B0
`define CSR_PMPADDR15  12'h3BF

/* Sdtrig 调试触发器：硬连线为"无触发器"，见 csr_file.sv */
`define CSR_TSELECT    12'h7A0
`define CSR_TDATA1     12'h7A1
`define CSR_TDATA3     12'h7A3
`define CSR_TINFO      12'h7A4
`define CSR_TCONTROL   12'h7A5

/* Zicntr 非特权计数器（只读，镜像 mcycle/minstret） */
`define CSR_CYCLE      12'hC00
`define CSR_INSTRET    12'hC02
`define CSR_CYCLEH     12'hC80
`define CSR_INSTRETH   12'hC82

/* 中断原因码（mcause 低位置，配合最高位 1 使用） */
`define IRQ_M_SOFT     5'd3    /* MSIP：机器软件中断 */
`define IRQ_M_TIMER    5'd7    /* MTIP：机器定时器中断 */
`define IRQ_M_EXT      5'd11   /* MEIP：机器外部中断 */

`define CSR_MVENDORID  12'hF11
`define CSR_MARCHID    12'hF12
`define CSR_MIMPID     12'hF13
`define CSR_MHARTID    12'hF14

/* mstatus 字段位置 */
`define MSTATUS_MIE    3       /* 全局中断使能 */
`define MSTATUS_MPIE   7       /* 陷入前的中断使能 */
`define MSTATUS_MPP    12:11   /* 陷入前的特权级（本核只用 M，恒 11） */

/* misa：RV32I + 无扩展。MXL=1(32位) << 30，仅置位 I */
`define MISA_VALUE     32'h4000_0100

/* 复位向量（与 sw/common/link.ld 一致） */
`define RESET_VECTOR   32'h8000_0000

`endif /* RV32I_DEFS_SVH */
