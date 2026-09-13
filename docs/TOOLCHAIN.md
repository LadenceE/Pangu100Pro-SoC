# 开发环境与工具链选型（已验证）

> 本文所有结论均来自**实际环境探测**或**官方一手页面**，标注为「查证」的为事实，
> 标注为「待确认」的需你补一次登录/申请动作。

## 1. 目标平台定性

| 项目 | 结论 | 依据 |
|---|---|---|
| 板卡 | 盘古 100Pro+（盘古676系列，型号 MES2L676-100HP） | 小眼睛科技 [产品页](http://www.meyesemi.com/ProDetail.aspx?Proid=70) |
| FPGA 器件 | **紫光同创 Logos-2 `PG2L100H-6IFBG676`**（28nm） | 大赛选题指南 PDF 第 6 页原文 |
| 厂商 | 紫光同创 Pango Micro（**非 Xilinx**） | 同上 |
| 官方社区 | [逻辑矩阵技术社区](https://szlogicmatrix.com/) | 选题指南第 15 页 |

**这条决定一切**：工具链是 **PDS（Pango Design Suite）**，不是 Vivado/Quartus。
任何基于 Xilinx 的教程、IP、约束语法（XDC）都不能直接用。

## 2. 大赛硬性要求（摘自 `docs/FPGA 创新设计赛道选题指南…pdf`）

选题一「基于紫光同创 RISC-V 指令集 CPU 设计」（第 8–9 页）：

| 要求 | 原文要点 |
|---|---|
| 描述语言 | Verilog / SystemVerilog |
| 基础任务 | RV32I；流水线**不少于 3 级**；UART / GPIO 外设 |
| 高阶任务 | 2 路组相联 I/D Cache + 总线突发传输；BTB 动态分支预测 + 完整异常中断；AI 加速单元 |
| 软件编译工具链 | **`riscv32-unknown-elf-gcc`** |
| 性能基准 | **CoreMark v1.0** |
| 开发环境 | **Pango Design Suite (PDS)** |
| 评分公式 | `Score = CoreMark_Iterations / Total_Time × Frequency` |
| 其他指标 | CoreMark/MHz（执行效率）、最高时钟频率、**CoreMark/LUTs**（资源效率） |
| 分析报告 | **必须用 ILA 抓取的波形图**分析 CoreMark 关键算法的流水线效率 |
| 测试约束 | CoreMark 迭代次数须使运行时间 **≥ 10 秒** |
| 板卡 | 初赛不提供借用（自备或远程实验平台）；决赛企业提供 |

> ⚠️ 三点容易踩空：
> 1. 竞赛指定 `riscv32-unknown-elf-gcc`，本项目当前是 `riscv64-unknown-elf-gcc`（配 `-march=rv32i_zicsr_zifencei -mabi=ilp32` 也能产出正确 RV32 代码，但**建议与竞赛口径对齐**）。
> 2. 评分含 **CoreMark/LUTs**，意味着面积也是分数——Cache/BTB 不是越大越好。
> 3. **ILA 波形是交付物**，不是可选调试手段，必须提前规划探针与触发。

## 3. PDS 直接跑在 WSL 里（实测结论，推翻了先前的预判）

### 3.1 事实

| 事实 | 数值 | 来源 |
|---|---|---|
| PDS 最新版 | `PDS_2022.2-SP6.7.1`（ADS 综合引擎） | 官网软件下载页 |
| Windows 包 | `PDS_2022.2-SP6.7.1-ads-win64`，1384 MB | 同上 |
| Linux 包 | `PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64`，2413 MB | 同上 |
| Linux 官方标称发行版 | **仅 CentOS 7.3**（glibc 2.17 时代） | 同上 |
| 本机发行版 / glibc | Ubuntu 26.04 / **2.43** | `ldd --version` |
| **实测结果** | **`pds_shell` 零缺失库，直接可跑** | 本机 `ldd` + 实跑 |
| License | 必填，`PANGO_LICENSE_FILE`；单机版绑 MAC | 实跑报错 `Flow-0183` |

```console
$ ldd .tools/pds/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/pds_shell | grep -c "not found"
0
$ .tools/pds/.../bin/pds_shell -version
pds_shell : Fabric Compiler Shell (Version 2022.2-SP6.7.1 build 188940)
```

**结论：不必装 Windows 版。** glibc 是**向后兼容**的 —— 为 glibc 2.17 链接的二进制
在 glibc 2.43 上照常运行（反过来才会出问题）。先前"跨 26 个 glibc 大版本不可行"的
判断是错的，实际情况是零缺失依赖。

### 3.2 哪些能跑、哪些不能

| 工具 | 形态 | WSL 内可用性 |
|---|---|---|
| `pds_shell` | CLI / Tcl 批处理 | ✅ **完全可用**（综合/PnR/时序/码流） |
| `cdt_cfg_shell` | CLI（下载配置） | ✅ 可用 |
| `pds` | Qt GUI | ⚠️ 需 X 显示，WSLg 下可用 |
| `ta`（时序分析）/ `pce`（约束编辑）/ `de` / `ip_compiler` | Qt GUI | ⚠️ 同上，需 WSLg |
| `cdt_dbg`（Fabric Debugger，ILA） | Qt GUI + Tcl | ⚠️ GUI 需 WSLg；Tcl 接口可在 CLI 驱动 |

> 因此**后端流程完全可以脚本化**，已接进 `make synth / devmap / pnr / timing / bit`，
> 封装在 `scripts/pds_build.sh`。GUI 只在需要看波形/编辑约束时开。

### 3.3 License（当前唯一阻断项）

实测无 License 时的报错：

```console
$ pds_shell -project design.pds -run compile
E: Flow-0183: Environment variable PANGO_LICENSE_FILE is not set.
Check license failed.
```

- 取值可以是 **单机版 license 文件路径**，也可以是 **`端口@服务器`**（服务器版）
- 单机版**绑定 MAC** 与 hostname（官方手册常见问题里有「HOSTNAME 与 IP 地址不符」「没有安装网卡」）
- ⚠️ **License 是限期授权，不是永久**：官方 PDS User Guide 写明，每次启动若 license 剩余
  有效期 ≤30 天会提示到期时间 —— 备赛周期长，注意别在决赛前过期
- ⚠️ **PDS Lite 不能替代**：官网明写 Lite 支持「Logos 系列 **PGL50H 及以下**规模」，
  **不含 PG2L100H**。所以 License 是必申请项，没有免费绕过路径。
- 申请：[官网 License 表单](https://www.pangomicro.com/resources/software/pds/#sq)（NODE-LOCKED），疑问 marketing@pangomicro.com
- 板卡资料包里通常附带**通用 License**，另有 TAP-Windows 虚拟网卡改 MAC 的社区做法
- 详细取证见 `docs/RESEARCH_PDS_TOOLCHAIN.md` §7

> ✅ **WSL 绑 MAC 是可行的**：本机 `/mnt/c/Users/Administrator/.wslconfig` 里设了
> `networkingMode=mirrored`，WSL 直接镜像宿主机网卡，**MAC 跨重启稳定**
> （默认 NAT 模式下 WSL 每次开机随机生成 MAC，那样 license 会反复失效）。
> 申请时填 `ip link` 看到的 `eth0` 的 MAC。
>
> 本机 `eth0` 实测为 `98:bb:1e:86:1b:5b`（默认路由所在接口）。
> **提交前请重新跑 `make pds-license` 确认** —— 它会列出候选 MAC 并说明当前
> 网络模式是否满足要求。
>
> **填哪个 MAC 能同时兼容两个平台**：mirrored 模式下 WSL 看到的**就是宿主机真实
> 网卡 MAC**，而 Windows 侧 PDS 看到的也是同一批 MAC。所以填默认路由那个网卡的
> MAC，**WSL 与 Windows 两个平台都能激活**。
>
> ⚠️ **保留退路**：WSL 内的 License 匹配本机**尚未实测**（还没拿到 License）。
> 万一 WSL 里认不过，Windows 版 PDS 安装包同样可免登录下载
> （`PDS_2022.2-SP6.7.1-ads-win64.zip`），后端流程整体搬到 Windows 即可 ——
> 这也是唯一"必须回到 Windows"的兜底路径。**拿到 License 后先跑一次
> `make synth` 验证，再决定后端流程放哪边。**

### 3.4 重要踩坑（来自 pango-mcp 的实战记录）

- **`pds_shell` 即使某阶段报错也返回退出码 0** —— 必须 grep 日志里的 `^E:` 判定成败，
  不能信退出码。`scripts/pds_build.sh` 已强制做这件事。
- `.pds` 是 S-expression 文本：括号必须平衡；`_version` 必须恰好是 `1.1.0`；
  `_comment` 必须是 `_flow` 的第一个子节点。手写容易错，故用
  `scripts/gen_pds_project.py` 生成。
- **器件封装必须与本板一致**：盘古100Pro+ 是 **FBG676**。
  写成 FBG484（盘古100K 的封装）会构建失败，且**引脚约束不可跨封装复用**。
- `.pds` 里记录的源文件路径是**相对 .pds 所在目录**的。

### 3.5 下载与编程工具的正确名字

| ❌ 常见错称 | ✅ 实际名称 |
|---|---|
| Pango Programmer / `PangoProgrammer.exe` | **Fabric Configuration**，可执行文件 `cdt_cfg.exe`（GUI）/ `cdt_cfg_shell`（Tcl） |
| `...\programmer\bin\` | 就在 `<PDS根目录>/bin/` 下 |
| `.bit` / `.fs` 产物 | Pango **不存在**这两个扩展名 |

产物扩展名：**`.sbit`**（带 header，直下 FPGA）、**`.bin`**（无 header，给 MCU）、
**`.sfc`**（写 QSPI Flash）。详见 `docs/RESEARCH_PDS_TOOLCHAIN.md` §2。

> ⚠️ **本板没有板载下载器**，必须外接 FTDI 方案的 JTAG 下载器，
> 插在 **J12（2×5、2.54mm）** 排针上。引脚定义与采购建议见
> `docs/RESEARCH_BOARD_DOWNLOADER.md`。

### 3.6 分工

```
WSL (Ubuntu 26.04) —— 绝大部分工作都在这
├── RTL 编写（VSCode + Remote-WSL）
├── 仿真：Icarus Verilog / Verilator
├── RISC-V 交叉编译 · riscv-tests · CoreMark
├── Lint / 格式化（Verible）
├── 波形分析（Surfer）
└── 后端：pds_shell → 综合 / PnR / 时序 / 码流 / ILA 插入
                     ↑ make synth / devmap / pnr / timing / bit

Windows —— 只剩"接触硬件"这一件事
├── 插 JTAG 下载器（USB 直通进 WSL 需要 root 装 udev 规则，本机无 sudo，走不通）
├── 跑 cdt_js -port 65420 当 JTAG 服务器
└── 可选：WSLg 起 GUI（pds / ta / cdt_dbg）看时序与波形
```

**烧录怎么走**（板子接在 Windows 侧）：

| 方案 | 做法 | 把握 |
|---|---|---|
| **A. JTAG over TCP/IP**（推荐） | Windows 侧跑 `cdt_js --port 65420`，WSL 侧 `cdt_cfg -ip <win-host> -port 65420 -file prog.tcl` | ✅ 官方文档支持该拓扑；⚠️ WSL↔Windows 端口连通性需实测（用宿主 IP 比 127.0.0.1 稳） |
| B. SVF + OpenOCD | PDS 里 `.sbit` 右键 *One Step Create SVF*，用通用 FT2232 线 + OpenOCD 在 Linux 烧 | ⚠️ 推断可行，**无实测先例**；但 `0403:6010` + 标准 MPSSE 布局让可行性较高 |
| C. 全在 WSL 直连 USB | `cdt_cfg` 直接访问设备节点 | ❌ **确定性不可行**，见下 |

**方案 C 为什么封死**（官方 `install.sh` 实际做的事）：

```
if [ $UID -ne 0 ]; then echo "ERROR: Change your privilege to user ROOT!"; exit 1
```

root 阶段做三件事，缺一不可：
1. 装 `libftd2xx` 到 `/usr/local/lib`
2. 拷 `99-zpangodevices-udev.rules` 到 `/etc/udev/rules.d/` + `udevadm control --reload`
3. **把内核自带的 `ftdi_sio` / `usbserial` 加入黑名单并 `rmmod`（需重启）**

> ⚠️ 第 3 步是最容易踩的坑：**不屏蔽 `ftdi_sio`，内核会抢占 FT2232H，专有 D2XX 完全用不了。**
> 本机 `sudo` 被禁，这三步一步都做不了 —— **别再试方案 C**。

**烧录成功判据**：`cdt_cfg` 会打印 **`The done bit is 1`**，可据此做 CI 断言。
`cdt_cfg` 的 CLI 选项：`-ip` / `-port` / `-file` / `-args {…}`（替换 tcl 里的 `%s`）/
`-device_index` / `-mode` / `-clock_mode`，另有约 85 条 `cfg_*` Tcl 命令
（`cfg_connect` / `cfg_scan_chain` / `cfg_assign_file` / `cfg_program` / `cfg_verify` …）。

> ⚠️ **未验证**：`cdt_cfg` 烧录是否需要 License。License 通常只卡综合/布局布线，
> 编程器大概率不需要，但没有证据，请实测。

> WSL 侧无法直连 USB 下载器是本机唯一"必须回到 Windows"的环节。
> 下载器的选择与 J12 引脚定义见 `docs/RESEARCH_BOARD_DOWNLOADER.md`：
> **J12 是 2×5 / 2.54mm，1=TCK 2=GND 3=TDO 4=3.3V 5=TMS 9=TDI 10=GND，
> 且是 Altera USB-Blaster 的引脚顺序，不是 ARM 标准顺序**。
> 注意创龙的 TL-PGMCable 是 14pin/2.0mm，**不能直插**，需转接。

#### ✅ 下载器 VID:PID 已从官方包中坐实

从官方 Linux 包内的 `99-zpangodevices-udev.rules`（位置：
`.tools/pds/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/99-zpangodevices-udev.rules`）原文：

```
ACTION=="add", ENV{DEVTYPE}=="usb_device", ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010", GROUP="users", MODE="0666"
# The following udev rules support all Pango USB Cable using FTDI FT2232H
```

| 项 | 值 |
|---|---|
| VID | **`0x0403`**（FTDI） |
| PID | **`0x6010`**（FT2232H **出厂默认** ID） |
| 芯片 | FTDI **FT2232H**，JTAG 走 channel A 的 MPSSE：`AD0=TCK / AD1=TDI / AD2=TDO / AD3=TMS` |

**这条的实用价值**：`0403:6010` 是 FT2232H 的**默认** VID:PID，PDS 按它匹配设备 ⇒
**任意通用 FT2232H 模块（如 FT2232H Mini Module）都能被 PDS 直接识别**，
不必购买原厂 Pango USB Cable。买板卡下载器时可以省一笔。

> ⚠️ 该 udev 规则同时说明：Linux 下访问下载器需要 root 把它装到
> `/etc/udev/rules.d/`（本机无 sudo，走不通）—— 这进一步支持用方案 A
> （Windows 跑 `cdt_js`，WSL 连过去）。
>
> ⚠️ 另外 `AD0..AD3 = TCK/TDI/TDO/TMS` 正是 OpenOCD 最常见的 FT2232 MPSSE 布局，
> 配合 PDS 可导出**全器件通用 SVF**，「OpenOCD 在 Linux 侧烧录」值得花 1 小时验证
> （目前是推断，无实测先例）。

## 4. 已就绪（实测可用，无需再装）

| 工具 | 版本 | 位置 | 实测 |
|---|---|---|---|
| riscv64-unknown-elf-gcc | 14.2.0 | `.tools/riscv/usr/bin/` | ✅ 汇编→链接→objdump 全通 |
| Icarus Verilog | 12.0 | `.tools/sim/usr/bin/` | ✅ |
| Verilator | 5.032 | `.tools/sim/usr/bin/` | ✅ |
| Verible（含 verible-verilog-ls） | v0.0-4200-g4fa5630e | `.tools/verible/bin/` | ✅ 静态二进制，17 MB |
| pip / venv | 26.2.1 / Python 3.14 | `.tools/pyenv/` | ✅ 独立环境，不碰系统 |
| riscv-tests | rv32ui-p ×42 + rv32mi-p ×16 | `.tools/src/riscv-tests/` → `build/riscv-tests/` | ✅ 已编译并转 hex |
| **PDS（Linux 版）** | 2022.2-SP6.7.1 build 188940 | `.tools/pds/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/` | ✅ `pds_shell` / `cdt_cfg_shell` 实测可跑 |
| CoreMark | EEMBC v1.01 | `sw/coremark/` + `sw/coremark/rv32i/` | ✅ 交叉编译通过（text 28064 B） |
| python3 / make / g++ / git | 3.14 / 4.4 / 15.2 | 系统 | ✅ |
| VSCode（Windows 侧） | 1.137.0 | `D:\Microsoft VS Code` | ✅ 可从 WSL 调 `code` |

> 系统 python 的 `ensurepip` 是缺失的，`python3 -m pip` 不可用；`python3 -m venv` 也会失败。
> 上面 `.tools/pyenv/` 是用 `python3 -m venv --without-pip` + `get-pip.py` 引导出来的等价方案。
> 所有工具设置统一走 `source scripts/env.sh`。

## 5. 待补清单

### 5.1 阻断性（没有就无法完成赛题）

| 项 | 获取方式 | 状态 |
|---|---|---|
| ~~PDS 2022.2-SP6.7.1~~ | ~~官网下载页~~ —— **已改为 Linux 版并在 WSL 内解包** | ✅ 已完成（§3） |
| **PDS License** | [官网申请表单](https://www.pangomicro.com/resources/software/pds/#sq)（NODE-LOCKED，填 `eth0` 的 MAC），疑问 marketing@pangomicro.com | 🔄 **已提交申请，等 3 个工作日** |
| ~~板卡资料包 / 真实引脚约束~~ | 已从本地资料包取到官方 demo 的 `.fdc`，`constr/top.fdc` 已填真实引脚并交叉核对 | ✅ 已完成（见 §9） |
| **JTAG 下载器** | 若走**远程实验平台**则**不需要**；只在自购实体板时才要。见 §9 | ⬜ 视路线而定 |
| **CoreMark v1.0** | 赛题写 v1.0；EEMBC GitHub **只有 v1.01 tag** | ⚠️ 已引入 v1.01，见下 |
| **riscv32-unknown-elf-gcc** | 竞赛指定口径；现用 riscv64 工具链 + `-march=rv32i_*` 等价产出 | ⚠️ 口径待对齐 |

> 引脚约束文件缺失是**最常见的卡点**：没有它综合能过但布局布线报错，出不了码流。
> 本项目已解决，来源见 §9。
>
> **CoreMark 版本差异**：`https://github.com/eembc/coremark` 公开 tag 只有 `v1.01`，
> 而赛题指南第 9 页明确写「CoreMark **v1.0**」。两者算法一致，v1.01 修了若干移植层缺陷。
> 建议**向组委会确认**接受哪个版本；当前仓库引入的是 v1.01。

### 5.2 WSL 侧命令行工具

| 工具 | 用途 | 获取 |
|---|---|---|
| 工具 | 用途 | 状态 |
|---|---|---|
| **Verible** | SV 格式化 + lint（对应「代码规范」评分项） | ✅ `.tools/verible/` |
| **pip** | 依赖 Python 的工具（cocotb 等）的前提 | ✅ `.tools/pyenv/` |
| **riscv-tests** | `PLAN.md` 阶段 1/2/3/5 的验收判据 | ✅ 58 个镜像 |
| **波形查看器** | Surfer / WaveTrace | ✅ VSCode 插件内嵌 |
| spike | 可选（PLAN 阶段 8）；系统无 autoconf/automake，源码编译需先补依赖 | ⬜ 可选 |

### 5.3 VSCode 插件（ID 均经 Marketplace API 核实）

| 优先级 | 插件 ID | 用途 | 状态 |
|---|---|---|---|
| ★★★ | `ms-vscode-remote.remote-wsl` | **接 WSL**，整个工作流的前提 | ✅ 已装 |
| ★★★ | `mshr-h.VerilogHDL` | Verilog/SV 语法、lint、ctags | ✅ 原有 |
| ★★☆ | `sterben.fpga-support`（Digital IDE） | 国产 FPGA 专用，v0.4.6；支持 `.sv/.v/.vcd/.fdc` 等，可挂国产工具链 | ✅ 已装 |
| ★★☆ | `surfer-project.surfer` | 波形查看（VSCode 内嵌） | ✅ 已装 |
| ★★☆ | `CHIPSAlliance.verible` | 官方 Verible 格式化/lint 前端 | ✅ 已装 |
| ★★☆ | `wavetrace.wavetrace` | 波形查看备选 | ✅ 已装 |
| ★☆☆ | `teros-technology.teroshdl` | 文档生成、模块依赖图、状态机图（答辩材料） | ✅ 已装 |
| ★☆☆ | `ms-python.python` | 参考模型 / 脚本 | ✅ 已装 |
| ★☆☆ | `eamodio.gitlens` | Git 历史 | ✅ 已装 |

> ⚠️ **装完 `remote-wsl` 后，WSL 侧的 `code` 命令会转去远程模式**，
> 在 `~/.vscode-server` 建好之前无法再用来装扩展。
> 之后装扩展请走 Windows 侧：PowerShell 中 `Set-Location C:\; & 'D:\Microsoft VS Code\bin\code.cmd' --install-extension <id>`。
> （`cmd.exe /c` 在 WSL 的 UNC 路径下会静默失败，用 PowerShell 更稳。）

### 5.4 项目骨架（本次已补）

`PLAN.md` 阶段 0 已验收通过：

| 文件 | 作用 |
|---|---|
| `Makefile` | `toolcheck` / `sw` / `sim` / `lint` / `fmt` / `fmt-check` / `riscv-tests` / `sizes` / `clean` |
| `scripts/env.sh` | 统一 PATH 与 ISA/器件变量，`source` 即用 |
| `scripts/elf2hex.py` | ELF → `$readmemh` hex（无需 pip 包） |
| `scripts/build_riscv_tests.sh` | 编译官方测试套件并转 hex |
| `sw/common/link.ld` | 链接脚本，`.tohost` 对齐 riscv-tests 约定 |
| `sw/common/start.S` | crt0，`_start` @ `0x8000_0000` |
| `sw/hello/main.c` | 冒烟程序（不含 M 扩展，纯 RV32I） |
| `sim/model/mem_model.sv` | Harvard 双端口存储模型，同步读 + 字节使能写 |
| `sim/tb/tb_flow_smoke.sv` | 仿真流程冒烟测试 |
| `.rules.verible_lint` | Verible 规则：参数/常量用全大写（RTL 惯例） |

**验收结果**（实测）：`make toolcheck` 9 项全 OK；`make sw` 产出 elf/bin/hex/dump；
`make sim` 冒烟测试 PASS；`make lint` / `make fmt-check` PASS；`make riscv-tests` 生成 58 个镜像。

下一个缺口是 `rtl/core/` —— CPU 本体尚未开始，对应 `PLAN.md` 阶段 1。

## 6. 官方资源入口

| 资源 | 链接 |
|---|---|
| PDS 软件与 License | https://www.pangomicro.com/resources/software/pds/ |
| PDS Lite | https://www.pangomicro.com/resources/software/pdslite/ |
| 紫光同创 IP 资源 | https://www.pangomicro.com/resources/ip/Memory/ |
| 逻辑矩阵社区（盘古676系列100Pro+ 文档） | https://szlogicmatrix.com/category/documents/盘古676系列100Pro+ |
| 相关资料获取（需登录） | https://szlogicmatrix.com/forum-post/410.html |
| 盘古100Pro+ 硬件实验指导手册 | https://szlogicmatrix.com/388.html |
| FPGA 远程实验室 | https://szlogicmatrix.com/category/documents/fpga远程实验室 |
| 远程硬件调用 | http://www.logicmatrixsemi.com:5174/ |
| B 站技术视频 | https://space.bilibili.com/507416742 |
| 技术支持 QQ 群 | 1070870039；930128629 |

## 7. 执行顺序与当前进度

| # | 事项 | 状态 |
|---|---|---|
| 1 | **VSCode**：装 remote-wsl 等 9 个插件 | ✅ 已完成 |
| 2 | **WSL**：Verible、pip、riscv-tests、CoreMark | ✅ 已完成 |
| 3 | **项目**：Makefile、目录结构、仿真流程（`PLAN.md` 阶段 0） | ✅ 已验收 |
| 4 | **Windows**：装 PDS 2022.2-SP6.7.1 win64 → 申请并激活 License | ⬜ **待你操作**（NODE-LOCKED，绑机器） |
| 5 | **注册逻辑矩阵社区** → 取盘古100Pro+ 资料包 → 引脚约束文件 | ⬜ **待你操作**（需微信扫码） |
| 6 | **rtl/core/**：RV32I 单周期 → 五级流水线（`PLAN.md` 阶段 1–4） | ⬜ 下一步 |

---

## 8. 没有实体板卡时的路径

初赛**不提供板卡借用**（决赛才由企业提供）。没有板卡不影响开发，但要提前规划：

| 阶段 | 没有板卡能否做 | 说明 |
|---|---|---|
| RTL 编写 + 仿真验证 | ✅ 完全可以 | 阶段 1–6 的全部验收都在仿真里完成 |
| CoreMark 跑分 | ✅ 仿真可跑 | 但仿真频率无意义，**真实 CoreMark/MHz 必须上板** |
| 综合 / 布局布线 / 时序 | ⚠️ 部分 | PDS 装 Windows 后本地就能跑综合与 PnR，能拿到**资源占用与最高频率** |
| 出码流 + 上板实测 + ILA 波形 | ❌ 必须有板 | 而 **ILA 波形是赛题明确要求的交付物** |

**替代方案**（选题指南第 15 页）：
- [FPGA 远程实验室](https://szlogicmatrix.com/category/documents/fpga远程实验室) —— 用户使用手册见 <https://szlogicmatrix.com/1501.html>
- [远程硬件调用](http://www.logicmatrixsemi.com:5174/)
- 淘宝官方店购买（提供参赛队伍编号可享折扣）：<https://shop372525434.taobao.com/>

> 建议：**阶段 1–6 先在仿真里全部做完**，同时尽早在社区申请远程硬件或购买板卡，
> 把「出码流 + ILA 抓 CoreMark 波形 + 主频测试」这条链路留出充足时间。
> 这条链路是赛题评分项，且依赖 PDS License 与实体板卡，是最容易在末期卡住的地方。

---

## 9. 官方配套资料包（已到手）

位置（百度网盘下载器）：

```
D:\BaiduPCS-Rust-v2.0.1-windows-x86_64\downloads\
    2026FPGA创新设计竞赛紫光同创杯资料包\
        盘古100Pro+开发板（MES2L676-100HP）配套资料\
```

总体积 **51 GB**（整个包），其中盘古100Pro+ 部分 5.1 GB。下载**完整**
（无 `.downloading` / `.baiduyun` 等未完成标记）。

### 9.1 目录与用途

| 目录 | 内容 | 对本项目的价值 |
|---|---|---|
| `1_Demo_document/` | 官方教程 PDF ×9（硬件/通用/图像/教材配套 + 工具使用篇） | 引脚表、约束语法 |
| `2_Demo/` | 基础与进阶例程（`.rar`，2_2～2_13 / 3_1～3_11 / 4_1～4_15） | **`.fdc` 引脚约束来源** |
| `3_Hardware/` | 底板原理图 `.sch` / `.pcb`、点位图 PDF | 查任意网络连接 |
| `4_IC_datasheet/` | 板上芯片数据手册 | — |
| `5_Software/` | **`PDS_2022.2-SP6.4-win64.zip`**、**`小眼睛FPGA--license申请模板.xlsx`**、串口/网络调试助手 | ⭐ License 申请模板 |
| `6_doc/` | VESA 时序等 | — |
| `7_FMC扩展子卡及Demo/` | FMC 子卡资料（含 36 个 `.fdc`） | 扩展卡引脚 |
| `8_软核/` | `Embedded.zip`（2.12 GB） | ⭐ 官方软核资料 |
| `9_远程升级/` | 双启动 / MultiBoot 远程升级 | 对应官方例程第 38 条 |

> **`5_Software/PDS/PDS_2022.2-SP6.4-win64.zip`** 就是厂商实测的 PDS 版本，
> 与官方 demo 的 `.pds` 里 `(_flow fab_demo "2022.2-SP6.4")` 一致。
> Windows 侧要用 PDS 时直接装这个，不必从官网下。

### 9.2 ⚠️ 下载缺口（需补）

| 项 | 状态 |
|---|---|
| `2_Demo/2_1_*` | 不存在 —— **正常**。`实验指导手册对应demo.txt` 写明教程2 对应 `demo2_2～2_13` |
| `2_Demo/4_8_*` | **缺失**。同上文件写明教程4 对应 `demo4_1～4_15`，但实际只有 14 个（4_1～4_7、4_9～4_15） |
| 其余 | 编号连续，目录齐全（顶层 9 个目录全在） |

→ **建议重新下一遍 `4_8`**，确认原始分享里是否本来就没有。

### 9.3 取到的真实引脚（已写入 `constr/top.fdc`）

来源：解包 `2_Demo` 里的 `2_8_uart_test.rar` / `4_1_led_test.rar` / `2_7_key_led_test.rar`，
取其中官方 `.fdc`。**逐项交叉核对，与官方完全一致。**

| 信号 | 引脚 | 信号 | 引脚 |
|---|---|---|---|
| `clk` | **D18** | `uart_tx` | **C24** |
| `rst_n`（官方叫 `rstn`） | **C22** | `uart_rx` | **B24** |
| `led[0]` | A20 | `led[4]` | A17 |
| `led[1]` | C18 | `led[5]` | A18 |
| `led[2]` | C19 | `led[6]` | C17 |
| `led[3]` | E18 | `led[7]` | B17 |
| `key[0]`（备用） | C23 | | |

副本存在 `.tools/board/`（gitignored）：三个官方 `.fdc` + 完整 UART demo 源码。

### 9.4 板子时钟 = **27 MHz**（三个独立证据吻合）

| 证据 | 推算 |
|---|---|
| LED demo `4_1_led_test` | `CNT_MAX = 26'd13_500_000`，2×13.5M = 27M 周期 = 1 Hz 闪烁 → 27 MHz |
| UART demo `2_8_uart_test` | `BPS_NUM = 16'd234`，27,000,000 ÷ 115200 = 234.4 → 27 MHz |
| PLL demo `2_5_pll_test` | IP 配置里 `localparam real CLKIN_FREQ = 27.0` → 27 MHz |

⚠️ **官方 demo 全都没有写 `create_clock`** —— PDS 会自动补一条
`-period 1000`（1 MHz）并报 `SDC-2025` 警告。竞赛要冲主频，这一条必须自己写。
本项目的 `constr/top.fdc` 已按 27 MHz（`-period 37.037`）约束。

### 9.6 官方 RISC-V 参考设计：`pgr_picorv32`

从 `8_软核/Embedded.zip` 里解出（内层 590 MB，解压后 568 MB），
已存到 `.tools/board/softcore/pgr_picorv32_v1_0/`（gitignored）。

内容：完整 PDS 工程（`pnr/picorv32.pds`）+ PLL IP + 约束 + 仿真 + **已生成的码流**，
外加官方《PicoRV32 DEMO 应用指南》PDF。

> ⚠️ **目标器件是 `Logos / PGL22G / -7 / BG256`，输入时钟 50 MHz** ——
> 与我们本板（Logos2 / PG2L100H / -6 / FBG676，27 MHz）**都不同**，
> 所以**其中的引脚约束不可用**。它的价值在下面三点。

| 可复用的东西 | 位置 | 对我们的用处 |
|---|---|---|
| **PLL 输出的时序约束写法** | `pnr/source/PICORV32_c.fdc` | 阶段 7 冲主频必需 |
| **`simpleuart.v`（137 行）** | `src/picosoc/` | 阶段 7 CoreMark 串口输出 |
| **`picosoc.v`（184 行）** | `src/picosoc/` | 存储映射外设的组织方式 |

官方 PLL 约束原文（50 MHz 输入 ×4 → 200 MHz）：

```
create_clock -name {clk_in}  clk_50m -period {20} -waveform {0.000 10.000}
create_generated_clock -name {sys_clk} -source [get_ports {clk_50m}] \
    [get_pins {u_pll.clkout0}] -master_clock [get_clocks {clk_in}] -multiply_by {4}
```

即 PDS 里用 `create_generated_clock` + `[get_pins {u_pll.clkout0}]` 约束 PLL 输出，
这是把 CPU 从 27 MHz 提到更高频率的标准做法。

外设寄存器映射的参考（`picosoc.v`）：`perp_addr + 0x10` = UART 数据、
`+0x20` = GPIO 输出、`+0x30` = GPIO 输入。

### 9.5 Windows 侧解包工具

WSL 里**没有** `unrar` / `7z` / `bsdtar`，但 Windows 侧装过 **7-Zip**，可走 interop：

```bash
# 注意：7z.exe 要用 Windows 路径，WSL 路径会报"拒绝访问"
/mnt/d/7-Zip/7z.exe x -y -o"$(wslpath -w /目标目录)" "$(wslpath -w /源文件.rar)"
```
