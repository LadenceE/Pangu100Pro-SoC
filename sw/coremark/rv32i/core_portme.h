/* ============================================================
 * CoreMark 移植层配置 —— Pangu100Pro-SoC（RV32I 裸机 / 无 OS / 无 libc）
 *
 * 本文件参考上游 sw/coremark/barebones/core_portme.h 改写。
 * 上游文件带有 "barebones" 的含义：它只是一份"填空模板"，
 * 里面 HAS_TIME_H / USE_CLOCK 都默认 1，直接编译会去找 newlib 的
 * time.h / clock()。本平台没有 newlib（-nostdlib -ffreestanding），
 * 所以全部改成"自己实现"，只保留 CoreMark 需要的宏与类型。
 * ============================================================ */
/* 上游版权声明（Apache-2.0）：
Copyright 2018 Embedded Microprocessor Benchmark Consortium (EEMBC)

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

Original Author: Shay Gal-on
*/
#ifndef CORE_PORTME_H
#define CORE_PORTME_H

/************************/
/* Data types and settings */
/************************/

/* Configuration : HAS_FLOAT
 * RV32I 基础指令集没有 F/D 扩展，浮点由 libgcc 的软件浮点例程实现
 * （__adddf3 / __divdf3 / __floatundidf ...）。
 *   置 1：secs_ret = double，core_main.c 走 "%f" 分支，秒数不会被整数除法抹成 0；
 *         代价是必须链接 -lgcc，且代码体积与周期数都上升（对 CoreMark 成绩不利）。
 *   置 0：secs_ret = ee_u32，走整数分支，体积更小，但 <1s 的运行会被截断为 0。
 * 已实测本工具链 rv32i/ilp32 的 libgcc 提供上述符号，故此处取 1。
 */
#ifndef HAS_FLOAT
#define HAS_FLOAT 1
#endif

/* Configuration : HAS_TIME_H
 * 没有 time.h（工具链不带 newlib，sysroot 里没有 include/），
 * 时间由移植层的 mcycle 读取 + 换算得到。
 */
#ifndef HAS_TIME_H
#define HAS_TIME_H 0
#endif

/* Configuration : USE_CLOCK
 * 没有 clock()，start_time/stop_time/get_time 全部由本移植层实现。
 */
#ifndef USE_CLOCK
#define USE_CLOCK 0
#endif

/* Configuration : HAS_STDIO
 * 没有 stdio.h；coremark.h 因此不会去 include <stdio.h>。
 */
#ifndef HAS_STDIO
#define HAS_STDIO 0
#endif

/* Configuration : HAS_PRINTF
 * 置 1 表示"本平台自己提供 printf"。coremark.h 会把所有 ee_printf(...)
 * 宏重定向成 printf(...)，实现由移植层的 ee_printf.c 提供（同一份代码，
 * 只是函数名被宏替换）。这样 CoreMark 的输出格式与官方完全一致。
 */
#ifndef HAS_PRINTF
#define HAS_PRINTF 1
#endif

/* Definitions : COMPILER_VERSION, COMPILER_FLAGS, MEM_LOCATION
 * 这三行会原样打印在 CoreMark 报告里，是官方计分规则要求记录的信息。
 */
#ifndef COMPILER_VERSION
#ifdef __GNUC__
#define COMPILER_VERSION "GCC" __VERSION__
#else
#define COMPILER_VERSION "Please put compiler version here (e.g. gcc 4.1)"
#endif
#endif
#ifndef COMPILER_FLAGS
/* FLAGS_STR 由 Makefile 用 -DFLAGS_STR="..." 传入，保证报告里写的
   优化选项与真实编译选项一致（手写字符串迟早会和 Makefile 脱节）。 */
#define COMPILER_FLAGS FLAGS_STR
#endif
#ifndef MEM_LOCATION
/* 与 core_portme.h 里的 MEM_METHOD=MEM_STATIC 对应，报告里的
   "Memory location" 行会打印这个字符串。 */
#define MEM_LOCATION "STATIC"
#endif

/* Data Types :
 * 直接写死宽度，不依赖 <stdint.h>/newlib；ILP32 下 int/long/指针都是 32 位。
 * ee_ptr_int 必须能装下指针，否则列表算法会错（CoreMark 官方明确警告过）。
 */
typedef unsigned char      ee_u8;
typedef signed char        ee_s8;
typedef unsigned short     ee_u16;
typedef signed short       ee_s16;
typedef unsigned int       ee_u32;
typedef signed int         ee_s32;
typedef unsigned long long ee_u64;
typedef signed long long   ee_s64;
typedef ee_u32             ee_ptr_int; /* RV32 / ILP32：指针 32 位 */
typedef ee_u32             ee_size_t;  /* 不用 size_t，避免依赖 stddef.h */
typedef double             ee_f32;     /* MATDAT_INT=1 时并不真正使用 */

#ifndef NULL
#define NULL ((void *)0)
#endif

/* align_mem :
 * 把偏移向上对齐到 4 字节边界；矩阵算法用它切分内存块。
 */
#define align_mem(x) (void *)(4 + (((ee_ptr_int)(x)-1) & ~3))

/* Configuration : CORE_TICKS / CORETIMETYPE
 * 用 64 位周期计数（mcycle:mcycleh）。
 * 为什么必须 64 位：50MHz 下 32 位周期计数 85.9 秒就回绕，
 * 而 CoreMark 官方要求 ≥10 秒、通常跑几十秒，32 位会直接出错。
 * 注意：上游 core_main.c 打印 "Total ticks" 时把它强转成
 * (long unsigned)（ILP32 = 32 位），那一行会被截断；但成绩计算走的是
 * time_in_secs(total_time)，全程 64 位，不受影响（详见 README.md）。
 */
#define CORETIMETYPE ee_u64
typedef ee_u64 CORE_TICKS;

/* Configuration : SEED_METHOD
 * SEED_VOLATILE：种子来自 core_portme.c 里的 volatile 变量，
 * 编译器无法在编译期把它们常量折叠掉 —— 官方 Performance Run 的固定姿势。
 */
#ifndef SEED_METHOD
#define SEED_METHOD SEED_VOLATILE
#endif

/* Configuration : MEM_METHOD
 * MEM_STATIC：数据块用 core_main.c 里的静态数组 static_memblk[TOTAL_DATA_SIZE]。
 * 为什么不用上游 barebones 默认的 MEM_STACK：64KB RAM 里栈只有 4KB
 * （link.ld 的 _stack_top/_stack_bottom），2000 字节的 memblock 放栈上会
 * 和 ee_printf 的 1KB 局部缓冲叠加，且 CoreMark 规定 performance run
 * 用静态内存更能反映"可重复"的成绩。
 */
#ifndef MEM_METHOD
#define MEM_METHOD MEM_STATIC
#endif

/* Configuration : MULTITHREAD
 * 单核，1 个 context。多线程需要额外的并行启动代码，本平台没有。
 */
#ifndef MULTITHREAD
#define MULTITHREAD 1
#endif

/* Configuration : MAIN_HAS_NOARGC
 * crt0（sw/common/start.S）只做 `call main`，不传 argc/argv，
 * 所以 main 必须是无参版本：core_main.c 里走 `int main(void)` 分支。
 */
#ifndef MAIN_HAS_NOARGC
#define MAIN_HAS_NOARGC 1
#endif

/* Configuration : MAIN_HAS_NORETURN
 * main 是正常 return 的：返回后 start.S 会写 tohost=1（PASS）并自旋。
 */
#ifndef MAIN_HAS_NORETURN
#define MAIN_HAS_NORETURN 0
#endif

/* Configuration : CPU_HZ / CLOCKS_PER_SEC
 * CoreMark 用 CLOCKS_PER_SEC 把 get_time() 的周期数换算成秒。
 *
 *   *** 这个值必须等于 PDS 时序约束里给 CPU 的实际主频 ***
 *   （constr/ 下的 .sdc / PDS 工程里的 create_clock）。
 *   填错会让 "Total time (secs)" 与 CoreMark/MHz 按同一比例一起错，
 *   而且错得很隐蔽 —— 分数看起来很漂亮/很难看，但没人会发现是宏写错了。
 *
 * 默认 50MHz 只是占位值（CPU RTL 还没有，约束也还没落地）；
 * 命令行覆盖： make coremark CPU_HZ=100000000
 */
#ifndef CPU_HZ
#define CPU_HZ 50000000
#endif
#define CLOCKS_PER_SEC CPU_HZ

/* Configuration : 控制台输出通道
 * UART 外设 RTL（rtl/periph/uart.sv）尚未实现，所以这里只定义"约定"：
 *
 *   *** UART_TX_ADDR 及其寄存器偏移必须与将来 rtl/periph/uart.sv 的
 *       寄存器映射完全一致，并且要在总线地址译码里把这一段区间
 *       划给 UART（不能落进 RAM 的 0x8000_0000 区间）。***
 *
 * 寄存器映射（暂定，UART RTL 写完后以 RTL 为准并回来同步这里）：
 *   +0x00  TXDATA  只写：发送字节（低 8 位有效）
 *   +0x04  STATUS  只读：bit0 = 1 表示 TX 可以接收下一个字节
 *
 * CORE_PORTME_UART=1（默认）：轮询 MMIO。
 * CORE_PORTME_UART=0        ：写进内存缓冲 core_portme_uart_buf，
 *                             供 CPU 尚未接 UART 时的仿真/testbench 取用。
 */
#ifndef CORE_PORTME_UART
#define CORE_PORTME_UART 1
#endif
#ifndef UART_TX_ADDR
#define UART_TX_ADDR 0x10000000u /* 常见 UART MMIO 基址，占位约定 */
#endif
#ifndef UART_REG_TXD
#define UART_REG_TXD 0x00u /* 写：发送数据 */
#endif
#ifndef UART_REG_STATUS
#define UART_REG_STATUS 0x04u /* 读：状态 */
#endif
#ifndef UART_STATUS_TX_READY
#define UART_STATUS_TX_READY 0x01u /* STATUS.bit0：TX 就绪 */
#endif
/* 忙等上限：UART 还没实现/未复位时不能让 poll 死循环把整个程序卡死，
 * 超时后丢弃该字符并计数（见 core_portme_uart_dropped）。 */
#ifndef UART_POLL_LIMIT
#define UART_POLL_LIMIT 1000000u
#endif
/* 内存缓冲模式的大小：CoreMark 完整报告约 1KB 以内，留一倍余量 */
#ifndef CORE_PORTME_UART_BUF_SIZE
#define CORE_PORTME_UART_BUF_SIZE 4096u
#endif

/* Variable : default_num_contexts
 * 单核移植，固定为 1（core_main.c 会引用它）。
 */
extern ee_u32 default_num_contexts;

typedef struct CORE_PORTABLE_S
{
    ee_u8 portable_id;
} core_portable;

/* target specific init/fini */
void portable_init(core_portable *p, int *argc, char *argv[]);
void portable_fini(core_portable *p);

/* 输出通道：ee_printf.c 里的 ee_printf 在 HAS_PRINTF=1 时会被
 * coremark.h 宏替换成 printf，实现就来自移植层的 ee_printf.c。
 * uart_send_char 由 core_portme.c 实现（上游 barebones 的 ee_printf.c
 * 里那个带 #error 的桩函数已在本移植的副本中删除）。 */
int  printf(const char *fmt, ...);
void uart_send_char(char c);

#if !CORE_PORTME_UART
/* 内存缓冲模式：让仿真 testbench 能通过符号名找到输出内容 */
extern char          core_portme_uart_buf[CORE_PORTME_UART_BUF_SIZE];
extern volatile ee_u32 core_portme_uart_len;
#endif

/* 因 UART 不就绪而丢弃的字节数：>0 说明输出不完整（将来上板调试用） */
extern volatile ee_u32 core_portme_uart_dropped;

#if !defined(PROFILE_RUN) && !defined(PERFORMANCE_RUN) \
    && !defined(VALIDATION_RUN)
#if (TOTAL_DATA_SIZE == 1200)
#define PROFILE_RUN 1
#elif (TOTAL_DATA_SIZE == 2000)
#define PERFORMANCE_RUN 1
#else
#define VALIDATION_RUN 1
#endif
#endif

#endif /* CORE_PORTME_H */
