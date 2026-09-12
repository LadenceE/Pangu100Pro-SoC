/* ============================================================
 * 最小 math.h —— 只为让上游 barebones/cvt.c 能编译
 *
 * 为什么需要这个文件：
 *   cvt.c（ee_printf 打印 %f 用到的浮点转字符串代码）里写着
 *   `#include <math.h>` 并调用 modf()。本工程的工具链是
 *   riscv64-unknown-elf-gcc 的**裸机**配置：没有 sysroot、没有 newlib、
 *   没有 libm，`#include <math.h>` 会直接 fatal error（已实测）。
 *
 * 为什么可以这样绕：
 *   cvt.c 用到的数学函数只有 modf 一个。移植层用 -I 把本目录加到
 *   搜索路径最前面，于是 <> 形式也能找到这份"最小声明"，
 *   实现放在 core_portme.c 里（纯位操作，不依赖任何库）。
 *   这样 ee_printf.c / cvt.c 可以和上游保持逐字一致，
 *   官方输出的可信度不受影响。
 *
 * 注意：本文件只对本移植的 CoreMark 构建生效（-I sw/coremark/rv32i），
 * 不会影响工程里其它程序。
 * ============================================================ */
#ifndef RV32I_COREMARK_MATH_H
#define RV32I_COREMARK_MATH_H

/* 取 x 的整数部分写入 *iptr，返回小数部分（与 C 标准语义一致，含 ±0） */
double modf(double x, double *iptr);

#endif /* RV32I_COREMARK_MATH_H */
