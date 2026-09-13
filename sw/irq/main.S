/* ============================================================
 * M-mode 中断测试（纯汇编，需精确控制 trap 流程）
 *
 * 覆盖 docs/PLAN.md 阶段 4 的验收项，测试两条路径：
 *   A. mtvec 直接模式（mode=0）：定时器中断 -> trap -> mret 返回
 *   B. mtvec 向量模式（mode=1）：中断应跳 BASE + 4×cause，异常仍跳 BASE
 *
 * 通过标准：全部检查通过后写 tohost = 1。
 * 失败时写 tohost = 失败点编号（TB 会报非 1 即为 FAIL）。
 *
 * 定时器中断由 testbench 通过 +IRQ_AT=<周期数> 拉高 irq_timer（电平保持）。
 * 因此 handler 里必须关掉 MTIE，否则 mret 后会立刻重入。
 * ============================================================ */

    .section .text
    .globl main
    .type  main, @function

#define FAIL(n)                 \
        li      t0, n;          \
        j       report_fail

main:
    /* ------------------------------------------------------------
     * 准备：清空所有中断使能，装好直接模式的 handler
     * ------------------------------------------------------------ */
    csrw    mie, zero
    csrw    mip, zero
    la      t0, trap_handler
    csrw    mtvec, t0

    /* ============================================================
     * 阶段 A：直接模式 + 定时器中断
     * ============================================================ */
    li      s1, 0                   /* 中断已发生的标志 */
    li      s2, 0                   /* handler 里检查失败的原因码 */

    /* 使能 MTIE（mie.bit7）与全局 MIE（mstatus.bit3） */
    li      t0, 0x80
    csrs    mie, t0
    li      t0, 0x8
    csrs    mstatus, t0

    /* 自旋等待中断。s1 由 handler 置 1 */
    li      s3, 0
1:
    addi    s3, s3, 1
    li      t0, 3000
    bgeu    s3, t0, 2f              /* 超时保护：等太久说明中断没来 */
    beqz    s1, 1b
    j       3f
2:
    FAIL(11)                        /* A: 中断从未到达 */
3:

    /* handler 里的检查若有失败，原因码已被带出来 */
    bnez    s2, 4f
    j       5f
4:
    mv      t0, s2
    j       report_fail
5:

    /* ============================================================
     * 阶段 B：向量模式
     * 中断（cause=7）应跳 BASE + 4*7 = BASE + 28，而【异常】仍跳 BASE
     * ============================================================ */
    la      t0, vec_table
    ori     t0, t0, 1               /* mode = 1（向量） */
    csrw    mtvec, t0

    li      s1, 0
    li      s2, 0
    li      s4, 0                   /* 向量入口是否被命中 */

    /* 重新使能定时器中断 */
    li      t0, 0x80
    csrs    mie, t0
    li      t0, 0x8
    csrs    mstatus, t0

    li      s3, 0
6:
    addi    s3, s3, 1
    li      t0, 3000
    bgeu    s3, t0, 7f
    beqz    s1, 6b
    j       8f
7:
    FAIL(12)                        /* B: 中断从未到达 */
8:

    bnez    s2, 9f
    j       10f
9:
    mv      t0, s2
    j       report_fail
10:

    /* ============================================================
     * 全部通过
     * ============================================================ */
    li      t0, 1
    la      t1, tohost
    sw      t0, 0(t1)
    sw      zero, 4(t1)
11:
    j       11b

/* ------------------------------------------------------------
 * 失败上报：t0 = 失败点编号
 * ------------------------------------------------------------ */
report_fail:
    la      t1, tohost
    sw      t0, 0(t1)
    sw      zero, 4(t1)
12:
    j       12b

/* ============================================================
 * 直接模式的 trap handler（mtvec mode=0）
 * ============================================================ */
    .align 2
    .globl trap_handler
trap_handler:
    /* --- 校验 mcause = 0x8000_0007（机器定时器中断）--- */
    csrr    t0, mcause
    li      t1, 0x80000007
    bne     t0, t1, th_bad_cause

    /* --- 校验 mstatus：进入 trap 时 MIE 清 0、MPIE 存旧值 --- */
    csrr    t0, mstatus
    andi    t1, t0, 0x8             /* MIE 应为 0 */
    bnez    t1, th_bad_mstatus
    andi    t1, t0, 0x80            /* MPIE 应为 1（进入前 MIE=1） */
    beqz    t1, th_bad_mstatus

    /* --- 校验 mepc：应落在主流程的自旋循环里（非 0、且是 4 字节对齐）--- */
    csrr    t0, mepc
    beqz    t0, th_bad_mepc
    andi    t1, t0, 3
    bnez    t1, th_bad_mepc

    /* --- 校验 mtval：中断的 mtval 应为 0 --- */
    csrr    t0, mtval
    bnez    t0, th_bad_mtval

    /* --- 关掉定时器中断使能（电平保持，否则会立刻重入）--- */
    li      t0, 0x80
    csrc    mie, t0

    li      s4, 1                   /* 非向量入口被命中 */
    li      s1, 1
    mret

th_bad_cause:    li s2, 21; li s1, 1; mret
th_bad_mstatus:  li s2, 22; li s1, 1; mret
th_bad_mepc:     li s2, 23; li s1, 1; mret
th_bad_mtval:    li s2, 24; li s1, 1; mret

/* ============================================================
 * 向量模式的向量表（mtvec mode=1）
 *   异常 -> BASE + 0
 *   中断 cause n -> BASE + 4n
 * 定时器中断 cause=7，所以入口在 BASE + 28
 * ============================================================ */
    .align 4
vec_table:
    j   vec_unexpected      /*  0 : 指令地址错位（异常，应走 BASE） */
    j   vec_unexpected      /*  1 */
    j   vec_unexpected      /*  2 */
    j   vec_unexpected      /*  3 : 软件中断 */
    j   vec_unexpected      /*  4 */
    j   vec_unexpected      /*  5 */
    j   vec_unexpected      /*  6 */
    j   vec_timer           /*  7 : 定时器中断  <- 期望落到这里 */
    j   vec_unexpected      /*  8 */
    j   vec_unexpected      /*  9 */
    j   vec_unexpected      /* 10 */
    j   vec_unexpected      /* 11 : 外部中断 */

/* 走到了错误的向量入口 */
vec_unexpected:
    li      s2, 31
    li      s1, 1
    mret

/* 正确的定时器向量入口 */
vec_timer:
    csrr    t0, mcause
    li      t1, 0x80000007
    bne     t0, t1, vec_bad_cause

    li      t0, 0x80
    csrc    mie, t0                 /* 关掉 MTIE，避免立即重入 */

    li      s1, 1
    mret

vec_bad_cause:
    li      s2, 32
    li      s1, 1
    mret
