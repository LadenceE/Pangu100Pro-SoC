/* ============================================================
 * 裸机启动代码（crt0）
 *
 * 复位后从 0x8000_0000 的 _start 开始执行：
 *   1. 建立栈指针
 *   2. 调用 main
 *   3. main 返回后写 tohost = 1（PASS），并自旋
 *
 * tohost/fromhost 沿用 riscv-tests 约定：
 *   - 32 位写 tohost        -> 测试编号 / 结果
 *   - 紧随其后写 tohost+4   -> 高位清零，表示"这是最终值"
 * 这样同一个 testbench 既能跑自研程序也能跑官方测试套件。
 * ============================================================ */

    .section .text.init, "ax", @progbits
    .globl _start
    .type  _start, @function

_start:
    /* 关中断，避免 main 建立环境前被中断打断 */
    csrw    mie, zero

    /* 建立栈 */
    la      sp, _stack_top

    /* 跳转到 C 入口 */
    call    main

    /* main 返回 -> PASS */
    li      t0, 1
    la      t1, tohost
    sw      t0, 0(t1)
    sw      zero, 4(t1)

.Lhang:
    j       .Lhang

    .size _start, . - _start


/* ------------------------------------------------------------
 * 测试结果区（riscv-tests 约定）
 * ------------------------------------------------------------ */
    .pushsection .tohost, "aw", @progbits
    .align 6
    .globl tohost
    .type  tohost, @object
tohost:
    .word 0
    .word 0
    .size tohost, 8

    .align 6
    .globl fromhost
    .type  fromhost, @object
fromhost:
    .word 0
    .word 0
    .size fromhost, 8
    .popsection
