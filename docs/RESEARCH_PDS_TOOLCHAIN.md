# 紫光同创 Pango Design Suite (PDS) 工具链与 Windows 下载工具 调研报告

> **目标器件族**：Logos2 / PG2L100H
> **涉及版本**：PDS 2022.2 / 2022.2-SP6.4、PDS 2020.3、PDS 2021.4（官方英文手册版本）
> **调研方法**：官方 PDF（含从官方安装包内解包出的手册）+ archive.org 上的官方 PDF 镜像全文 + 厂商教程。所有结论均附 URL。
> **证据分级**：✅ VERIFIED（有官方/一手 URL 直接支持）｜⚠️ UNCERTAIN/INFERRED（推断或仅有二手来源）｜❌ NEGATIVE（明确查无）

---

## 0. 关键结论速览（TL;DR）

| 问题 | 结论 | 分级 |
|---|---|---|
| Windows 编程工具叫 "Pango Programmer" 吗？ | **否**。官方名称是 **Fabric Configuration**（PDS 内部组件名 **Configuration**）。"programmer" 一词在我抽取的 23 份官方 PDF 全文中出现 **0 次** | ✅ |
| 可执行文件名 | **`cdt_cfg.exe`**（GUI）+ **`cdt_cfg_shell.exe`**（Tcl 终端）。**不存在** `PangoProgrammer.exe` / `programmer.exe` | ✅ |
| 安装位置 | `<PDS安装根目录>\bin\`，即 `C:\pango\PDS_2021.1-SP7.1\bin\cdt_cfg.exe`。**不是** `...\programmer\bin\` | ✅ |
| 支持的文件 | `.sbit`（带 header，直下 FPGA）、`.bin`（无 header，给 MCU）、`.sfc`（写 Flash）。**`.fs` 在 Pango 官方文档中不存在**；`.bit` 也不存在 | ✅ |
| QSPI Flash 固化 | **支持**（SPI Scan/Erase/Program/Verify/Readback + Convert File → `.sfc`） | ✅ |
| 双启动 / MultiBoot / Golden+App | **支持**，官方文档 UG040005 §3.7 完整描述 | ✅ |
| 双 Flash（SPI X8，两片 QSPI） | **支持**（`Read Mode is SPI X8`，生成 `_1`/`_2` 两个 sfc） | ✅ |
| 专门的「SPI Flash 固化」/「双启动」应用笔记 (AN) | ❌ **未找到** Logos/Logos2 的对应 AN。只有 AN03009 是 Compact CPLD 的 SPI 配置 AN | ❌ |
| 命令行接口 | **有，且非常完整**（pds.exe 批处理、cdt_cfg.exe CLI、Tcl 脚本、%s 占位符） | ✅ |
| 综合引擎 | **ADS 是 Pango 自研，永远存在**；"PDS with Synplify Pro" 版本额外集成 Synopsys Synplify Pro（OEM） | ✅ |
| License | `PANGO_LICENSE_FILE`（PDS）/ `SNPSLMD_LICENSE_FILE`（OEM/Synplify）。TAP-Windows 虚拟网卡 + MAC `00e2698e2618` 是**社区非官方**做法 | ✅/⚠️ |

---

## 1. Windows 编程工具的名字、可执行文件与安装路径

### 1.1 工具名称：**Fabric Configuration**（不是 "Pango Programmer"）

✅ **VERIFIED** — 官方《Fabric Configuration User Manual》开篇即定义：

> "Fabric Configuration software is to configure the FPGA chip, and it is responsible for downloading..."

- 官方 PDF：<https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek.pdf>
- 纯文本：<https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>

官方《Pango Design Suite User Manual》第 4 章 "Related Plugins" 的正式工具清单里，该项写作：

> **4.9 Fabric Configuration** — "For specific usage of Fabric Configuration, please refer to 'Fabric Configuration User Guide'."

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek.pdf>
- 文本位置：<https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（第 4.9 节）

PDS 主界面 **Tools 菜单**中的条目名是 **`Configuration`**：

> "[ Configuration ] : Configuration software"

（同上 User Manual，第 2.5 节 Tools menu 说明；截图 Figure 2-25 Tools menu）

官方《Logos2 Family FPGA Configuration User Guide》也用它作为下载工具：

> "Users can directly write the .sbit files into the FPGA through Cable using the **Fabric Configuration** tool."

- 官方 PDF（pangomicro.com 官网直链）：<http://pangomicro.com/en/uploads/69345021_1729131793.pdf>
  （文件名 *Logos2 Family FPGA Configuration User Guide*，文档号 **UG040005, V1.3**，日期 24.04.2023）

官方应用笔记 AN03009 的中文表述最直白：

> "PDS (Pango Design Suit) 下载工具（**Fabric Configuration**）下载 sbit 文件时……"

- <https://archive.org/download/pango-micro/AN03009_Compact%20Series%20CPLD%20Device%20Configuration%20and%20Programming%20Application%20Guide%20from%20SPI%20Interface%202022.05.26.pdf>
- 文本：<https://archive.org/download/pango-micro/AN03009_Compact%20Series%20CPLD%20Device%20Configuration%20and%20Programming%20Application%20Guide%20from%20SPI%20Interface%202022.05.26_djvu.txt>

### 1.2 ❌ NEGATIVE："Pango Programmer" / `PangoProgrammer.exe` / `programmer.exe`

我对 **23 份官方 Pango PDF** 做了全文文本抽取并统计（脚本 `research/extract/pdftext.py`、`pdftext2.py`）：

```
$ for f in *.txt; do echo "$(grep -o -i programmer "$f" | wc -l) / $(grep -o -i program "$f" | wc -l)  $f"; done
0 / 195  Fabric_Configuration_User_Guide_innek_djvu.txt
0 /  29  AN03009_..._djvu.txt
0 /  17  Pango_Design_Suite_User_Guide_innek_djvu.txt
0 /  34  UG050005_Titan2_..._configuration_..._djvu.txt
...（其余全部为 0）
```

**"programmer" 在全部官方文档中出现 0 次。** 同样，PDS 2022.2 官方 Release Notes 中 `Programmer: 0` 次（`grep -o "Programmer" rn.flat.txt | wc -l` → 0）。

**唯一**在网上出现 "Pango Programmer" 字样的地方是论坛匿名回复，且该回复同时提到 Pango **不使用**的 `.bit` 文件，内容明显不可靠（疑似 AI 生成）：

- <http://openedv.com/thread-352508-1-18.html>（正点原子论坛，"denike" 2025-07-14 回复："紫光官方调试器（如 Pango Programmer）…选择生成的 .bit 或 .bin 配置文件"）→ ⚠️ 不可采信

同类低质量来源还有 CSDN 文库的 AI 生成文章（提到 "Programmer 界面"）：
- <https://wenku.csdn.net/column/nj2wafw1969>

**结论**：`PangoProgrammer.exe`、`programmer.exe` 均为 ❌ 不存在的臆造名。

### 1.3 ✅ 真实可执行文件名：`cdt_cfg.exe`

**官方文档原文**（Fabric Configuration User Manual, §4.1.1）：

> "on the toolbar of the PDS interface to start the Fabric Configuration software, or double-click **"cdt_cfg.exe" in the bin directory of the PDS software installation directory** to start the software, and the user can also start it on the shell terminal of the operating system and switch to the executable program For the directory where it is located, just enter the command **cdt cfg.exe**. For more parameters, you can enter the command **cdt cfg.exe —help** to view."

- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>（约第 940–950 行）

**厂商教程给出的完整实测路径**（创龙科技 Tronlong，Logos PGL25G/PGL50G 核心板）：

> "双击 Pango Design Suite 安装目录下 **`C:\pango\PDS_2021.1-SP7.1\bin\cdt_cfg.exe`**，打开 Fabric Configuration 界面。"

- <https://cloud.tencent.cn/developer/article/2229930>
- 同文镜像：<https://www.cnblogs.com/Tronlong818/p/17167091.html>

### 1.4 PDS 安装根目录规则

✅ **VERIFIED** — PDS 官方安装手册（**从官方安装包 `PDS_2022.2-win64.zip` 内的 `Pango_Design_Suite_Windows_Install_Guide.pdf` 直接解包得到**），第六章 License 配置中反复使用：

> "假定 PANGO.exe 所在路径为 **`E:\pango\<版本名称>`**（如 PDS_2019.3）`\bin\PCL`"
> "假定 snpslmd.exe 所在路径为 **`E:\pango\<版本名称>`**（如 PDS_2019.3）`\syn\SCL\bin`"

- 安装包：<https://archive.org/download/pango-micro/PDS_2022.2-win64.zip>
- 解包后文件：`research/extract/Pango_Design_Suite_Windows_Install_Guide.pdf`（35 页，中文《Pango Design Suite 安装手册 V1.1》）

即规则为 **`<盘符>:\pango\<版本名称>\`**，例如 `C:\pango\PDS_2021.1-SP7.1\`、`C:\pango\PDS_2022.2\`。

官方《Pango Design Suite User Manual》命令行章节也用同一规则：

> `C:\Users\pango>C:\pango\PDS_2021.3\bin\pds.exe -project C:\Users\pango\Desktop\project\project.pds`

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（§5.1）

### 1.5 ✅ 已确认的 PDS 可执行文件清单

| 可执行文件 | 作用 | 位置 | 来源 |
|---|---|---|---|
| `pds.exe` | PDS 主 IDE（GUI） | `<install>\bin\` | [PDS User Manual §5.1](https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt) |
| `cdt_cfg.exe` | **Fabric Configuration（下载/固化工具，GUI + CLI）** | `<install>\bin\` | [Fabric Config UM §4.1.1](https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt)、[Tronlong](https://cloud.tencent.cn/developer/article/2229930) |
| `cdt_cfg_shell.exe` | Fabric Configuration 的**终端（Tcl）版本** | `<install>\bin\` | [Fabric Config UM §4.6](https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt) |
| `cdt_js.exe` | Fabric JtagServer（JTAG 服务，可被 Debugger/Configuration 远程连接） | `<install>\bin\` | [Fabric Debugger UM §3.1](https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1.pdf) |
| `PANGO.exe`, `lmgrd.exe` | PDS License Server (PCL) | `<install>\bin\PCL\` | [安装手册 V1.1](https://archive.org/download/pango-micro/PDS_2022.2-win64.zip) |
| `snpslmd.exe`, `lmgrd.exe` | OEM(Synopsys) License Server (SCL) | `<install>\syn\SCL\bin\` | 同上 |
| `synplify_pro.exe` | Synopsys Synplify Pro（OEM） | `<install>\syn\...` | 同上（"双击 synplify_pro.exe 或点击 PDS 主界面菜单栏 Tools-Synplify Pro"） |

### 1.6 ✅ 安装包内容（一手证据）

我用 HTTP Range 请求读取了 archive.org 上 `PDS_2022.2-win64.zip`（1,883,146,309 字节）的 **ZIP 中央目录**，该包**只有 3 个条目**：

```
Pango_Design_Suite_Windows_Install_Guide.pdf   usize=5,112,585   csize=3,866,868   off=0
Release_Notes.pdf                              usize=  418,835   csize=  392,252   off=3,866,942
Setup.exe                                      usize=1,906,710,080 csize=1,878,886,799 off=4,259,241
```

（Parse 脚本见 `research/extract/`；原始包 URL：<https://archive.org/download/pango-micro/PDS_2022.2-win64.zip>）

- `Setup.exe` 是 **Nullsoft Install System (NSIS)** 安装器（其 manifest 中 `name="Nullsoft.NSIS.exehead"`, `description="Nullsoft Install System v13-Sep-2020.cvs"`, `requestedExecutionLevel level="requireAdministrator"`）。
- ⚠️ **INFERRED**：因 `Setup.exe` 为 NSIS 且体积 1.9 GB（archive.org 下载速率不足以完整拉取），我**未能**取得安装后的完整目录树。因此 **PDS 2022.2 的确切安装文件夹名（`PDS_2022.2` 还是 `PDS_2022.2-SP6.4`）未经一手验证**；但 `\bin\` 这一层由 1.3/1.4/1.5 的多份官方文档交叉确认。

### 1.7 ❌ 对 `C:\Pango\Pango_Design_Suite_2022.2\programmer\bin\` 的判定

- 官方文档中**没有任何** `programmer` 目录或 `Programmer` 工具的记载（0 命中）。
- 下载工具 `cdt_cfg.exe` 明确位于 **`<install>\bin\`**（不是子目录 `programmer\bin\`）。
- 因此该路径猜测 **被否定**。⚠️ 但我无法 100% 排除安装器另外创建了一个名为 `programmer` 的空/辅助目录（未取得完整文件列表）。

---

## 2. 可下载/可处理的文件类型：`.sbit` / `.bin` / `.sfc`，以及 `.fs` / `.bit` 的否定

### 2.1 ✅ 官方权威定义（Table 3-2）

《Logos2 Family FPGA Configuration User Guide》(UG040005, V1.3)，§3.2.1 Bitstream Generation，**Table 3-2 Descriptions of PDS Configuration Files**：

| Extension | 官方描述（原文） |
|---|---|
| **`.sbit`** | "Binary configuration data that **includes header information** (bitstream name, date, etc.). The configuration tool recognizes the header information but **does not write it into the FPGA**. Users can directly write the .sbit files into the FPGA through Cable using the **Fabric Configuration** tool." |
| **`.bin`** | "Binary configuration data **without header information (pure bitstream)**, suitable for **user configuration schemes, such as microprocessor-based FPGA configuration**." |
| **`.sfc`** | "Bitstream files **written into Flash**, which are **converted from the .sbit files**." |

- 官方 PDF：<http://pangomicro.com/en/uploads/69345021_1729131793.pdf>（§3.2.1 / Table 3-2，约第 47–48 页）
- 抽取文本（本地）：`research/pango-docs/logos2_config.clean.txt`

### 2.2 ✅ 生成关系（官方 Mermaid 等价描述）

同一节：

> "the .sbit files are default bitstream files generated upon compilation by the PDS tool, and can be generated by running **'Generate Bitstream'**."
> "right-click on [Generate Bitstream], select [configure] … Check the **[Create Bin File]** option, click [OK], and rerun [Generate Bitstream] to generate **both .sbit and .bin files simultaneously**."
> "In the [Fabric Configuration] tool interface, click on [Operations] in the menu bar, and select **[Generate Flash Programming File]** … to generate the Flash configuration file the **.sfc** file."

**关系链**：
```
RTL → [PDS: Generate Bitstream] → .sbit (带信息头)
                                  └─(勾选 Create Bin File)→ .bin (纯位流，无信息头)
.sbit → [Fabric Configuration: Operations > Convert File > Generate Flash Programming File]
      → .sfc (含 Flash 器件/读写模式/起始地址等信息的烧录文件)
```

PDS User Manual 对 "Create Bin File" 的说明：

> "[ Create Bin File ] Choose whether to generate a bit file **without information header**."

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（§3.9 Generate Bitstream）

PDS 2022.2 官方 Release Notes 补充：

> "生成级联位流界面，支持生成 bin 文件并可以按照 byte、word 反转……在 Configure 组件的 ConvertFile-GenerateDaisyChainFile 界面增加 **CreateBinFile、ReverseBitInaByte、ReverseByteInaWord** 选项。选择勾选生成 bin 文件，将同时生成 sbit 文件和 bin 文件。还可勾选两种翻转功能，仅会对生成的 bin 文件翻转，不会翻转生成的 sbit 文件。"

- 取自官方安装包内 `Release_Notes.pdf`：<https://archive.org/download/pango-micro/PDS_2022.2-win64.zip>

### 2.3 ✅ PG2L100H 位流大小

UG040005 Table 3-3：**PG2L100H `*.sbit` 未压缩 = 3.61 MByte**。

- <http://pangomicro.com/en/uploads/69345021_1729131793.pdf>

### 2.4 ❌ NEGATIVE：`.fs` 与 `.bit` 在 Pango 中不存在

我对以下官方配置手册做了扩展名穷举（正则 `[A-Za-z0-9_]{1,20}\.fs\b`）：

```
logos2_config.clean.txt  → []
logos_config.clean.txt   → []
UG050005_Titan2_..._djvu.txt → []
```

对 UG040005 全文的扩展名统计：

```
Counter({'.com': 15, '.sbit': 6, '.org': 3, '.bin': 2, '.bsm': 1, '.sfc': 1, '.ykky': 1})
```

**`.fs` 出现 0 次**（`.fs` 是高云 Gowin 的位流扩展名，与本工具链无关 —— ⚠️ 该归属为我的外部知识，未在本轮抓取中独立取证）。
**`.bit` 也不是 Pango 的扩展名**；`.bit` 是 Xilinx 的位流扩展名。

### 2.5 ✅ Fabric Configuration 实际支持的文件扩展名（官方 + 教程）

| 扩展名 | 用途 | 来源 |
|---|---|---|
| `.sbit` | JTAG 直下 FPGA（`cfg add device -file X.sbit`） | [Fabric Config UM §4.5.2](https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt) |
| `.sfc` | 写外部 SPI Flash（`cfg flash assign file -file X.sfc`） | 同上 §4.5.3 |
| `.svf` / `.pef` | SVF/PEF 烧录脚本（`cfg_one_step_create_svf`, `cfg_svf_to_pef`） | 同上 §4.3.21 |
| `.nky` | 位流加密密钥文件（96-bit GCM 初值 + 256-bit key） | [UG040005 §3.2.1](http://pangomicro.com/en/uploads/69345021_1729131793.pdf) |
| `.msk` / `.smsk` | 掩码文件 | [PDS User Manual](https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt) |
| `.bsm` | BSDL 边界扫描文件（"refer to the BSDL (*.bsm) file in the PDS installation directory"） | [UG040005](http://pangomicro.com/en/uploads/69345021_1729131793.pdf) |
| `.fic` | Fabric Inserter 调试核配置文件 | [MES50HP PDS快速使用手册](https://bbs.elecfans.com/m/jishu_2362529_1_1.html) |
| `.fdc` | 引脚/物理约束文件 | 同上 |
| `.pds` | PDS 工程文件 | [Tronlong](https://cloud.tencent.cn/developer/article/2229930) |
| `.idf`, `.sdc`, `.pcf`, `.ccr`, `.rpt` | IP 例化/时序约束/物理约束/约束检查报告 | [PDS User Manual ch.5/9](https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt) |

⚠️ **UNCERTAIN**：`.bin` 是否可被 Fabric Configuration **直接**下载到 FPGA。Fabric Configuration 手册全文 `grep -c "\.bin"` = **0**，说明该工具的文件对话框只认 `.sbit`/`.sfc`/`.svf`/`.pef`。官方把 `.bin` 定位为"给 MCU/处理器配置方案用"。

---

## 3. QSPI Flash 固化 与 双启动 / MultiBoot / 双 Flash

### 3.1 ✅ QSPI/SPI Flash 固化：**支持**

《Fabric Configuration User Manual》§4.3.13–4.3.18 完整列出 SPI Flash 操作：

- 4.3.13 **SPI Scan Flash device**
- 4.3.14 **SPI Erase Flash Device**（block / full chip / sector / page / Auto）
- 4.3.15 **SPI programming Flash device**（Typical / Fast / Slow Program 三种模式）
- 4.3.16 **SPI verification Flash device**
- 4.3.17 **SPI readback Flash device**
- 4.3.18 **SPI read and write Flash register**

> "as shown in the Figure 4-35, the Program function **loads the bitstream configuration information into the SPI device**."

- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>
- PDF：<https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek.pdf>

同手册 §5.4 附 **"Currently supported Flash devices and their matching read/write modes"**（Table 20，第 104 页），并提供 **Set user-defined Flash**（§4.3.25）以添加自定义 Flash 型号。

**厂商教程（固化完整流程，中文）** — 创龙科技 Tronlong：

> Tools → Configuration → 右键 **Scan Outer Flash** 扫描识别 SPI FLASH → 右键 Outer Flash → **Program…** 固化 `.sfc`
> 生成 `.sfc`：Tools → Configuration → **Operations → Convert File**，设置 Factory Name（WINBOND）/ Device Name（W25Q64Q）/ BitStramFile（`.sbit`）/ Output File Name（`.sfc`）

- <https://cloud.tencent.cn/developer/article/2229930>

### 3.2 ✅ 双启动 / MultiBoot / Golden + Application：**官方支持**

《Logos2 Family FPGA Configuration User Guide》(UG040005, V1.3) **§3.7 Multi-boot**（第 67–73 页）有完整章节：

- **3.7.1 Golden Bitstream Initialisation System**
- **3.7.2 Application Bitstream Initialisation System**
- **3.7.3 Without Golden Bitstream**
- **3.7.4 Warmboot**（`IRSTADRR`、同步、总线位宽检测）
- **3.7.5 Watchdog**

原文（§3.7.1）：

> "In this application scenario, the FPGA will first start from the **golden bitstream** and enter user mode. Then, it completes bitstream update of the Flash through **JTAG or user logic**, and users can **jump to the application bitstream** operation step through a **warmboot**."
> "1. Load the golden bitstream from **Flash address 0**. … 4. Load the application bitstream from the Flash address specified by **IRSTCTRLR**. 5. If there is an error while loading the application bitstream, load the golden bitstream from Flash address 0 or **fall back to the previous-version application bitstream**."

**GUI 路径（官方原文）**：

> "Click **[Fabric Configuration > Operations > Convert File > Generate Multi Revision File > Data Stream Type: Multi Boot Data Stream > Insert IRST CMD to Data Stream]**"

失败回退触发条件（§3.7）：不正确 device ID / CRC error / Watchdog timeout / Authentication failure。
**"When using the multi-boot function, it is necessary to enable the watchdog."**

- 官方 PDF：<http://pangomicro.com/en/uploads/69345021_1729131793.pdf>

《Fabric Configuration User Manual》§4 对应内容（更早版本，术语略有不同）：

> "(3) **Multi Boot Data Stream**: multi-boot data stream, **only Logos, Logos2, Titan2 series support**."
> "(4) **Master Auto And Dual Boot Data Stream**. Main self-loading dual boot data flow…"
> "Separately generate main and self-loading dual-boot bitstream function will split the main and self-loading dual-boot bitstream into **`_golden.sfc` and `_app.sfc`**. If generate svf is checked, **`_golden.svf`**…"
> "Multiple boot bit streams are available for **PGL, PG2L series** devices. Similar to dual-booting, the **golden** data volume and **application** bit stream are set first, and the **IRST** instruction can be inserted…"

- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>

### 3.3 ✅ 双 Flash（两片 QSPI，SPI X8）：「双Flash固化」

**官方硬件支持**（UG040005 §2.2 Master SPI）：

> "**FCS2_N** — Output, Multi-function — **Second SPI Flash chip select signal in the x8 mode**, active-low"
> "**D[7:0]** … **D[7:4] is the serial input-output data bus for the second SPI Flash in the x8 mode**"
> "Master SPI supports **1/2/4/8-bit data width modes**"

- <http://pangomicro.com/en/uploads/69345021_1729131793.pdf>（Table 2-x 引脚说明）

**官方软件支持**（Fabric Configuration → Convert File）：

> "If the converted bit stream file is Logos series, you can also select the edge of data sampling and **whether to generate SPI X8 mode**"

- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>（§4.3.21 Convert File）

**厂商教程（PG2L100H / MES2L676-100HP 盘古100Pro+ 双 Flash 固化，最贴合本问题）**，标题即《如何使用双Flash固化FPGA》：

> 开发板 MES2L676-100HP（盘古100Pro+）采用 logos2 系列 FPGA，芯片型号 **PG2L100H-6FBG676**；搭载**两片 W25Q128JVEIQ** Flash。
> 步骤（5）：Convert File 中"将 **'Read Mode is SPI X8'** 选项进行勾选 … 生成需要的 .sfc 文件"。
> 步骤（7）：右键器件 PANGO → **Operate Outer Flash Through FPGA** → 勾选 "SPI X8"，**选择转换得到的两个 .sfc 路径**，BANK 电压 3V3。
> "由于步骤（5）中对 'Read Mode is SPI X8' 进行勾选，会**额外生成两个带 '_1' 和 '_2' 的文件**，在步骤（7）中需要添加的 .sfc 是这两个文件。"

- <https://fpga.eetrend.com/content/2025/100590404.html>

### 3.4 ❌ NEGATIVE / ⚠️ 部分：官方应用笔记 (AN) 编号

**已确认存在的 Pango 应用笔记（AN）**：

| AN 编号 | 标题 | 版本/日期 | URL |
|---|---|---|---|
| **AN020006** | Logos Family FPGAs **SEU** Application Guide（中文：AN020006_Logos 系列 FPGA SEU 应用指南） | — | 被 [UG020005 V2.3](http://www.pangomicro.com/en/uploads/87196503_1711095867.pdf) 引用为 "Related Documentation #3" |
| **AN03009** | Compact 系列 CPLD 器件从 **SPI 接口配置和编程**应用指南 / Compact Series CPLD Device Configuration and Programming Application Guide from SPI Interface | V1.0, 2021.8.24 | <https://archive.org/download/pango-micro/AN03009_Compact%20Series%20CPLD%20Device%20Configuration%20and%20Programming%20Application%20Guide%20from%20SPI%20Interface%202022.05.26.pdf> |
| **AN04001** | Logos2 **SEU** Application Guide | V0.1, 2019.10.15 | <https://archive.org/download/pango-micro/AN04001%20Logos2%20SEU%20Application%20Guide_innek.pdf> |
| **AN04012** | Logos2 **MIPI D-PHY** Application Guide | V1.0, 2021.10.28 | <https://archive.org/download/pango-micro/AN04012%20Logos2%20MIPI%20D-PHY%20Application%20Guide.pdf> |
| **AN04024** | Logos2 series **PCIe DMA** Application Guide | V1.1, 2022.12.14 | <https://archive.org/download/pango-micro/Logos2%20series%20PCIe%20DMA%20Application%20Guide_innek.pdf> |

**❌ 未找到**：**任何**专门讲 "Logos/Logos2 SPI Flash 固化" 或 "双启动/远程升级" 的官方 AN（AN0xxxx）。
- 我穷举了 archive.org 上完整的 `pango-micro` 文档集（<https://archive.org/download/pango-micro>，含全部 AN/UG/DS 文件），以及多轮中文/英文检索。
- 我穷举了本地 23 份官方文档中的 `AN\d{5}` 正则，仅命中 `AN020006 / AN03009 / AN04024`。

**因此，Logos2 / PG2L100H 的「SPI Flash 固化」与「双启动」的官方权威出处不是 AN，而是**：
1. **UG040005**《Logos2 Family FPGA Configuration User Guide》V1.3 → <http://pangomicro.com/en/uploads/69345021_1729131793.pdf>
2. **Fabric Configuration User Manual**（2021.4 Version 3.0）→ <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek.pdf>
3. （对照）**UG020005**《Logos Family FPGAs Configuration》V2.3 → <http://www.pangomicro.com/en/uploads/87196503_1711095867.pdf>
4. （对照）**UG030004 / Compact Family CPLD Configuration** → <http://www.pangomicro.com/en/uploads/10985763_1711095246.pdf>

⚠️ **远程升级**在官方文档中的正确术语是 **Master SPI + Multi-boot + Warmboot + IRSTADRR/IRSTCTRLR**，不是 "remote upgrade" 这个 GUI 菜单名。Fabric Configuration 早期版本里有一项 **"SPI Upgrade Data Stream"**：

> "(2). **SPI Upgrade Data Stream**: SPI (Serial Peripheral Interface) **remote upgrade** data stream can…"

- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>

---

## 4. 命令行 (CLI) / 批处理 / Tcl 接口

✅ **VERIFIED — 存在三层完整命令行接口。**

### 4.1 PDS 主程序 `pds.exe`

官方《Pango Design Suite User Manual》**Chapter 5 Command line run** 明确写"PDS software supports **three command line operation modes**"：

| 模式 | 语法（官方原文示例） |
|---|---|
| 5.1 Project operation mode | `C:\pango\PDS_2021.3\bin\pds.exe -project C:\Users\pango\Desktop\project\project.pds` |
| 5.3 Shell operation mode (1) | `pds.exe -file F:\work\project\pds\Adder\Adder.tcl -work_dir C:\work_dir —project_name test` |
| 5.3 Shell operation mode (2) | `pds.exe -project F:\work\project\pds\Adder\project.pds -run gen_bit_stream` |

`-run` 支持：`compile` / `synthesize` / `dev_map` / `pnr` / `report_timing` / `report_power` / `gen_netlist` / `gen_bit_stream`

**5.2 TCL script running mode** 示例脚本（官方原文）：

```tcl
add_design "E:/add.v"
add_design "E:/assign001.v"
set_arch -family Logos -device PGL50H -speedgrade -6 -package FBG484
synthesize -ads -selected_syn_tool_opt 2 -top_module add
dev_map
pnr
report_timing
gen_bit_stream
```

**5.4 Commands supported by PDS** 示例：

```tcl
add_design "F:/ipcore/rom/inst.idf"
add_constraint -logic -sdc pgdemo.sdc
compile -include_path {C:/Program Files C:/Program Files (x86)}
synthesize —ads
gen_bit_stream -create_bin -startup_sel TCK
```

另：项目界面支持 **[ Generate batch program(.bat) for Windows ]** 与 **[ Generate batch program(.sh) for Linux ]**：

> "Generate a Bat file to quickly open PDS and …"

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek.pdf>
- 文本：<https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（第 1334–1367 行、第 9830–10000 行）

**Chapter 9 "List of common commands"** 收录：`add_constraint`、`add_design`、`add_fic`、`add_simulation`、`add_sources`、`clean_all`、`set_arch`、`compile`、`dev_map`、`gen_bit_stream`、`gen_netlist`、`pnr`、`report_power`、`report_timing`、`compile_simlib`。

### 4.2 Fabric Configuration（下载工具）`cdt_cfg.exe` —— **这就是"编程器的命令行"**

✅ 官方手册 §4.3.22 "Generation and Execution of Tcl Script"：

> "Fabric Configuration also supports starting and executing scripts on the shell side. **When starting on the shell side, the Fabric Configuration interface will not be displayed.** The specific operation method is: switch to the directory where the executable program is located, then start the shell terminal of the operating system, and enter the command **`cdt_cfg.exe —ip target_host_IP —port target_host_port -file Tcl_script_absolute_path`**. For example: `cdt_cfg.exe -ip 127.0.0.1 —port 65420 -file E:\pan\project\sbit\PGL50H_tcl_script.tcl`."

✅ Windows cmd 调用（§4.4.5-2，含 **`%s` 占位符替换**）：

> "**[-file]** directory to be parsed *.tcl"
> "**[-args]** is used to sequentially replace the data of the **%s** placeholder in the tcl file."
> 例：`bin\cdt_cfg.exe -file .\program.tcl`
> 例：`-file test.tcl -args { D:/a.sbit }` → 把 `test.tcl` 中的 `cfg_add_device -file %s` 里的 `%s` 替换成 `D:/a.sbit`

✅ **`--help`**：

> "you can enter the command **`cdt_cfg.exe —help`** to view"

✅ **交互式 Tcl 终端**：

> "Start **'cdt_cfg_shell.exe'**, and execute Tcl commands or tcl files in the terminal mode of Configuration."

### 4.3 Fabric Configuration 的 Tcl 命令集（`cfg_*`）

- 列出全部命令：**`cfg help`** — "lists all currently supported custom Tcl commands"
- 查询单条命令用法：**`cfg_xxx -help`**（官方示例：`cfg_program_user_efuse -help`）
- 从 GUI 操作反查 Tcl：操作界面下方的 Tcl 框会回显对应命令

从官方手册抽取到的命令（`grep -oE "cfg_[a-z_0-9]+"`）：

```
cfg_help                 cfg_connect              cfg_disconnect
cfg_close                cfg_set_tcl_break        cfg_set_delay_time
cfg_set_cable_property   cfg_set_options          cfg_remove_all_devices
cfg_load_dir             cfg_check / cfg_check_ini_check
cfg_add_device           cfg_assign_file          cfg_program
cfg_verify               cfg_readback             cfg_read_device_property
cfg_gen_chain_file       cfg_create_chain_svf     cfg_one_step_create_svf
cfg_svf_to_pef           cfg_execute_svf          cfg_write_all_report_file
cfg_read_device_property cfg_program_user_efuse
cfg_flash_scan_device    cfg_flash_erase          cfg_flash_program
cfg_flash_verify         cfg_flash_readback       cfg_flash_read_register
cfg_flash_write_register cfg_flash_remove_device  cfg_flash_assign_file
cfg_jtag_flash_scan_device  cfg_jtag_flash_erase   cfg_jtag_flash_program
cfg_jtag_flash_verify    cfg_jtag_flash_readback  cfg_jtag_flash_assign_file
cfg_shell
```

官方示例：

```tcl
cfg connect -ip 192.29.103.191 -port 65420
cfg set cable property -index 0 -freq 10Mhz
cfg set delay time -time 3
cfg add device -file D:/bs/counter.sbit
cfg flash assign file -file D:/source/bit/counter_16.sfc
cfg jtag flash assign file -file D:/bs/counter.sfc -device_index …
cfg gen chain file -infile E:/pan/counter.sbit,E:/pan/led.sbit -outfile E:/pan/led5.sbit
cfg program user efuse -value 1010
```

**Cable 频率可选值**：`{15 MHz, 19 MHz, 7.5 MHz, 6 MHz, 5 MHz, 2 MHz, 1 MHz, 500 KHz, 300 KHz, 100 KHz}`

- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek.pdf>（§4.4、§4.5、Figures 4-71~4-75）

### 4.4 Fabric JtagServer `cdt_js.exe`

✅ 《Fabric Debugger User manual》§3.1：

> "The startup method is: switch to the directory where the executable program is located and then start the operating system shell Terminal, enter the command **`cdt_js -port 65420`**. For more parameters, you can enter the command **`cdt_js —help`** view."

（同一 JTAG Server 也被 Fabric Configuration 用 `cfg connect -ip … -port 65420` 连接；官方 Release Notes 2022.2 提到 "Configure和Debugger组件支持链接 jtagserver 失败后重新链接的功能，初次链接后 30 秒内每隔一秒会尝试重复链接"）

- <https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1.pdf>

### 4.5 Fabric Debugger（在线逻辑分析仪）的 Tcl

✅ 《Fabric Debugger User manual》**Chapter 6 TCL COMMANDS**；控制台提示符为 `Input tcl command here.`，命令前缀 `dbg_`：

```
dbg_help          dbg_scan_chain     dbg_import_fic    dbg_save_project
dbg_get_buses     dbg_reverse_bus    dbg_set_bus_radix dbg_set_capture
dbg_set_condition dbg_set_storage    dbg_waveform_zoom dbg_hsst_update
dbg_disconnect
```

- <https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1.pdf>

### 4.6 ⚠️ 关于 `-h`

❌ 官方文档中**没有**把 `-h` 写作短选项。文中的写法是 **`cdt_cfg.exe --help`**（双横线）与 **`cfg_xxx -help`**（单横线 + 全词）。`-h` 是否被 getopt 接受 ⚠️ 未验证。

---

## 5. PDS 套件内的全部工具清单

### 5.1 ✅ 官方权威清单 ——《Pango Design Suite User Manual》Chapter 4 "Related Plugins" 目录

来源：<https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek.pdf>（Table of Contents 第 3–4 页 + §4 正文第 156–158 页）
文本：<https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>

| # | 官方工具名 | 对应 User Guide | 我的说明 |
|---|---|---|---|
| 4.1 | **ADS** | ADS Synthesis User Guide / ADS Language Support Reference Manual | Pango 自研综合器 |
| 4.2 | **Synplify Pro** | `syn/doc` 下的 fpga_* reference/user guide | Synopsys OEM 综合器 |
| 4.3 | **User Constraint Editor (UCE)** | User Constraint Editor User Guide | 时序+逻辑约束编辑器 |
| 4.4 | **IP Compiler** | IP Compiler User Guide | IP 核生成/配置 |
| 4.5 | **Physical Constraint Editor (PCE)** | Physical Constraint Editor User Guide | Post-Map 物理约束 |
| 4.6 | **Design Editor (DE)** | Design Editor User Guide | 查看/手工 PnR 结果 |
| 4.7 | **Fabric Inserter** | Fabric Inserter User Guide | 自动插入 DebugCore（在线逻辑分析仪探针） |
| 4.8 | **Fabric Debugger** | Fabric Debugger User Guide | **在线逻辑分析仪**（波形/Listing） |
| 4.9 | **Fabric Configuration** | Fabric Configuration User Guide | **下载/固化工具（Windows 编程器）** |
| 4.10 | **Fabric JtagServer** | Fabric JtagServer User Guide | JTAG 服务器 |
| 4.11 | **Pango Power Calculator** | Pango Power Calculator User Guide | 功耗分析 |
| 4.12 | **Pango Power Planner** | Pango Power Planner User Guide | 功耗预估 |
| 4.13 | **Timing Analyzer** | Timing Analyzer User Guide | 静态时序分析 STA |
| 4.14 | **Route Constraint Editor** | Route Constraint Editor User Guide | 布线约束 |
| 4.15 | **Pango SSN Estimator** | Pango SSN Estimator User Guide | 同步开关噪声预估 |
| 4.16 | **Pango SSN Analyzer** | Pango SSN Analyzer User Guide | 同步开关噪声分析 |
| 4.17 | **Simulation** | Simulation User Guide | 仿真（ModelSim 联仿） |
| 4.18 | **View RTL Schematic** | — | RTL 原理图查看器 |
| 4.19 | **View Technology Schematic** | — | 工艺映射后原理图查看器 |

### 5.2 ✅ 官方 Tools 菜单条目（PDS 主界面）

《PDS User Manual》§2.5 原文：

> "Tools menu include **User Constraint Editor (Timing and Logic)**, **Physical Constraint Editor (Post-Map)**, **Route Constraint Editor**, **Design Editor**, **Power Calculator**, **Power Planner**, **Timing Analyzer**, **Inserter**, **Debugger**, **Configuration**, **IP Compiler**, **Synplify Pro**, **Compile Simulation Libraries**, **Schematic Viewer (View RTL Schematic, View Technology schematic)**."
> 另含 **[ Language Templates ]**：常用模板。

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>

### 5.3 ✅ 官方流程（Process）步骤

> "Pango Design Suite software mainly includes seven steps"
> Compile → Synthesize → Device Map → Place & Route → Report Timing → Report Power → Generate Netlist → **Generate Bitstream**

（另有局部动态重配置 Local Dynamic Reconfiguration 章节 §7、Generate Netlist §3.7、Design Editor §3.8、Report Power §3.6）

### 5.4 ✅ 中文厂商手册使用的工具名（MES50HP《PDS快速使用手册》，盘古/紫光官方配套）

章节：新建工程 / Compile / Synthesize / Device Map / 添加约束 / Place&Route / Generate Bitstream / **下载位流文件** / 复用管脚设置 / Modelsim 与 PDS 联合仿真 / **Debugger**

> "点击 Tools 选择 **Configuration** 或者点击工具栏图标 Configuration"
> "点击 **Debugger** 图标，启动 **Fabric Debugger**"
> "**Fabric Inserter** 软件主要功能是把 **DebugCore** 自动插入用户的设计网表中生成新的设计网表"
> "synthesize tool 中可以选择综合工具为 **Synplify Pro 或 ADS**"

- <https://bbs.elecfans.com/m/jishu_2362529_1_1.html>

### 5.5 逐项验证/反驳（用户给出的候选名）

| 候选名 | 判定 | 依据 |
|---|---|---|
| Pango Synplify | ⚠️ 名称不准确 | 官方名是 **Synplify Pro**（Synopsys 产品，PDS 以 OEM 方式集成）。无 "Pango Synplify" 这一叫法 |
| ADS (synthesis) | ✅ **存在** | §4.1 ADS；《ADS Synthesis User Guide 2.3》 <https://archive.org/download/pango-micro/ADS_Synthesis_User_Guide_2.3_innek.pdf> |
| Pango Place & Route / PAR | ⚠️ 部分 | 流程步骤官方名是 **Place & Route**（`pnr` 命令）；**没有**独立名为 "Pango PAR" 的 GUI 工具 |
| Pango BitGen (bitstream generation) | ❌ 名称不存在 | 官方名是流程步骤 **Generate Bitstream**（Tcl 命令 `gen_bit_stream`）。无 "BitGen" 工具 |
| Pango Timing Analyzer / STA | ✅ **存在** | §4.13 **Timing Analyzer** |
| Pango IP Compiler / IPCore Generator | ✅ **存在** | §4.4 **IP Compiler**；另有 [ IP Compiler ] 菜单项 |
| Pango Debugger / 在线逻辑分析仪 | ✅ **存在** | §4.8 **Fabric Debugger**（+ §4.7 **Fabric Inserter** 负责插核）。<https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1.pdf> |
| Pango Programmer | ❌ **不存在** | 见 §1.2；正确名 **Fabric Configuration** |
| Pango Schematic/HDL Editor | ⚠️ 部分 | 有 **Design Editor**（DE，查看/手工 PnR）+ **Schematic Viewer**（View RTL/Technology Schematic）+ 内置 **Built-in Text Editor**；无 "Pango HDL Editor" 这一名 |
| Pango Constraints Editor | ⚠️ 名称不准确 | 实为三个独立工具：**User Constraint Editor (UCE)**、**Physical Constraint Editor (PCE)**、**Route Constraint Editor (RCE)** |
| Pango Power Analyzer | ⚠️ 名称不准确 | 实为 **Pango Power Calculator**（分析）+ **Pango Power Planner**（预估），菜单里叫 Power Calculator / Power Planner |
| Pango Simulation (Modelsim?) | ✅ **存在** | §4.17 **Simulation**；通过 **Tools → Compile Simulation Libraries** 生成 `pango_sim_libraries`，与 **ModelSim 10.1c**（厂商教程版本）联仿。<https://www.eefocus.com/forum/archiver/tid-200492.html> |
| Pango File Editor | ❌ 名称不存在 | 实为内置 **Built-in Text Editor**（Preferences 中配置），以及外部编辑器路径设置（Integrated Tools） |

### 5.6 ✅ 官方文档全套工具手册（archive.org 镜像，均为一手 PDF）

| 文档 | URL |
|---|---|
| Pango Design Suite User Manual (2021.4 Ver 3.1) | <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek.pdf> |
| Fabric Configuration User Manual (2021.4 Ver 3.0) | <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek.pdf> |
| Fabric Debugger User Manual V1.1 | <https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1.pdf> |
| Fabric Inserter User Guide | <https://archive.org/download/pango-micro/Fabric_Inserter_User_Guide_innek.pdf> |
| ADS Synthesis User Guide 2.3 | <https://archive.org/download/pango-micro/ADS_Synthesis_User_Guide_2.3_innek.pdf> |
| ADS Language Support Reference Manual | <https://archive.org/download/pango-micro/ADS_Language_Support_Reference_Manual_innek.pdf> |
| IP Compiler User Guide | <https://archive.org/download/pango-micro/IP_Compiler_User_Guide_innek.pdf> |
| Design Editor User Guide | <https://archive.org/download/pango-micro/Design_Editor_User_Guide_innek.pdf> |
| Physical Constraint Editor User Guide | <https://archive.org/download/pango-micro/Physical_Constraint_Editor_User_Guide_innek.pdf> |
| Route Constraint Editor User Guide 2.0 | <https://archive.org/download/pango-micro/Route_Constraint_Editor_User_Guide%202.0_innek.pdf> |
| Pango Power Calculator User Guide | <https://archive.org/download/pango-micro/Pango_Power_Calculator_User_Guide_innek.pdf> |
| Pango Power Planner User Guide | <https://archive.org/download/pango-micro/Pango_Power_Planner_User_Guide_innek.pdf> |
| Simulation User Guide | <https://archive.org/download/pango-micro/Simulation_User_Guide_innek.pdf> |
| Logos2 Family FPGA Configuration User Guide (UG040005 V1.3) | <http://pangomicro.com/en/uploads/69345021_1729131793.pdf> |
| Logos Family FPGAs Configuration (UG020005 V2.3) | <http://www.pangomicro.com/en/uploads/87196503_1711095867.pdf> |
| Compact Family CPLD Configuration | <http://www.pangomicro.com/en/uploads/10985763_1711095246.pdf> |
| Release Notes PDS 2022.2 (from installer) | <https://archive.org/download/pango-micro/PDS_2022.2-win64.zip> → `Release_Notes.pdf` |
| 完整文档目录列表 | <https://archive.org/download/pango-micro> |

⚠️ **注意**：archive.org 上这批 PDF 带有 `innek.ru` 水印（俄语经销商镜像），但**文件内容本身是紫光同创官方发布的原始 PDF**（页眉/页脚含官方文档号如 UG040005、DS04001、AN04024，以及 "Shenzhen Pango Microsystems Co., Ltd." 版权页）。官网直链的 UG040005/UG020005 可交叉验证内容一致。

---

## 6. PDS 的综合引擎：ADS 与 Synplify Pro

✅ **VERIFIED — 两者都有。ADS 是 Pango 自研且始终存在；Synplify Pro 只在特定发行版中提供。**

**官方原文（PDS User Manual §2.2 "Select Synthesis Tool"）**：

> "The **PDS with Synplify Pro** tool can be configured with **Synplify Pro and ADS**."
> "**PDS without Synplify Pro** tool **only has ADS** as a synthesis tool."
> "Click **Integrated Tools** to edit the path of **Synplify Pro** (only the PDS with Synplify Pro tool has this setting item)"
> "[ Synplify Pro ] : Synplify Pro software (**only PDS with Synplify Pro tool has this item**)"

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（第 1022–1055 行、第 1488 行、第 1789 行）

**PDS 2022.2 官方 Release Notes**：

> "PDS_2022.2 配套的 **OEM 版本为 OEMS-2021.09P-SP1**，相较于 PDS_2022.1 配套的 OEM 版本 OEMS-2021.09P"
> 常见问题条目：`E:Flow-0009:Call Synplify Pro failed, state:0, exitcode:-1(UNKNOWN)`

- <https://archive.org/download/pango-micro/PDS_2022.2-win64.zip> → `Release_Notes.pdf`

**官方下载页的"综合工具"列**（每种发行版都标注综合工具）——例如：

| 软件名称 | 操作系统 | **综合工具** | 大小 | 更新日期 |
|---|---|---|---|---|
| PDS_2022.2-SP6.7.1-ads-win64 | Windows7-64 | **ADS** | 1384.33M | 2025-06-19 |
| **PDS_2022.2-SP6.4-Patch2-ads-win64** | Windows7-64 | **ADS** | 1372.02M | 2024-06-03 |
| **PDS_2022.2-SP6.4-Patch1-ads-win64** | Windows7-64 | **ADS** | 1371.74M | 2024-03-22 |
| PDS_2022.2-SP4.2-ads-win64 | Windows7-64 | ADS | 1353.03M | 2024-01-10 |
| PDS_2022.2-SP1.2-ads-win64 | Windows7-64 | ADS | 1330.06M | 2024-01-10 |

- <https://www.pangomicro.com/resources/software/pds/>

⚠️ **重要**：官方当前列出的所有 PDS_2022.2-SPx 包**均标注 "综合工具 = ADS"**，即这些包**不带 Synplify Pro**。带 Synplify Pro 的版本是另一条产品线（历史上的 PDS with Synplify Pro / OEM 版）。**未见**"Pango ADS 是 Synplify 的封装"这类说法 —— ADS 是紫光同创**自主研发**的综合引擎（官方 PDS 产品页："拥有**创新的算法**，具备强大的综合与布局布线能力"）。

- <https://www.pangomicro.com/product/pds/>

**ARCHITECTURE 备注**：综合工具在**建工程时选定**（`Synthesis Tool: Synplify Pro / ADS`），在 Tcl 中由 `synthesize -ads` 或 `synthesize -selected_syn_tool_opt` 控制；`set_arch` 命令设置器件。ADS 需要前置 **Compile** 步骤（"在选择使用 ADS 综合工具时，并按照上文添加综合前 .V 文件，才会有该步骤"）。

- <https://bbs.elecfans.com/m/jishu_2362529_1_1.html>

---

## 7. 分发渠道与 License 机制

### 7.1 ✅ 谁分发下载与 License

| 项目 | 说明 | URL |
|---|---|---|
| 官方下载站 | 紫光同创官网「资源与技术 → 软件与license → PDS软件」。**需注册账号登录后才能下载** | <https://www.pangomicro.com/resources/software/pds/> |
| PDS Lite（免费） | <https://www.pangomicro.com/resources/software/pdslite/> | 见下 |
| License 申请 | 同页 "申请 License" 表单，**NODE-LOCKED** 类型，需填 MAC 地址 | <https://www.pangomicro.com/resources/software/pds/#sq> |
| 官方历史 License 页 | `http://www.pangomicro.com/support/License/index.html`（安装手册与社区帖子引用） | [安装手册 V1.1](https://archive.org/download/pango-micro/PDS_2022.2-win64.zip) |
| 经销商/第三方镜像 | ALINX、创龙 Tronlong、小眼睛 FPGA、meyesemi 等分发开发板配套的 PDS 与示例 | <https://www.alinx.com/detail/649>、<https://cloud.tencent.cn/developer/article/2229930> |
| 联系邮箱 | `marketing@pangomicro.com` | <https://www.pangomicro.com/resources/software/pds/> |

**PDS Lite**（免费版，无需 License，试用期 3 年）：

> "支持 **Logos 系列 PGL50H 及以下规模**所有器件"
> "支持 **Compa 系列 PGC10KD 及以下规模**所有器件"
> "登录官网即可免费下载软件，**无需 License 授权，试用期为 3 年**"

- <https://www.pangomicro.com/resources/software/pdslite/>

❌ **关键否定**：**PDS Lite 不支持 PG2L100H**（PGL50H 及以下）→ 做 PG2L100H 必须用完整版 PDS + License。

### 7.2 ✅ License 应用方法（官方安装手册 V1.1 原文）

**两类 License**：

> "License 包括 **Pango Design Suite License** 及第三方组件 **OEM License**。"

**（一）PDS License** — 环境变量 **`PANGO_LICENSE_FILE`**

> "1. 单机版 PDS License 的配置：若 license 文件（如 `pds_node-locked.lic`）路径为 `E:\license\pds_node-locked.lic`，直接设置环境变量：变量名：**`PANGO_LICENSE_FILE`**，变量值：`E:\license\pds_node-locked.lic` 即可正常使用 PDS 套件。"
> "2) 客户端连接服务器版 License … 设置环境变量：变量名：`PANGO_LICENSE_FILE`，变量值：**`27004@192.29.103.63`**"

- 服务器版 License Server 集成在安装包内，路径 **`.\bin\PCL`**，`SERVER hostname <MAC> 27000` + `VENDOR PANGO`
- LicenseServer 版本对应：**PDS 2017.1 及 2020.2 → v11；PDS 2020.3 及之后 → v11.17**

**（二）OEM License（= Synopsys，即 Synplify Pro）** — 环境变量 **`SNPSLMD_LICENSE_FILE`**

> "1. 单机版 OEM License 的配置：假定 license 文件（如 `oem_node-locked.txt`）路径：`E:\license\oem_node-locked.txt`，设置环境变量：**`SNPSLMD_LICENSE_FILE=E:\license\oem_node-locked.txt`** 即可。"
> 服务器版路径 **`.\syn\SCL`**，`VENDOR snpslmd` + `snpslmd.exe`
> OEM 版本对应：**2019.03P 及后续版本 → LicenseServer 2018.06_OEM，且 License 生成日期须在 2018.12.10 之后**

**（三）GUI 内设置**（与系统环境变量等效）— PDS User Manual §2.4：

> "Among them, **PANGO LICENSE FILE** is used to set PDS, and **SNPSLMD LICENSE FILE** is used to set Synplify license (only PDS configured with Synplify Pro tool has this setting item). **These two settings have the same effect as those set in the system environment variables.**"
> （Preferences 对话框 → License 页，Figure 2-20 License setting）
> "Every time you start the software, if the software license is about to expire (less than or equal to 30 days), it will prompt the license expiration time."

- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>

**（四）License 未配置的报错与处理**（安装手册第七章常见问题）：

> "（二）PDS License 没有配置 → 在环境变量中添加变量名：`PANGO_LICENSE_FILE`，变量值：PDS License 文件所在位置（比如 `27000@192.29.200.21`）"
> "（三）OEM License 没有配置 → …变量名：`SNPSLMD_LICENSE_FILE`"
> "（四）Windows OEM LicenseServer 无法启动：Windows 机器上缺少证书或证书已过期 … 需运行 **`.\syn\SCL\bin\whatscl --check-cert`** …（VeriSign Universal Root Certification Authority / UTN-USERFirst-Object），证书也可从 **`.\syn\SCL\certs`** 获取"

- 出处同上（安装包内 `Pango_Design_Suite_Windows_Install_Guide.pdf`，<https://archive.org/download/pango-micro/PDS_2022.2-win64.zip>）

### 7.3 ⚠️ 关于 "generic / bundled License + TAP-Windows 虚拟网卡 MAC 匹配"

❌ **这不是官方机制** — 官方安装手册、PDS 手册、官网**均无** TAP-Windows / 虚拟网卡 / 通用 License 的记载。这是**社区流传的非官方"共享 License"做法**。

社区帖（芯路恒电子技术论坛，2023-06-21）原文步骤：

> "1. 下载 **tap-windows** 软件并安装
> 2. 安装完毕之后在网络适配器界面可以看到一个 **TAP-Windows Adapter V9** 的虚拟以太网
> 3. 双击它，依次点击'配置'，切换到'高级'，然后**修改 MAC 地址为 `00e2698e2618`**，并点击'确定'
> 4. 新建一个用户变量，名为 **`PANGO_LICENSE_FILE`**，变量值为 `D:\ToolsSoftware\pango\PDS-D85ED35E0B82.lic`
> 本方法只适用于个人学习，如果是公司使用建议去紫光官网申请 License"

- <https://fpga.cn/archiver/?tid-29402.html>
- 同帖镜像：<https://www.corecourse.cn/forum.php?mod=viewthread&tid=29402>

⚠️ **重要时效性警告** — 同帖 2023-10-09 回复：

> "**最新版软件把 License 机制改了，之前的 lic 似乎都不能用了**，楼主有最新版本的么？"

即：这类 MAC 绑定的"通用 License"对 **PDS 2022.2-SP6.x 等新版本可能已失效**。此点 ⚠️ 未经官方证实，仅为社区反馈。

`PANGO_LICENSE_FILE` 与 `NODE-LOCKED` 的对应关系也在第三方文档中出现（变量值形如 `D:\pango\license\pds_node-locked`）：

- <https://www.meyesemi.com/upload/202506161417127.pdf>（⚠️ 该 URL 本次抓取失败，仅由搜索结果摘要佐证）

### 7.4 ✅ 其他安装相关（官方安装手册）

- 支持操作系统：**Windows 7 64-bit 及以上**（下载页 "Windows7-64"）；亦有 **CentOS 7.3 x64** 版本
- 安装器会自动安装：**vcredist_VS2017.exe**（VC++ 运行库）、**USB Cable Driver**（USB 下载器驱动）、**Parallel Port Driver**（并口驱动，可选）
- 常见问题：安装 USB Cable 驱动需**管理员权限**（"请求的操作需要提升" → "以管理员身份运行"）
- 卸载：程序菜单中的 **Uninstall** 快捷方式
- Pango Assistant：缓存于 `C:\Users\<user>\AppData\Local\pango\Assistant`（若内容不显示需清理缓存）

- 出处同上：安装包内 `Pango_Design_Suite_Windows_Install_Guide.pdf`，<https://archive.org/download/pango-micro/PDS_2022.2-win64.zip>
- 亦可参见 ALINX 的 PDS 2020.3 安装教程（同样提到 vcredist_VS2017 / USB 驱动 / 并口驱动 / `PANGO_LICENSE_FILE`）：<https://www.eefocus.com/forum/archiver/tid-200492.html>

### 7.5 下载硬件（Cable）

- 官方支持：**Pango USB Cable I / Pango USB Cable II / Pango Parallel Cable I**（Fabric Configuration User Manual §1 特性列表）
- 创龙 **TL-PGMCable 下载器**：适配 Titan-2 / Logos-2 / Logos，"调试软件：**Pango Design Suite(PDS)**" → <https://www.tronlong.com/productinfo261.html>
- 驱动的 Device Manager 中会显示为 Cable 设备 → <https://cloud.tencent.cn/developer/article/2229930>

---

## 8. 明确的负面结果汇总 ❌

1. **不存在**名为 "Pango Programmer" 的官方工具；**不存在** `PangoProgrammer.exe`、`programmer.exe`。
2. **不存在** `programmer\bin\` 目录的文档记载；下载工具在 `<install>\bin\cdt_cfg.exe`。
3. **不存在** `.fs` 与 `.bit` 这两类 Pango 位流文件（`.fs` 属 Gowin，`.bit` 属 Xilinx —— ⚠️ 该归属未在本次抓取中取证）。
4. **不存在**名为 "Pango BitGen"、"Pango PAR"、"Pango File Editor"、"Pango HDL Editor" 的独立工具。
5. **未找到**任何针对 Logos/Logos2 的 **SPI Flash 固化** 或 **双启动/远程升级** 官方应用笔记 (AN)。
6. **PDS Lite 不支持 PG2L100H**（上限 PGL50H）。
7. **PDS 2022.2-SP6.x 全系标注综合工具为 ADS**，即不含 Synplify Pro。
8. 官方文档中**没有** `-h` 短选项，只有 `--help`（cdt_cfg.exe）和 `-help`（cfg_xxx）。
9. **TAP-Windows / 虚拟网卡 MAC 匹配不是官方 License 机制**，且社区反馈在新版 PDS 上已失效。

---

## 9. ⚠️ 未完成 / 不确定事项（建议后续验证）

1. **PDS 2022.2 安装后的完整目录树**未取得 —— `Setup.exe` 是 1.9 GB 的 NSIS 包，archive.org 带宽不足以完整下载。因此 `C:\pango\PDS_2022.2\` 还是 `C:\pango\PDS_2022.2-SP6.4\` 这一层 ⚠️ 未一手确认（`\bin\` 层已确认）。
2. **PDS 2022.2-SP6.4 的官方 Release Notes 全文**未取得（只取得 2022.2 基版 Release Notes 与 2023.2-SP3 的微特尔镜像）。2023.2 的 Release Notes 可从 <https://archive.org/download/pango-micro/PDS_2023.2_SP1Release_Notes_microterra.pdf> 与 <https://archive.org/download/pango-micro/Release_Notes_2023_2_SP3%20(microterra).pdf> 取得。
3. **官方 "PDS 快速入门 / Quick Start" PDF** 未在 pangomicro.com 上找到可公开直链的 PDF；Pango 官网的技术文档区（application center）在本次抓取中未暴露文档索引页。PDS User Manual 第 1.2 节 "MORE HELP" 提到存在《Pango Design Suite Quick Start Tutorial》，但未给出 URL：
   > "Pango Design Suite User Guide / Pango Design Suite Quick Start Tutorial"
   > <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（第 647–648 行）
4. **`cfg help` 输出的完整命令清单**未能逐条抄录（手册中 Figure 4-71 是截图，OCR 未还原）。
5. `.bin` 能否被 Fabric Configuration 直接下载到 FPGA —— 官方工具手册中 0 次提及 `.bin`，倾向 ❌，但未获明确否定语句。

---

## 10. 参考 URL 汇总（Raw URLs）

**紫光同创官网**
```
https://www.pangomicro.com/product/pds/
https://www.pangomicro.com/resources/software/pds/
https://www.pangomicro.com/resources/software/pdslite/
https://www.pangomicro.com/resources/software/pds/#sq
https://www.pangomicro.com/map/
https://www.pangomicro.com/en/
```

**官方 PDF（官网直链）**
```
http://pangomicro.com/en/uploads/69345021_1729131793.pdf          # Logos2 Family FPGA Configuration User Guide, UG040005 V1.3
http://www.pangomicro.com/en/uploads/87196503_1711095867.pdf      # Logos Family FPGAs Configuration, UG020005 V2.3
http://www.pangomicro.com/en/uploads/10985763_1711095246.pdf      # Compact Family CPLD Configuration
```

**官方 PDF（archive.org 镜像，含紫光官方全部文档集）**
```
https://archive.org/download/pango-micro
https://archive.org/download/pango-micro/PDS_2022.2-win64.zip
https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1.pdf
https://archive.org/download/pango-micro/Fabric_Inserter_User_Guide_innek.pdf
https://archive.org/download/pango-micro/ADS_Synthesis_User_Guide_2.3_innek.pdf
https://archive.org/download/pango-micro/ADS_Language_Support_Reference_Manual_innek.pdf
https://archive.org/download/pango-micro/IP_Compiler_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Design_Editor_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Physical_Constraint_Editor_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Route_Constraint_Editor_User_Guide%202.0_innek.pdf
https://archive.org/download/pango-micro/Pango_Power_Calculator_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Pango_Power_Planner_User_Guide_innek.pdf
https://archive.org/download/pango-micro/Simulation_User_Guide_innek.pdf
https://archive.org/download/pango-micro/AN03009_Compact%20Series%20CPLD%20Device%20Configuration%20and%20Programming%20Application%20Guide%20from%20SPI%20Interface%202022.05.26.pdf
https://archive.org/download/pango-micro/AN04001%20Logos2%20SEU%20Application%20Guide_innek.pdf
https://archive.org/download/pango-micro/AN04012%20Logos2%20MIPI%20D-PHY%20Application%20Guide.pdf
https://archive.org/download/pango-micro/Logos2%20series%20PCIe%20DMA%20Application%20Guide_innek.pdf
https://archive.org/download/pango-micro/Release_Notes_PDS_2022.2-rc3_innek.pdf
https://archive.org/download/pango-micro/PDS_2022.2_SP1.2_ads_Release_Notes_innek.pdf
https://archive.org/download/pango-micro/PDS_2023.2_SP1Release_Notes_microterra.pdf
https://archive.org/download/pango-micro/Release_Notes_2023_2_SP3%20(microterra).pdf
https://archive.org/download/pango-micro/DS04001_Logos2%20Family%20FPGA%20Device%20Data%20Sheet.pdf
https://archive.org/download/pango-micro/UG040012_Logos2%20Board%20Hardware%20Design%20Guide%20V1.3_innek.pdf
```

**厂商 / 社区教程**
```
https://cloud.tencent.cn/developer/article/2229930        # 创龙：PDS FPGA程序加载固化（cdt_cfg.exe 完整路径 + 固化流程）
https://www.cnblogs.com/Tronlong818/p/17167091.html       # 同上镜像
https://fpga.eetrend.com/content/2025/100590404.html      # 《如何使用双Flash固化FPGA》PG2L100H / MES2L676-100HP / SPI X8
https://www.eefocus.com/forum/archiver/tid-200492.html    # ALINX：PDS 2020.3 安装 + License + ModelSim 联仿
https://bbs.elecfans.com/m/jishu_2362529_1_1.html         # MES50HP《PDS快速使用手册》（工具名中文对照）
https://bbs.elecfans.com/jishu_2362147_1_1.html           # 同文另一帖
https://fpga.cn/archiver/?tid-29402.html                  # TAP-Windows 虚拟网卡 MAC 00e2698e2618 + PANGO_LICENSE_FILE
https://www.corecourse.cn/forum.php?mod=viewthread&tid=29402
https://www.alinx.com/detail/649                          # ALINX Logos2 PG2L100H 开发板
https://www.tronlong.com/productinfo261.html              # 创龙 TL-PGMCable 下载器
http://openedv.com/thread-352508-1-18.html                # ⚠️ 不可靠："Pango Programmer" 的唯一出处
https://wenku.csdn.net/column/nj2wafw1969                 # ⚠️ 不可靠：CSDN AI 生成内容
```

---

## 10.5 ⚠️ 关于 OCR 下划线归一化的说明（引用精度）

archive.org 上的官方英文手册是**扫描件 OCR** 产物，OCR 会把下划线 `_` 渲染为空格或 `-`。因此：

- `cdt_cfg.exe` 在 Fabric Configuration 手册正文里被 OCR 成 **`cdt cfg.exe`**；但同一手册的 **Figure 4-75 标题**保留了正确的 **`cdt_cfg.exe`**（`grep -n 'cdt_cfg.exe'` → 第 208/1572/1790 行）。**真实文件名是 `cdt_cfg.exe`** ✅。
- `cdt_cfg_shell.exe` 被 OCR 成 **`cdt ce shell.exe`**（第 4625 行）和 **`cdt cfg shell.exe`**（第 5841 行）。⚠️ 真实文件名**推断**为 `cdt_cfg_shell.exe`（按 `cdt_cfg` 前缀规律），**未获精确印证**。
- `cdt_js`（JtagServer）被 OCR 成 **`cdt js`**（Fabric Debugger 手册第 431 行）。⚠️ 真实文件名可能是 `cdt_js.exe` 或 `cdt_js`，`.exe` 后缀为**推断**。
- Tcl 命令同理：手册正文写 `cfg program user efuse`，实际命令是 **`cfg_program_user_efuse`**（`-help` 输出截图保留了正确的下划线形式）。

凡本报告中出现的下划线形式（`cdt_cfg.exe`、`cfg_flash_program` 等），均已按上下文与同文档其他位置交叉校正；上面标 ⚠️ 的三项是**仅有单一 OCR 形态、无交叉印证**的项。

---

## 11. 复现方法（本地工件）

本报告的全部一手抽取工作保存在工作区：

```
research/pango-docs/          # 23 份官方 PDF 的全文抽取（archive.org djvu.txt）
  Pango_Design_Suite_User_Guide_innek_djvu.txt
  Fabric_Configuration_User_Guide_innek_djvu.txt
  logos2_config.clean.txt     # 官方 UG040005 重新抽取 + 清洗（比 djvu OCR 更完整）
  logos_config.clean.txt      # 官方 UG020005 同上
research/extract/
  pdftext.py / pdftext2.py    # 纯 stdlib PDF 文本抽取器（pdftext2 支持 CID/ToUnicode 中文）
  Pango_Design_Suite_Windows_Install_Guide.pdf   # ← 从官方安装包内直接解包（一手）
  Release_Notes.pdf                              # ← 从官方安装包内直接解包（一手）
  ig.flat.txt                 # 安装手册全文（已扁平化，可 grep）
  rn.flat.txt                 # PDS 2022.2 Release Notes 全文
  zip_tail.bin / setup_head.raw                  # ZIP 中央目录 / NSIS 头部证据
```

关键复现命令（workspace-write 允许范围内）：

```bash
# 1) 读取官方安装包的 ZIP 中央目录（证明包内只有 3 个文件）
curl -s -r 1883142309-1883146308 \
  https://ia600708.us.archive.org/27/items/pango-micro/PDS_2022.2-win64.zip -o zip_tail.bin
# 2) 解包官方安装手册 PDF（offset 74, deflate）
curl -s -r 74-3866941 \
  https://ia600708.us.archive.org/27/items/pango-micro/PDS_2022.2-win64.zip -o ig.deflate
# 3) CID/ToUnicode 中文抽取
python3 research/extract/pdftext2.py Pango_Design_Suite_Windows_Install_Guide.pdf ig.txt
```
