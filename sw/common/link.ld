/* ============================================================
 * 链接脚本（物理模式，M-mode，无 MMU）
 *
 * 与 riscv-tests 的 env/p/link.ld 保持同样的段布局约定，
 * 使同一个 testbench / 存储模型既能跑自研程序，也能跑官方
 * rv32ui-p-* / rv32mi-p-* 测试套件。
 *
 *   0x8000_0000  .text.init   复位向量 _start
 *   0x8000_1000  .tohost      测试结果（写 1 = PASS）
 *   0x8000_2000  .text        其余代码
 *                .rodata / .data / .bss
 *                _stack_top   栈顶（RAM 末端）
 * ============================================================ */

OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 64K
}

SECTIONS
{
    /* 注意：使用 `> RAM` 内存区后，段外的 `. = ALIGN()` 赋值会被 ld 忽略，
       必须写成段内的 `: ALIGN(n)` 形式。 */
    .text.init : ALIGN(4) {
        *(.text.init)
    } > RAM

    /* .tohost 固定在 0x8000_1000，与 riscv-tests 的 env/p/link.ld 一致，
       这样同一个 testbench 既能跑自研程序也能跑官方测试套件 */
    .tohost : ALIGN(0x1000) {
        *(.tohost)
    } > RAM

    .text : ALIGN(0x1000) {
        *(.text .text.*)
    } > RAM

    .rodata : ALIGN(16) {
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
    } > RAM

    .data : ALIGN(16) {
        *(.data .data.*)
        *(.sdata .sdata.*)
    } > RAM

    .bss : ALIGN(16) {
        *(.bss .bss.*)
        *(.sbss .sbss.*)
        *(COMMON)
    } > RAM

    /* 小数据区基址（配合 -msmall-data-limit=0 时实际不使用） */
    PROVIDE(__global_pointer$ = . + 0x800);

    PROVIDE(_heap_start = .);

    /* 栈：RAM 末端向下 4KB */
    PROVIDE(_stack_top = ORIGIN(RAM) + LENGTH(RAM) - 4);
    PROVIDE(_stack_bottom = _stack_top - 0x1000);

    /DISCARD/ : {
        *(.comment)
        *(.note.*)
        *(.eh_frame)
    }
}
