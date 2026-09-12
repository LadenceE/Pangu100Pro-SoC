# CoreMark → Pangu100Pro-SoC（RV32I 裸机）移植层

`sw/coremark/` 是 EEMBC 官方 CoreMark v1.01 源码（未改动），本目录 `rv32i/`
是给 Pangu100Pro-SoC 写的移植层（port）。CPU RTL 还没写，所以现在只能做到
**编译/链接通过并产出镜像**，跑分要等 CPU + UART 落地。

## 文件清单

| 文件 | 来源 | 说明 |
|------|------|------|
| `core_portme.h` | 改写自 `barebones/core_portme.h` | 编译期配置：类型宽度、HAS_FLOAT、CPU_HZ、UART 约定 |
| `core_portme.c` | 改写自 `barebones/core_portme.c` | 时间基准（mcycle）、UART 输出、portable_init/fini、modf |
| `ee_printf.c` | 复制自 `barebones/` | 只删掉了上游那个带 `#error` 的 `uart_send_char` 桩函数，其余逐字一致 |
| `cvt.c` | 复制自 `barebones/` | 逐字一致（md5 与上游相同），浮点转字符串 |
| `math.h` | 本移植新增 | 最小 `modf` 声明，替代裸机工具链缺失的 `<math.h>` |

## 怎么编译

```bash
source scripts/env.sh
make coremark                          # 默认 ITERATIONS=2000 / CPU_HZ=50000000
make coremark ITERATIONS=5000 CPU_HZ=100000000
make coremark CM_XCFLAGS=-DCORE_PORTME_UART=0   # 输出写内存缓冲（还没有 UART 时用）
```

产物：`build/sw/coremark.elf` / `.bin` / `.hex`（+ `.dump`、`.hex.base`）。
`make coremark` 结束时会打印 `riscv64-unknown-elf-size` 的段大小。

改了 `ITERATIONS` / `CPU_HZ` / `CM_XCFLAGS` 会被自动检测到并重新编译
（Makefile 里用 `build/sw/coremark/.flags` 记录完整选项串），不需要手工 `clean`。

`make clean` 删掉整个 `build/`。

## 时间基准

`barebones_clock()` 读 `mcycle`/`mcycleh` 拼成 64 位周期数，读法是
`hi → lo → hi2`，`hi == hi2` 才认，否则重读 —— 处理 32 位计数器进位时的
"高低位撕裂"。`CLOCKS_PER_SEC = CPU_HZ`，`get_time()` 直接返回周期数。

**`CPU_HZ` 必须等于 PDS 时序约束里 CPU 的实际主频**（`constr/` 下的
`.sdc` / PDS 工程里的 `create_clock`）。这个值只参与"周期数 → 秒"的换算：
填错不会报任何错，只会让 `Total time (secs)` 和 CoreMark/MHz 一起按比例偏掉。

默认 `50000000`（50MHz）**只是占位值**，约束落地后必须回来核对。

另外：如果将来 CPU 实现了 `mcountinhibit` CSR，要保证 `CY` 位是 0，
否则 `mcycle` 不计数（本移植只读 CSR，不写任何可选 CSR，避免在没实现的
CPU 上触发非法指令异常）。

## 输出通道

UART RTL（`rtl/periph/uart.sv`）还不存在，移植层按下面的**约定**先写好轮询输出：

```
UART_TX_ADDR + 0x00   TXDATA  只写：发送字节（低 8 位）
UART_TX_ADDR + 0x04   STATUS  只读：bit0 = 1 表示 TX 可以收下一个字节
UART_TX_ADDR 默认 0x10000000
```

> **这个地址和寄存器偏移必须与将来 `rtl/periph/uart.sv` 的寄存器映射完全一致**，
> 并且要在总线地址译码里把这一段划给 UART（不能落进 RAM 的 `0x8000_0000` 区间）。
> RTL 写完如果改了映射，请回来同步 `core_portme.h` 里的宏。

忙等有上限（`UART_POLL_LIMIT`），超时丢弃字符并累计到
`core_portme_uart_dropped`，不会把程序卡死在 `while(状态)` 里。

CPU 还没接 UART 时用 `CM_XCFLAGS=-DCORE_PORTME_UART=0`：输出写进
`core_portme_uart_buf`（4096 字节），`core_portme_uart_len` 记长度，
testbench 可以按符号名直接读，用来验收 "CoreMark 报告文本是否完整"。

## 怎么运行（将来）

1. `make coremark` 得到 `build/sw/coremark.hex`；
2. 用 `sim/` 的存储模型 / `$readmemh` 装载，或综合进码流烧到 PG2L100H；
3. 串口接 UART（默认 0x10000000，波特率由 UART RTL 决定），115200-8N1 是常见配置；
4. 期望在串口看到 `2K performance run parameters for coremark.` 开头、
   `Correct operation validated.` 结尾的官方报告；
5. 想看分数，必须满足官方运行规则：**单次运行 ≥ 10 秒**
   （`ITERATIONS=2000` 在 50MHz / ~1 CoreMark/MHz 下大约 40 秒，够用）。

## v1.0 与 v1.01 的差异提示

- 本工程带的是 **v1.01** 源码（`sw/coremark/`），它比 v1.0 多了 `cvt.c`
  和 `ee_printf` 的浮点支持，报告里的时间是 `%f` 而不是 `%d`；
  上游 `docs/` 目录里放的仍是 **v1.0 的原始文档**，两边对不上是正常的。
- 所以：**`HAS_FLOAT=1` 时才需要 `cvt.c` + `modf`**。本移植用 `HAS_FLOAT=1`
  （见下），因此 `cvt.c` 是必需文件，不是可选项。
- 成绩口径以 v1.01 为准（`CoreMark 1.0 : <score> / <编译器> <选项> / STATIC`），
  这条只在 2K performance run 且 CRC 全部正确时才打印。

## 已知限制

1. **没有 UART / 没有 CPU，跑不出真实分数。** 现在的验证只到"编译链接通过、
   镜像合法"，`CPU_HZ` 也还是占位值。
2. `HAS_FLOAT=1` 依赖 libgcc 的软件浮点（`__divdf3`/`__floatundidf` 等），
   链接时必须带 `-lgcc`（Makefile 里已加）。工具链是无 newlib 的裸机配置，
   没有 libm，所以 `modf` 由移植层自己实现（`core_portme.c` 末尾）。
3. 上游 `core_main.c` 打印 `Total ticks` 时把它强转成 `(long unsigned)`，
   在 ILP32 下是 32 位 → 该行会被截断（50MHz 下 85.9 秒以上的运行才会发生）。
   成绩计算走 `time_in_secs(total_time)`，全程 64 位，**不受影响**；
   这里不改上游源码，以免污染官方代码。
4. `-Wall -Wextra` 下上游 `ee_printf.c` 有 4 条告警（2 条
   `-Wunused-parameter` + 2 条 `-Wimplicit-fallthrough`），本移植层自己
   零告警。为保持与上游逐字一致，没有去改它。
5. 编译产物里有 2 条 `ebreak`（`core_list_join.c:181` / `:583` 附近的
   编译器不可达路径，前面各带一条访问地址 0 的访存）。正常运行的 CoreMark
   不会走到那里，但**将来 CPU 的 `ebreak` 语义要定义清楚**
   （trap 到 mtvec 或停机），不要在 RTL 里当成未定义指令乱跳。
6. `sw/coremark/coremark.md5` 里 `coremark.h` 的哈希与文件对不上
   （其余 5 个 `.c` 全部逐字一致）。这是仓库导入时就有的状态，
   关键参数已人工核对：`TOTAL_DATA_SIZE = 2 * 1000`（官方 performance run 值）。
