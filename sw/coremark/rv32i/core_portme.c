/* ============================================================
 * CoreMark 移植层实现 —— Pangu100Pro-SoC（RV32I 裸机 / 无 OS / 无 libc）
 *
 * 本文件参考上游 sw/coremark/barebones/core_portme.c 改写。
 * 上游那两份 #error（barebones_clock / portable_init）就是留给移植者
 * 填空的位置，这里给出本平台的真实实现：
 *
 *   1. 时间基准 : mcycle/mcycleh（64 位周期计数，带高位撕裂保护）
 *   2. 输出通道 : 轮询写 UART MMIO，可切到内存缓冲（UART RTL 还没写）
 *   3. init/fini: 只做类型自检 + 置 portable_id
 *   4. libm 缺口: 提供 cvt.c 需要的 modf（裸机没有 math.h / libm）
 *
 * 上游版权声明（Apache-2.0）：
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
#include "coremark.h"
#include "core_portme.h"

#include "math.h" /* 本地最小 math.h（只有 modf 声明），不是 newlib 的 */

/* ------------------------------------------------------------
 * 种子
 *
 * SEED_METHOD=SEED_VOLATILE：用 volatile 变量喂种子。
 * 这样编译器无法在编译期把种子常量折叠进算法里 —— 否则它有可能把
 * 整段 benchmark 都常量传播掉，测出来的就不是真实执行时间了。
 * PERFORMANCE_RUN 的种子 (0,0,0x66) 是 CoreMark 官方规定值。
 * ------------------------------------------------------------ */
#if VALIDATION_RUN
volatile ee_s32 seed1_volatile = 0x3415;
volatile ee_s32 seed2_volatile = 0x3415;
volatile ee_s32 seed3_volatile = 0x66;
#endif
#if PERFORMANCE_RUN
volatile ee_s32 seed1_volatile = 0x0;
volatile ee_s32 seed2_volatile = 0x0;
volatile ee_s32 seed3_volatile = 0x66;
#endif
#if PROFILE_RUN
volatile ee_s32 seed1_volatile = 0x8;
volatile ee_s32 seed2_volatile = 0x8;
volatile ee_s32 seed3_volatile = 0x8;
#endif
volatile ee_s32 seed4_volatile = ITERATIONS; /* 由 Makefile -DITERATIONS= 传入 */
volatile ee_s32 seed5_volatile = 0;

/* ------------------------------------------------------------
 * 控制台输出通道
 *
 * UART 外设 RTL 尚未实现，所以这里实现的是"按约定映射的轮询写"：
 *   - 先读 STATUS 等 TX 就绪，再写 TXDATA
 *   - 寄存器偏移与 UART_TX_ADDR 全部是可覆盖宏，定义在 core_portme.h，
 *     将来 rtl/periph/uart.sv 落地后必须两边对齐（同一份约定）
 *   - 忙等有上限：UART 未实现/未复位时不能把程序卡死在里面，
 *     超时丢字符并计数
 * ------------------------------------------------------------ */
volatile ee_u32 core_portme_uart_dropped = 0;

#if CORE_PORTME_UART

void
uart_send_char(char c)
{
    volatile ee_u32 *txd = (volatile ee_u32 *)(UART_TX_ADDR + UART_REG_TXD);
    volatile ee_u32 *st  = (volatile ee_u32 *)(UART_TX_ADDR + UART_REG_STATUS);
    ee_u32           guard = UART_POLL_LIMIT;

    /* 等 TX 就绪；volatile 保证每次循环都真的去读总线，不会被优化掉 */
    while (((*st & UART_STATUS_TX_READY) == 0u) && (--guard != 0u))
    {
        /* 空转等待 */
    }
    if (guard == 0u)
    {
        /* 超时：UART 不在或没起来。丢弃字符而不是死等，
           否则一个没接 UART 的仿真会永远挂住，看不到任何现象。 */
        core_portme_uart_dropped++;
        return;
    }
    *txd = (ee_u32)(ee_u8)c;
}

#else /* !CORE_PORTME_UART ：内存缓冲模式（CPU 还没接 UART 时仿真用） */

char                   core_portme_uart_buf[CORE_PORTME_UART_BUF_SIZE];
volatile ee_u32        core_portme_uart_len = 0;

void
uart_send_char(char c)
{
    /* 溢出就丢（CoreMark 报告约 1KB，4096 字节足够；这里不做环形覆盖，
       保持"前面的是完整输出"这一语义，便于 testbench 直接当字符串读） */
    if (core_portme_uart_len < CORE_PORTME_UART_BUF_SIZE)
    {
        core_portme_uart_buf[core_portme_uart_len] = c;
        core_portme_uart_len++;
    }
    else
    {
        core_portme_uart_dropped++;
    }
}

#endif /* CORE_PORTME_UART */

/* ------------------------------------------------------------
 * 时间基准：mcycle / mcycleh
 *
 * 为什么这么写：
 *   1. mcycle 是 32 位低半、mcycleh 是高半，两条 CSR 之间计数器还在跑。
 *      如果恰好读到 lo 从 0xFFFFFFFF 翻到 0 的那一拍，拼出来的
 *      (hi, lo) 会差 2^32 个周期 —— 这就是"高低位撕裂"。
 *      标准解法是读 hi -> lo -> hi2，hi == hi2 才认；否则重读。
 *   2. 用 asm 直接写 CSR 名（汇编器会翻成 csrr 指令），不依赖任何
 *      newlib 头文件；mcycle/mcycleh 属于 Zicsr，本工程 -march 已开。
 *   3. 只读不写：不会去写 mcountinhibit 之类可选 CSR，避免在还没实现的
 *      CPU 上触发非法指令异常。
 * ------------------------------------------------------------ */
static inline ee_u32
rd_mcycle_lo(void)
{
    ee_u32 v;
    __asm__ volatile("csrr %0, mcycle" : "=r"(v));
    return v;
}

static inline ee_u32
rd_mcycle_hi(void)
{
    ee_u32 v;
    __asm__ volatile("csrr %0, mcycleh" : "=r"(v));
    return v;
}

CORETIMETYPE
barebones_clock(void)
{
    ee_u32 hi, lo, hi2;

    do
    {
        hi  = rd_mcycle_hi();
        lo  = rd_mcycle_lo();
        hi2 = rd_mcycle_hi();
    } while (hi != hi2); /* 撕裂则重读，直到高半在读取期间没变 */

    return (((ee_u64)hi) << 32) | (ee_u64)lo;
}

/* Define : TIMER_RES_DIVIDER
 * get_time() 直接返回 CPU 周期数，所以分频是 1（分辨率最高）。
 * 因为 CORE_TICKS 是 64 位，50MHz 下要 1.1 万年才回绕，
 * 不存在上游注释里担心的溢出问题，不需要靠分频来续命。
 */
#define GETMYTIME(_t)              (*_t = barebones_clock())
#define MYTIMEDIFF(fin, ini)       ((fin) - (ini))
#define TIMER_RES_DIVIDER          1
#define SAMPLE_TIME_IMPLEMENTATION 1
#define EE_TICKS_PER_SEC           (CLOCKS_PER_SEC / TIMER_RES_DIVIDER)

/** 目标平台的时间变量：start/stop 各存一份 64 位周期数 */
static CORETIMETYPE start_time_val, stop_time_val;

/* Function : start_time
 * 计时区间开始：记下当前周期数。
 */
void
start_time(void)
{
    GETMYTIME(&start_time_val);
}

/* Function : stop_time
 * 计时区间结束：记下当前周期数。
 */
void
stop_time(void)
{
    GETMYTIME(&stop_time_val);
}

/* Function : get_time
 * 返回计时区间内的周期数（64 位，不会像 32 位那样几十秒就回绕）。
 */
CORE_TICKS
get_time(void)
{
    CORE_TICKS elapsed = (CORE_TICKS)(MYTIMEDIFF(stop_time_val, start_time_val));
    return elapsed;
}

/* Function : time_in_secs
 * 周期数 -> 秒。HAS_FLOAT=1 时 secs_ret 是 double，
 * 除法走 libgcc 软件浮点（__floatundidf + __divdf3）。
 * 之所以不用整数除法：<1 秒会被截断成 0，core_main.c 里
 * "if (time_in_secs(...) > 0)" 判断就会走错分支。
 */
secs_ret
time_in_secs(CORE_TICKS ticks)
{
    secs_ret retval = ((secs_ret)ticks) / (secs_ret)EE_TICKS_PER_SEC;
    return retval;
}

ee_u32 default_num_contexts = 1;

/* Function : portable_init
 * 目标相关初始化。
 * 这里只做两件事：类型宽度自检（CoreMark 对 ee_ptr_int/ee_u32 有硬性要求），
 * 以及置 portable_id。
 * 特意不打印任何 banner：CoreMark 的报告格式是官方计分规则的一部分，
 * 多出来的行会干扰成绩比对脚本。主频等信息已经通过 Compiler flags 行
 * （FLAGS_STR 里带 -DCPU_HZ=...）如实记录。
 */
void
portable_init(core_portable *p, int *argc, char *argv[])
{
    (void)argc; /* crt0 不传参数，这里只是为了满足上游接口 */
    (void)argv;

    if (sizeof(ee_ptr_int) != sizeof(ee_u8 *))
    {
        ee_printf("ERROR! Please define ee_ptr_int to a type that holds a "
                  "pointer!\n");
    }
    if (sizeof(ee_u32) != 4)
    {
        ee_printf("ERROR! Please define ee_u32 to a 32b unsigned type!\n");
    }
    if (sizeof(CORE_TICKS) != 8)
    {
        ee_printf("ERROR! CORE_TICKS must be 64b (mcycle:mcycleh)!\n");
    }
    p->portable_id = 1;
}

/* Function : portable_fini
 * 目标相关收尾。这里没有需要关闭的外设，只把 id 清掉，
 * 让"跑完"这件事在调试器/仿真里有个可观察的痕迹。
 */
void
portable_fini(core_portable *p)
{
    p->portable_id = 0;
}

/* ------------------------------------------------------------
 * libm 缺口：modf
 *
 * 为什么需要：上游 barebones/cvt.c（浮点转字符串，被 ee_printf 的 %f 用到）
 * 里 include <math.h> 并调用 modf()。本工具链是无 newlib 的裸机工具链，
 * sysroot 里根本没有 include/ 和 libm（已实测），所以：
 *   - 移植层提供 sw/coremark/rv32i/math.h（只声明 modf）
 *   - 这里给出一个自包含实现，不依赖任何库
 *
 * 实现用位操作而不是 x - (long)x：
 *   1. 直接用 IEEE-754 位域把小数位掩掉得到整数部分（对 |x| 很大时也正确，
 *      而 double->int 强转在超出 int 范围时是未定义行为）
 *   2. 小数部分 = x - 整数部分：两个相近数相减是精确的（IEEE 减法），
 *      结果就是被截掉的那些位，不会引入额外误差
 *   3. cvt.c 只对 |x| < 10 的量调用它，但实现按全范围写，避免留下坑
 * ------------------------------------------------------------ */
double
modf(double x, double *iptr)
{
    union
    {
        double d;
        ee_u64 u;
    } v, sign_only;
    ee_u32 e;
    ee_u64 frac_mask;

    v.d  = x;
    e    = (ee_u32)((v.u >> 52) & 0x7ffu);    /* 指数域（含 +1023 偏移） */
    sign_only.u = v.u & 0x8000000000000000ULL; /* 只为造出 ±0 的小数部分 */

    if (e >= (1023u + 52u))
    { /* |x| >= 2^52、inf 或 NaN：没有小数位可用 */
        *iptr = x;
        return sign_only.d;
    }
    if (e < 1023u)
    { /* |x| < 1（含 0 / 非规格化数）：整数部分就是 ±0 */
        *iptr = sign_only.d;
        return x;
    }

    /* 有效小数位 = 52 - (e - 1023)，范围 1..52，移位量不会越界 */
    frac_mask = (1ULL << (52u - (e - 1023u))) - 1ULL;
    if ((v.u & frac_mask) == 0ULL)
    { /* 本来就是整数 */
        *iptr = x;
        return sign_only.d;
    }

    v.u &= ~frac_mask; /* 低位清零 = 向零截断，符号位保持不动 */
    *iptr = v.d;
    return x - v.d;
}
