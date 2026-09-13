# Pangu100Pro-SoC

基于自研 RISC-V 的边缘 AI 加速 SoC，目标板卡 **盘古100Pro+**。

| 项目 | 内容 |
|---|---|
| 架构选型 | RV32I（+ Zicsr/Zifencei），5 级流水线 IF/ID/EX/MEM/WB，单发射，顺序执行 |
| 目标板卡 | 盘古100Pro+（MES2L676-100HP） |
| FPGA 器件 | **紫光同创 Logos-2 `PG2L100H-6IFBG676`**（28nm，99900 LUT4 / 66600 LUT6） |
| 工具链 | PDS 2022.2-SP6.7.1（紫光同创）+ riscv64-unknown-elf-gcc 14.2.0 |
| 比赛 | 2026 全国大学生嵌入式芯片与系统设计竞赛 · FPGA 创新设计赛道 · 紫光同创杯 · 选题一 |

## 提分点

1. 支持 2 路组相联的指令与数据 Cache
2. 动态分支预测器 BTB
3. 完整的 RISC-V 异常/中断处理机制

## 快速开始

```bash
source scripts/env.sh     # 载入工程内工具链（无需 sudo）
make toolcheck            # 工具链自检
make sw                   # 编译 sw/ 下的程序
make sim                  # 跑仿真
make riscv-tests          # 编译官方 riscv-tests（58 个镜像）
make coremark             # 编译 CoreMark
make help                 # 全部可用目标
```

## 目录结构

```text
Pangu100Pro-SoC/
├── Makefile             顶层构建（toolcheck/sw/sim/lint/riscv-tests/synth/...）
├── constr/              紫光同创 PDS 工程与约束
│   ├── top.fdc          引脚 + 时序约束（PAP_* 语法，引脚待填）
│   └── design.pds       由 scripts/gen_pds_project.py 生成，勿手改
├── docs/
│   ├── PLAN.md                    分阶段实施计划与验收标准
│   ├── TOOLCHAIN.md               ★ 环境与工具链选型（含关键踩坑）
│   ├── RESEARCH_PDS_TOOLCHAIN.md  PDS 工具链调研（一手取证）
│   ├── RESEARCH_BOARD_DOWNLOADER.md  下载器 / J12 引脚 / 码流格式
│   ├── RESEARCH_OPENSOURCE_PANGO_RISCV.md  开源工程对照与许可证
│   └── RESEARCH_PANGU100PRO_CONSOLIDATED.md 汇总
├── rtl/                 RTL 设计
│   ├── core/            RV32I 五级流水线核        ← 下一步（阶段 1）
│   ├── cache/           2 路组相联 I/D Cache
│   ├── bus/             总线与突发传输（Burst）
│   ├── periph/          基础外设（UART、GPIO 等）
│   └── ai/              边缘 AI 加速单元
├── scripts/
│   ├── env.sh                    统一 PATH 与 ISA/器件变量
│   ├── elf2hex.py                ELF → $readmemh hex
│   ├── build_riscv_tests.sh      编译官方测试套件
│   ├── gen_pds_project.py        生成 PDS 工程文件
│   └── pds_build.sh              PDS 批处理封装（综合/PnR/时序/码流）
├── sim/
│   ├── model/mem_model.sv        Harvard 双端口存储模型
│   └── tb/tb_flow_smoke.sv       仿真流程冒烟测试
├── sw/
│   ├── common/          crt0 与链接脚本（.tohost 对齐 riscv-tests 约定）
│   ├── hello/           冒烟程序
│   ├── coremark/        CoreMark v1.01 + rv32i 移植层
│   └── ai-app/          AI 应用场景
└── test/                测试用例与波形归档
```

工具链全部解包在 `.tools/`（gitignored，约 6 GB），不入库。

## 当前进度

`docs/PLAN.md` **阶段 0（环境与骨架）** 与 **阶段 1（单周期 RV32I）** 均已验收：

| 目标 | 结果 |
|---|---|
| `make toolcheck` | 9 项全绿 |
| `make sw` / `make coremark` | 交叉编译通过 |
| `make sim` | 全部 testbench PASS |
| `make lint` / `make fmt-check` | PASS |
| **`make riscv-test`** | **官方 riscv-tests `rv32ui-p-*` 流水线与单周期各 42 PASS / 0 FAIL** |

RTL 交付在 `rtl/core/`（约 1600 行可综合 SystemVerilog）：**五级流水线**
（IF/ID/EX/MEM/WB）+ 完整冒险处理（数据前递 / load-use 停顿 / 分支冲刷）、
全 RV32I 指令、Zicsr/Zifencei、M-mode CSR、异常处理、非对齐访存。

`rv32i_single.sv` 是阶段 1 的单周期版本，**刻意保留**作黄金参考 ——
两个实现共用同一个 testbench 与同一套测试，靠 `-P...IMPL=0/1` 切换编译，
流水线出问题时可用它快速判断是设计问题还是新引入的回归。

```bash
make riscv-test-pipe     # 只跑五级流水线
make riscv-test-single   # 只跑单周期基线
make riscv-test          # 两个都跑
```

**下一步是阶段 4**：M-mode 异常/中断精确提交（软件/定时器/外部中断、
`mret` 恢复），验收判据是 `rv32mi-p-*` PASS。

## 硬前提状态

| # | 事项 | 状态 |
|---|---|---|
| 1 | **PDS License** | 🔄 已提交申请，等 3 个工作日。PDS 已在 WSL 内跑通，但综合被 license 拦下（`E: Flow-0183`）。Lite 版**不支持** PG2L100H，必须申请。限期授权，注意别过期。见 `docs/TOOLCHAIN.md` §3.3 |
| 2 | ~~真实引脚约束~~ | ✅ **已解决**。从官方配套资料包的 demo 里取到，已填入 `constr/top.fdc` 并逐项与官方交叉核对。**板子时钟 27 MHz**、`clk`=D18、`rst_n`=C22、`uart_tx`=C24、`uart_rx`=B24。见 `docs/TOOLCHAIN.md` §9 |
| 3 | **JTAG 下载器** | ⬜ 走**远程实验平台则不需要**（板子在企业侧）；只在自购实体板时才要。板卡本身无板载下载器，需 FTDI 方案插 J12 |

详细的环境说明、踩坑记录与资源入口见 **`docs/TOOLCHAIN.md`**。

> 🔄 **接手开发？先读 [`docs/HANDOFF.md`](docs/HANDOFF.md)** —— 一页纸讲清环境、
> 现状、关键设计决策、踩过的 13 个坑、下一步怎么做。
