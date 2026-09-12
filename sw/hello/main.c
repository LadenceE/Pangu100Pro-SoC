/* ============================================================
 * 阶段 0 冒烟程序
 *
 * 目的不是测功能，而是验证软件工具链是通的：
 *   交叉编译 -> 链接脚本 -> ELF -> bin/hex -> 存储模型装载
 *
 * 它只使用 RV32I 基础整数指令，不依赖任何库函数。
 * ============================================================ */

extern volatile unsigned int tohost;

/* 软件结果区：testbench 可用它校验链路是否端到端一致 */
volatile unsigned int smoke_result;
volatile unsigned int smoke_checksum;

static unsigned int fib(unsigned int n)
{
    unsigned int a = 0, b = 1;
    for (unsigned int i = 0; i < n; i++) {
        unsigned int t = a + b;
        a = b;
        b = t;
    }
    return a;
}

int main(void)
{
    unsigned int sum = 0;

    /* fib(0..9) = 0,1,1,2,3,5,8,13,21,34 -> 和 = 88 */
    for (unsigned int i = 0; i < 10; i++) {
        sum += fib(i);
    }

    smoke_result   = sum;            /* 期望 88 */
    smoke_checksum = sum ^ 0xA5A5A5A5u;

    /* 写 tohost = 1 表示 PASS（与 riscv-tests 约定一致） */
    tohost = 1;

    return 0;
}
