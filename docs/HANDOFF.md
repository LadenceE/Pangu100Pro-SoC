# 交接文档（给下一个对话/下一位 agent）

> 目的：让接手者**不用重新摸索环境**就能继续推进。
> 最后更新：阶段 4 完成时，HEAD = `20a4fd4`。

---

## 0. 一句话现状

**阶段 0–4 全部完成**：工具链、仿真骨架、单周期 RV32I、五级流水线 + 冒险处理、
M-mode 异常/中断。验收判据全绿：两个实现各 **rv32ui 42/42 + rv32mi 16/16**，
外加自研中断测试 PASS。**下一步是阶段 5：2 路组相联 I/D Cache**（赛题提分点）。

---

## 1. 环境（已验证，别再重新调研）

| 项 | 值 |
|---|---|
| 工作目录 | `/home/ladence/projects/Pangu100Pro-SoC` |
| 操作系统 | WSL2 Ubuntu 26.04（glibc 2.43），**无 sudo**（`no_new_privileges`） |
| 工具链位置 | 全部在工程内 `.tools/`（gitignored），用 `source scripts/env.sh` 载入 |
| RISC-V GCC | `riscv64-unknown-elf-gcc` 14.2.0，`-march=rv32i_zicsr_zifencei -mabi=ilp32` |
| 仿真 | Icarus Verilog 12.0 + Verilator 5.032 |
| Lint/格式化 | Verible（`make lint` / `make fmt` / `make fmt-check`） |
| PDS | `.tools/pds/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/`，**CLI 在 WSL 里可直接跑**，但需要 License |
| 远程 | `origin` = `git@github.com:LadenceE/Pangu100Pro-SoC.git`（私有） |

### ⚠️ 环境坑（踩过，别再踩）

1. **`/tmp` 在不同 bash 调用间不持久**，所有产物必须落在工程目录内。
2. **SSH 被系统配置阻塞**：`/etc/ssh/ssh_config.d/` 属主是 `nobody:nogroup`，
   ssh 报 `Bad owner or permissions` 而失败。已给本仓库设了
   `git config --local core.sshCommand "ssh -F $HOME/.ssh/config"`。
   **新克隆的仓库需要重设**，或全局设 `git config --global core.sshCommand ...`。
3. **Windows 侧 7-Zip 可用作解压工具**（WSL 里没有 unrar/7z）：
   `/mnt/d/7-Zip/7z.exe x -y -o"$(wslpath -w /目标)" "$(wslpath -w /源.rar)"`
   —— **必须传 Windows 路径**，WSL 路径会报"拒绝访问"。
4. **提交消息不要用反引号**：在 bash 里会被当命令替换。用 `git commit -F <文件>`。

---

## 2. 仓库结构与规模

```
Pangu100Pro-SoC/
├── Makefile              ~28 个目标，全部走工程内工具链
├── rtl/core/             RTL（约 1990 行可综合 SV）
│   ├── rv32i_defs.svh      公共定义（localparam，非 package/enum —— 见 §5）
│   ├── rv32i_pipeline.sv   五级流水线【主实现】
│   ├── rv32i_single.sv     单周期【黄金参考，保留作 A/B】
│   ├── rv32i_core.sv       顶层包装，PIPELINED 参数选实现
│   ├── decoder.sv / alu.sv / imm_gen.sv / regfile.sv / csr_file.sv
├── sim/
│   ├── model/mem_async.sv    单周期/流水线共用的参考存储器（组合读、非对齐）
│   ├── model/mem_model.sv    同步读版本（阶段 5 挂 Cache 时改用）
│   └── tb/tb_rv32i_core.sv   共用 TB（IMPL 参数选实现）
│   └── tb/tb_flow_smoke.sv   仿真流程冒烟
├── sw/
│   ├── common/           crt0 + 链接脚本（.tohost 对齐 riscv-tests 约定）
│   ├── hello/ coremark/ irq/（中断测试，纯汇编）
├── scripts/              env.sh / elf2hex.py / run_riscv_tests.sh /
│                         build_riscv_tests.sh / gen_pds_project.py /
│                         pds_build.sh / pds_license_info.sh / pdftext.py
├── constr/top.fdc        真实引脚约束（已填官方 demo 的值）
├── docs/                 PLAN.md（阶段计划+踩坑）、TOOLCHAIN.md（环境）、
│                         RESEARCH_*.md（5 份调研报告）
└── test/                 stage1/2-3/4-acceptance.txt（验收证据）
```

---

## 3. 怎么干活（常用命令）

```bash
source scripts/env.sh          # 载入工具链

make check                     # 快速门禁：toolcheck + lint + fmt + sim（~10 秒）
make check-full                # 全量：再加 irq-test + riscv-test（~4 分钟）

make riscv-test                # 两个实现各跑 rv32ui 42 个
make riscv-test-pipe           # 只跑流水线
make riscv-test-single         # 只跑单周期基线
make riscv-test-mi             # rv32mi 16 个（阶段 4 判据）
make irq-test                  # 自研中断测试

make pds-env                   # 检查 PDS 与 License 是否就绪
make pds-license               # 打印 License 申请要填的 MAC/hostname
make synth / pnr / timing / bit  # PDS 后端（需 License）
```

### 调试手段（很有用）

```bash
th=$(printf "%d" 0x$(nm build/riscv-tests/rv32ui-p-add.elf | awk '$3=="tohost"{print $1}'))
vvp build/sim/tb_rv32i_core.vvp +HEX=<hex> +TOHOST=$th \
    +METRICS=1     # 冒验事件计数：load-use 停顿 / 冲刷 / 重定向 / retire
    +IRQ_DBG=1     # 每次中断 take 的 epc / cause / 目标
    +CYC_WIN=100 +CYC_N=30   # 按周期窗口的全量 trace（环缓冲只有 256 条）
    +TRACE_STORE=1 # 存储日志
```
失败时 TB 会自动打印**环形 trace（256 条）+ 寄存器堆快照**。

---

## 4. 当前测试状态（HEAD = 20a4fd4）

| 套件 | 五级流水线 | 单周期基线 |
|---|---|---|
| `rv32ui-p-*` | **42/42** | **42/42** |
| `rv32mi-p-*` | **16/16** | **16/16** |
| `sw/irq`（自研） | **PASS** | 未做（基线中断接地） |

自研中断测试覆盖：直接模式（跳 BASE）、向量模式（跳 BASE+4×cause）、
`mcause`/`mstatus.MIE+MPIE`/`mepc`/`mtval` 逐项校验、`mret` 返回。
**反面验证**：不给中断源时正确失败 —— 证明测试不是假通过。

---

## 5. 关键设计决策（别推翻，除非有充分理由）

1. **RTL 是 SystemVerilog，但刻意只用极小子集**：`logic` / `always_comb` /
   `always_ff` / `for (int …)`。**避开** `package`、`typedef enum/struct`、
   `interface`、断言 —— 因为 **PDS ADS 综合器的 SV 支持程度无法在本机验证**
   （没 License）。若综合报错，转 Verilog-2001 是机械工作（改 4 类写法）。
2. **CSR 的读和写都在 EX 级**。这样相邻 CSR 指令之间天然无 RAW 冒险。
   若把 CSR 写挪到 MEM/WB，`csrw mepc, t0` 隔一两条就 `mret` 的序列会读到旧值。
3. **中断在 MEM 边界提交**，`mepc` 取 EX/ID/IF 中最老的未执行指令，
   并把这三级全冲掉。优先级 `MEM 异常 > 中断 > EX 异常/跳转/mret`。
4. **bubble 用 valid 位表示**，不靠清空控制信号 —— 后者漏一位就是"幽灵写回"。
5. **参考存储器用字数组 + 双字窗口移位**支持非对齐访问。
   ⚠️ 千万别改成字节数组：iverilog 会展开成 8×65536 的 mux，**编译直接卡死**（实测 >60s）。
6. **单周期核保留不删** —— 它是阶段 1 已验收的黄金参考。流水线出问题时用同一套测试
   跑两边，能立刻分清是设计缺陷还是新引入的回归。这次就靠它确认过。

---

## 6. ⚠️ 踩过的坑（最省时间的一节）

这些都是**真 bug**，且都有"只在特定条件下才暴露"的隐蔽性。详见 `docs/PLAN.md`。

### iverilog / 仿真相

1. **iverilog 不会因函数内部读过的存储数组被写入而重新触发连续赋值** ——
   读端口会永远停在镜像初值。表现：store 明明落盘了（回读验证过），紧跟的 load
   却读旧值；而且前几个测试因为**期望值恰等于初值**而通过。
   **修法：存储器数组的读取必须直接写在 `always_comb` 里，不能包在 function 内。**
2. **`.tohost` 地址不是固定的 `0x80001000`**。riscv-tests 的 link.ld 是
   `. = ALIGN(0x1000); .tohost : ...`，只要 `.text.init` 超过 0x1000 字节，
   tohost 就会被推到下一个 4KB 边界（`rv32ui-p-ld_st` 就是 0x80002000）。
   **修法：从 ELF 符号表读真实地址再传给 TB（`run_riscv_tests.sh` 已做）。**
3. **iverilog 会把隐式 wire 和后面声明的 logic 当成两个对象** —— 信号必须先声明后使用。
4. **`make fmt` 会重排对齐**，导致按旧文本写的补丁脚本断言失败。
   写批量补丁前**先 grep 实际文本**。

### RTL 设计相

5. **R 型指令漏设 `opb_sel = OPB_RS2`** → `add` 变成 `rs1+0`（默认值是服务 I 型的 `OPB_IMM`）。
6. **LB/LH 没按地址低位选字节通道** → 读 `0x...01` 拿到的还是 `0x...00` 的字节。
7. **前递源必须按 `wb_sel` 选**：`wb_alu_y_q` 只在 `WB_ALU` 时才等于写回值；
   load 时是**地址**、JAL 时是 ALU 结果而非 PC+4、CSR 读时也不对。**用最终的 `wb_wdata`**。
8. **3 条指令距离的 RAW**：生产者已在 WB、消费者还在 ID 同一拍时，前递网络（只管 EX）
   够不着 —— 寄存器堆是组合读 + 时钟写。**修法：ID 读端口加 WB→ID 旁路**。
   刻意放 ID 而不是塞进 `regfile`，否则单周期核会成组合环。
9. **`mem_store_data_q` 只截 32 位** → 非对齐 `SW` 跨字边界时丢高 32 位。
   单周期版是 64 位直连所以毫无征兆。
10. **`mret` 忘了冲刷流水线** → 错误路径指令继续流进 EX 触发伪异常。
    `rv32mi-p-ma_fetch` 故意在 `mret` 后放 `unimp` 来抓这个。**修前 rv32ui 全过纯属侥幸。**
11. **中断 off-by-one**：`mepc = pc_q`（IF）却 `flush_ifid` 清 ID，而流水线年龄是
    `WB > MEM > EX > ID > IF`，`pc_q` **更年轻** → 每次中断静默跳过一条指令。
12. **中断与 EX 重定向同拍时 PC 不跳**：CSR 副作用写下去了但 PC 多路器让
    `ex_do_redirect` 优先。必须让 `int_take` 优先于 EX 级的一切。
13. **计数器混用全宽自增与半宽写入**：写 `minstreth` 时高 32 位被替换、
    低 32 位仍自增，拼出的值错位。**统一成单一 64 位赋值**。

---

## 7. 下一步：阶段 5（2 路组相联 Cache）

### 赛题要求（原文要点）
「设计并实现支持 **2 路组相联** 的指令与数据 Cache，优化总线突发传输效率」

### PLAN.md 阶段 5 的验收标准
- I-Cache：只读，2 路组相联，LRU
- D-Cache：write-back + write-allocate，2 路组相联，LRU
- **验收**：Cache 开启/关闭下 riscv-tests 结果一致；波形确认 miss stall；命中率统计

### 建议的入手点
1. **先想清楚存储接口怎么改**。现在 `sim/model/mem_async.sv` 是**组合读**、
   字数组 + 双字窗口（为了支持非对齐）。挂 Cache 需要改成**同步读**（SRAM 语义），
   `sim/model/mem_model.sv` 就是同步读版本、早就写好了但一直没用上。
   **这会影响非对齐访问**：真实 Block RAM 上非对齐字访问跨两个字，单周期内做不到 ——
   必须二选一：(a) 拆两次访问（停一拍）；(b) 陷入由软件模拟。
   目前非对齐是硬件支持的（`rv32ui-p-ma_data` 依赖它），**改接口时别弄丢**。
2. **Cache 参数先定小**：如 2 路 × 4 组 × 16 字节，跑通再调。赛题评分含
   **CoreMark/LUTs**，面积也算分，不是越大越好。
3. **一定要做「开关」**：Cache 使能位（可放在一个自定义 CSR 或顶层输入），
   才能做「开/关结果一致」的验收，也方便二分定位问题。
4. **命中率统计**：加计数器输出，或直接做成 CSR 只读。
5. 用 `+METRICS` 那套思路加**访存 stall 计数**，别靠肉眼数波形。

### 之后
- 阶段 6：BTB + 2-bit 饱和计数器
- 阶段 7：CoreMark 跑分（需要 UART 外设 —— 官方 `pgr_picorv32` 里有
  `simpleuart.v` 可直接参考，见 `.tools/board/softcore/`）
- 阶段 8：文档与交付（**ILA 波形是赛题要求的交付物**）

---

## 8. 用户侧的待办（不在 agent 能力范围内）

| # | 事项 | 状态 |
|---|---|---|
| 1 | **PDS License** | 🔄 已提交申请，等 3 个工作日。下来后 `export PANGO_LICENSE_FILE=...` → `make synth` 验证 |
| 2 | ~~真实引脚约束~~ | ✅ 已解决（`constr/top.fdc`，来源见 §9） |
| 3 | **JTAG 下载器** | ⬜ **走远程实验平台则不需要**；只在自购实体板时才要 |
| 4 | **远程实验平台** | 用户已确认用这个：`http://www.logicmatrixsemi.com:5174/developer/dashboard?module=training`。**待确认它是否支持 ILA 抓波形**（赛题交付物要求） |
| 5 | **资料包缺 `4_8`** | 官方 `实验指导手册对应demo.txt` 写明教程4 对应 `demo4_1~4_15`，实际只有 14 个。**建议重下一遍确认** |

---

## 9. 硬件与工具链事实（已核实，别重查）

| 项 | 值 | 来源 |
|---|---|---|
| 板卡 | 盘古100Pro+ / MES2L676-100HP | 官方资料包 |
| 器件 | **Logos2 / PG2L100H / -6 / FBG676** | 官方 `.pds` |
| **板载时钟** | **27 MHz** | 三个独立证据吻合（LED demo `CNT_MAX=13_500_000`、UART demo `BPS_NUM=234`、PLL demo `CLKIN_FREQ=27.0`） |
| 引脚 | `clk`=D18, `rst_n`=C22, `uart_tx`=C24, `uart_rx`=B24, `led[0..7]`=A20/C18/C19/E18/A17/A18/C17/B17 | 官方 demo 的 `.fdc`，已逐项交叉核对 |
| 下载器 VID:PID | **`0403:6010`**（FTDI FT2232H 出厂默认） | 官方 `99-zpangodevices-udev.rules` |
| PDS 版本 | 厂商实测用 **2022.2-SP6.4**（资料包里有 win64 安装程序） | 官方 `.pds` 的 `(_flow ... "2022.2-SP6.4")` |

> ⚠️ **官方 demo 全都没写时钟约束** —— PDS 会自动补 1 MHz 并报 `SDC-2025` 警告。
> 冲主频必须自己写 `create_clock`。PLL 输出的约束写法见
> `.tools/board/softcore/pgr_picorv32_v1_0/pnr/source/PICORV32_c.fdc`。

---

## 10. 本地参考资料（`.tools/`，gitignored）

| 路径 | 内容 |
|---|---|
| `.tools/board/*.fdc` | 三个官方 demo 的引脚约束 |
| `.tools/board/uart_demo/` | 官方 UART 例程源码（写 UART 外设时参考） |
| `.tools/board/softcore/pgr_picorv32_v1_0/` | 官方 RISC-V 参考设计：PDS 工程、PLL IP、`simpleuart.v`、`picosoc.v`、官方指南 PDF |
| `.tools/docs/` | 紫光官方手册 PDF（含 PDS 安装指南、硬件手册） |
| `.research/` | 调研子代理 clone 的 VexRiscv / ibex / neorv32 / riscv-isa-manual + 调研笔记 |
| `.tools/pds/` | PDS Linux 版（4.1 GB，CLI 可跑，需 License） |

---

## 11. 工作方式的建议

- **每个阶段收尾时**：跑 `make check-full` → 归档验收证据到 `test/` → 更新
  `docs/PLAN.md`（阶段状态 + 踩坑）→ 按阶段粒度提交并推送。
  提交消息里**写清楚每个 bug 的机理**，将来回溯很值。
- **不要凭记忆写补丁脚本**：`make fmt` 会改格式，先 grep 实际文本再替换。
- **改完 RTL 后强制重建**：我踩过 vvp 陈旧导致误判的坑
  （手工 iverilog 输出到别的文件名会打乱 make 的时间戳依赖）。
- 遇到需要外部知识的问题（比如开源核怎么做的），**派子代理去扒源码**很划算 ——
  它这次独立发现了我漏掉的中断 off-by-one。
