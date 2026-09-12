# 开源 RISC-V / SoC 项目调研：紫光同创 Pango FPGA 与盘古100Pro+（PG2L100H）

> 调研方法：GitHub REST API（search + repos，未认证，遇到限流后改用 `raw.githubusercontent.com` + GitHub HTML 内嵌 JSON + `commits/<branch>.atom` 公共 Atom feed）、Gitee REST API v5、厂商官网、`curl` 直取。
> Star 数取自 GitHub 仓库页内嵌的 `stargazerCount` 字段（**不是** API，可能略有滞后）；凡未能读到的一律标注"未读到"，不含任何推测值。
> 调研时间点：仓库 `pushed_at` / commit 日期按抓取时原样报告（本环境观察到的"当前时间"约为 2026 年 9 月）。

---

## 0. 结论速览（TL;DR）

1. **PG2L100H 上"真正的 RISC-V 软核 SoC"开源项目，全 GitHub 只有一个**：[`hhhhhdaliyuan/FPGA-Sparrow-RISC-V`](https://github.com/hhhhdaliyuan/FPGA-Sparrow-RISC-V)，用 **SparrowRV（小麻雀）RV32IMZicsr**，目标板正是**盘古100Pro+ / PG2L100H-6FB676**。但它**没有任何 LICENSE 文件**。
2. **没有任何一个有宽松许可证（MIT/Apache/木兰）的 PG2L100H + RISC-V 软核项目**。有宽松许可证的 PG2L100H 项目全是"纯 RTL / 无 CPU"（图像、PCIe、远程实验箱）。
3. 你点名的 4 个仓库里，**只有 1 个真正含 RISC-V 核且非 PG2L100H**（`MongooseOrion/wujian100_open_PANGO`，PGL50H）；`whu-gyn-2006/fpga-defect-sorting-system` 虽是盘古100pro 但**完全不含 CPU 核**；`chili-chips-ba/tango-with-pango` 是 PGL25G 沙盒且 README 未提 CPU；`kechen666/...` 是 PGL22G + TinyRISC-V。
4. **架构上与你项目最接近的"同类竞品"是 [`yanxun-SHARK/FPGA_running_time`](https://github.com/yanxun-SHARK/FPGA_running_time)**：自研 RV32IM 五级核 + I$/D$ + BPU + AXI4 64bit 2M×3S + ACC1 加速器，目标器件明确写 **PG2L50H / PG2L100H**。但仓库只放了 C 线（运行时/算法），CPU RTL 不在里面，且**"仅限非商业用途"**。
5. **Pango 官方 PDS 没有可证实的 RISC-V 软核 IP**。Pango 官网 IP 库页面（`/resources/ip/{Memory,Interface,Communication,Algorithm,Embedded,Tool}/`）无论访问哪个类别 URL，HTML 里都只渲染出 5 个**存储器类** IP，且全站这些页面**找不到一处 "RISC-V" 字符串**。唯一的"官方级" RISC-V 材料是 Pango 官网转载的一篇 ICTA 2022 论文（PG2L100H + **VexRiscv** + CNN 加速器），**是论文，不是随 PDS 发布的 IP**。
6. **对你最直接可复用的两块"知识资产"**（都不是 RISC-V 核）：
   - `MongooseOrion/wujian100_open_PANGO` 的 README 记录了 **PDS 移植踩坑**：PDS 会**忽略设计文件子目录中的文件**（头文件要么同级、要么写相对路径 `./param/xxx_params.v`）；以及 `Place-0084 GLOBAL_CLOCK` 的解法（在 `.fdc` 里对整条网络加 `define_attribute {n:...} {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}`）。
   - [`meyewes/meyesemi_docs`](https://github.com/meyewes/meyesemi_docs) —— **板卡厂商小眼睛科技自己的资料站源码**，含 Pangu100_pro 系列 PDS 安装教程 + LED 例程（很薄，但属于"官方口径"）。

---

## 1. 目标板卡事实核对（很重要，先对齐）

| 项目 | 盘古100Pro+（你的板子） | 盘古100K | RK3568-MES2L100H |
|---|---|---|---|
| 板卡型号 | **MES2L676-100HP** | （Pango 官方页面称 PG2L100H开发板） | — |
| 芯片型号 | **PG2L100H-6IFBG676** | PG2L100H-6IFBG484 | PG2L100H-6IFBG484 |
| 封装/引脚 | FBG **676** / 767 pin | FBG **484** | FBG **484** |
| HSST | **8 路** HSSTLP 6.6 Gbps | 4 路 HSST 6.6 Gbps | — |
| 出处 | [meyesemi 官方产品页 ProId=55](http://www.meyesemi.com/ProDetail.aspx?ProId=55) | [pangomicro.com/open/4301.html](https://www.pangomicro.com/open/4301.html) | [Msuidvg/pangu-traffic](https://github.com/Msuidvg/pangu-traffic) |

盘古100Pro+ 官方规格（[meyesemi ProId=55](http://www.meyesemi.com/ProDetail.aspx?ProId=55)）：Logos2 系列、28nm、**等效 LUT4 99900 / LUT6 66600**（"100K 等效逻辑"）、2×DDR3 共 8Gbit / 32bit / 最高 1066Mbps（带宽 34112 Mbps）、8 路 HSSTLP 每路 6.6Gbps、工业级 -40~100℃、核心板 50×78mm；底板扩展 HDMI 收发、2 路光纤、Serdes×1（铜轴）、10/100/1000M 以太网、**PCIe Gen2×4**、**FMC LPC**、JTAG。

> ⚠️ **引脚约束不可跨板复用**：`FBG484`（盘古100K / MES2L100H）与 `FBG676`（盘古100Pro+）是不同封装。下面多个仓库写的是 `PG2L100H-6FBG484` 或 `-6FBG676`，务必逐一对号。
> 另外还有**野火 PG2L100H 开发板**（`Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA` 用它做 Ctrl_FPGA），以及**小眼睛 OPHW-25H 开源板（PG2L25H-6IMBG325，Logos-2）**，都属同一生态但器件不同。

---

## 2. 总表：逐仓库对照

**A 组 = 你点名的 4 个仓库**

| 仓库 | 目标器件 / 板卡 | PDS 版本 | CPU 核 | 仓库内容 | 活动 / Star | License |
|---|---|---|---|---|---|---|
| [MongooseOrion/wujian100_open_PANGO](https://github.com/MongooseOrion/wujian100_open_PANGO) | **PGL50H-6FBG484**（MES50HP 板）——**不是 PG2L100H** | **PDS Lite 2022.2** | **wujian100_open**（平头哥 T-Head），实测 CPU 为 **E902**，MISA=`RV32ECM`，M-mode | `case/ doc/ fpga/(xdc) lib/ regress/ sdk/ soc/ tb/ tools/ workdir/` + `LICENSE` `README.md` `README_old.md`（GBK 编码） | 最后 commit **2023-04-26**；star **1** | **MIT**（`Copyright (c) 2019 T-head-Semi`，沿用上游） |
| [kechen666/FPGA_Competition-RISC-V_Processor-in-PGL22G](https://github.com/kechen666/FPGA_Competition-RISC-V_Processor-in-PGL22G) | **PGL22G**（Logos） | PDS 工程（`tinydram.pds` / `impl.tcl`），版本未标注 | **TinyRISC-V**（[liangkangnan/tinyriscv](https://gitee.com/liangkangnan/tinyriscv)），RV32IM | `main`=PDS 工程（`source/ ipcore/ tinydram.fdc project impl.tcl pds.log` + synthesize/place_route/report_* 全套报告）；`master`=TinyRISC-V 源码 | 最后 commit **2022-12-27**；star **0** | **无 LICENSE 文件**（`master` 的 TinyRISC-V 上游是 Apache-2.0） |
| [whu-gyn-2006/fpga-defect-sorting-system](https://github.com/whu-gyn-2006/fpga-defect-sorting-system) | **盘古100pro**（README 仅写"盘古100pro FPGA 开发板"，未写具体 PN） | **PDS V2023.2** | **无 CPU 核**（纯 Verilog RTL 图像流水线，无任何 RISC-V/软核） | `README.md` `LICENSE` `.gitignore` `source.zip`（⚠️ **代码全在一个 zip 里**，不在文件树中，不可在线阅读） | 最后 commit **2025-11-07**；star **10** | **MIT**（`Copyright (c) [2025] [像素探险队]`） |
| [chili-chips-ba/tango-with-pango](https://github.com/chili-chips-ba/tango-with-pango) | **PGL25G**（Logos，25K LUT5）——**不是 PG2L100H** | README **未提 PDS 版本** | README **未提任何 CPU**（"sandbox/playground"） | `.github/ 0.Doc/ 5.TetriSaraj/ 8.StressTest/` + `.gitattributes` `.gitignore` `README.md` | 最后 commit **2025-09-02**；star **4** | **根目录无 LICENSE 文件** |

**B 组 = 真正命中 PG2L100H / 盘古100Pro+ 的仓库（本调研重点）**

| 仓库 | 目标器件 / 板卡 | PDS 版本 | CPU 核 | 仓库内容 | 活动 / Star | License |
|---|---|---|---|---|---|---|
| ⭐ [hhhhhdaliyuan/FPGA-Sparrow-RISC-V](https://github.com/hhhhdaliyuan/FPGA-Sparrow-RISC-V) | **盘古100Pro+，PG2L100H-6FB676** ← **与你完全一致** | PDS（+ MRS 固件工具链）；版本未标注 | **SparrowRV「小麻雀」RV32IMZicsr**，2 级流水线，哈佛，AXI4-Lite，MIT | `rtl/`（core, soc, HDMI, jtag, general, `sirv_gnrl_icb32_to_axi64.v`, `axi_arbiter_3to1.v`, `config.v`, `defines.v`, `system_top.v`）、`rtl/soc/`（`icb_2m8s.v`, `iram.v`, `plic.v`, `rstc.v`, `sparrow_soc.v`, `sram.v`, `sdrd/`, `sys_perip/`）、`ipcore/`（**`ddr3_100h`**、pll、eth_rgmii_pll、line_buffer、rd/wr_fram_buf、FIFO_*）、`MRS/`（app, example, lib, `common.mk`, `link.lds`）、`pc_tools/`、`rtl_ov5640/`。**无 `.pds` 工程文件**（.gitignore 排除了位流/编译产物/文档） | 最后 commit **2026-07-29**；star **4** | **无 LICENSE 文件** ⚠️ |
| [Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA](https://github.com/Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA) | **双 PG2L100H**：Ctrl_FPGA=**野火 PG2L100H 板**；Lab_FPGA=**小眼睛 PG2L100H 板** | PDS；**工程文件未上传**（作者明说需自行建工程） | **无 CPU 核**（AXI4 SoC，无软核） | 24 个目录：`AXI4 Analyzer COMMON DDR3 DDS DEBUGGER DSO HDMI_IN I2C_MASTER IPCORE JPEG JTAG REMOTE_UPDATE STREAMING TOP UDP WS2812 examination hsst_for_ctrlfpga hsst_for_labfpga led_display sim 提交材料` + `LICENSE`。AXI4 互联 **3 Master / 12 Slave**，支持跨时钟域/超前传输/乱序 | 最后 commit **2025-09-18**；star **3** | **木兰宽松许可证第2版（MulanPSL-2.0）** ✅ |
| [yanxun-SHARK/FPGA_running_time](https://github.com/yanxun-SHARK/FPGA_running_time) | **Pango Logos2（PG2L50H / PG2L100H）** | PDS + `riscv64-unknown-elf-gcc`（rv32im/ilp32） | **自研 RV32IM SoC**（A 线：IFU/IDU/EXU/LSU/CSR/**Cache**/**BPU**）+ **ACC1 双流加速器**（B 线） | 仅 **C 线交付物**：`sw/{l0,boot,demo,drv,net,app,golden,tools}` + `constraint.md`（冻结规范）+ `RM_v1.0.md` `RM_v1.1.md` `README.md`。架构：AXI4 64bit、2M×3S、DDR3 256MB、Boot SRAM 64KB、AXI4L Bridge、单时钟域 100MHz（冲刺 130MHz）、**无硬件缓存一致性**（走非缓存别名）、全定点 int8/Q1.15/Q8.8、ACC1 32 字节定长描述符链 | 最后 commit **2026-08-31**；star **0** | **无 OSS LICENSE；README 明确"仅限非商业用途"** ⚠️ |
| [zhccccc111-byte/HDMI-ALPR-System](https://github.com/zhccccc111-byte/HDMI-ALPR-System) | **Logos2 PG2L100H-6（FBG676）** ← 同封装 | **PDS 2022.2-SP6.4** | **无 CPU 核**（HDMI→ISP→DDR3→UDP→RK3588 NPU） | `ipcore/ matlab/ rk_receiver/ sim_prj/ source/` + **`HDMI_IN_DDR3_gamma.pds`** + `HDMI_IN_DDR3_gamma_top.fdc` + `impl.tcl`。含 ISP 链（Gamma/3×3 高斯/CSC/EE/OCC/3× 下采样）、4 个时钟域与 WNS 表 | 最后 commit **2026-06-24**；star **0** | **无 LICENSE 文件** |
| [Msuidvg/pangu-traffic](https://github.com/Msuidvg/pangu-traffic) | **RK3568-MES2L100H + PG2L100H-6FBG484 + OV5640** | PDS（用 **Pango Logos2 PCI Express IP 1.2c**） | **无 CPU 核**（NPU 在 RK3568 上） | `FPGA/hdl/`（`pcie_dma_test.v`, `camera/*`）、`FPGA/ipcore/{pcie_test,hsst}`、`ARM_RK3568/{src,models}`、`方案.txt` `赛题.txt` | 最后 commit **2026-05-30/31**；star **0** | **无 LICENSE 文件** |
| [whu-gyn-2006/fpga-pcie-video-control-codex](https://github.com/whu-gyn-2006/fpga-pcie-video-control-codex) | **PG2L100H-6-FBG484** | PDS（`hdmi_loop.pds`） | **无 CPU 核**（HDMI IN→PCIe DMA Gen2×2→RK3568） | `ipcore/ scripts/ src/ synthesize/` + `hdmi_loop.pds` + 多份调试/交接 MD | 最后 commit **2026-08-13**；star **0** | **无 LICENSE 文件** |
| [mnescola-lichun/plate-recognition-fpga](https://github.com/mnescola-lichun/plate-recognition-fpga) | **PG2L100H** | 未标注 | 未体现（仅 C 代码） | **只有 3 个文件**：`README.md`(61B) `mean_filter.c` `testbench.c` —— 实质是空壳/草稿 | 最后 commit **2026-03-27**；star **0** | **无 LICENSE 文件** |
| [meyewes/meyesemi_docs](https://github.com/meyewes/meyesemi_docs) | **Pangu100_pro 系列（厂商官方资料站）** | 教程基于 **PDS 2022.1** | **无任何 RISC-V 内容** | Sphinx 静态站：`pangu100_pro/{index,tools,docs}.html`、`demo_document/01_tools`（PDS 安装教程）、`demo_document/02_samples`（**仅 1 个"流水灯"例程**）、`_sources/ _static/ _images/`。在线版：**https://meyewes.github.io/meyesemi_docs/** | 最后 commit **2025-03-07**；star **0** | **无 LICENSE 文件** |

**C 组 = 同生态相邻项目（非 PG2L100H，但有复用价值）**

| 仓库 | 目标器件 / 板卡 | PDS 版本 | CPU 核 | 内容要点 | 活动 / Star | License |
|---|---|---|---|---|---|---|
| [peiceliu/PicoRV32_ProtableLab](https://github.com/peiceliu/PicoRV32_ProtableLab) | **PG50（PGL50H）** | PDS（`pg50_proj`） | **PicoRV32** | 2024 集创赛紫光同创赛题一「便携多功能仪」，**国家二等奖（研究生组）**；`pg50_proj/` + `reference_doc/`；信号源/示波器/频谱仪/逻辑分析仪，软核负责上位机交互与参数调节 | 最后 commit **2025-03-19**；star **39** | **无 LICENSE 文件** |
| [spockman66/UniRISCV_pango](https://github.com/spockman66/UniRISCV_pango) | **PGL22G** | PDS（`02-UniRISCV/UniRISCV_final.pds`, `impl.tcl`），**工作频率 50MHz**，未编译 | **UniRISCV**（仓库未标注上游来源） | `00-hw_src`（内核+外设 Verilog）、`01-sw_src`（C + Python）、`02-UniRISCV`（PDS 工程）、`03-img`、作品文档 PDF、演示 mp4 —— **少数把"软核 + PDS 工程 + 软件"全套开出来的仓库** | 最后 commit **2022-11-10**；star **2** | **无 LICENSE 文件** |
| [232223vv/MSM](https://github.com/232223vv/MSM) | **PGL50H** | PDS（默认分支 `MSM_PGL50H`） | **计划移植 TinyRISC-V**（README 目标；默认分支未取到 commit feed） | 便携式高性能信号仪：`IP/ constraints/ fft_projects/ src/ tools/` + `WorkLogs` | star **8**；commit 未读到 | **无 LICENSE 文件** |
| [WUSONGYUAN2110/MES50HP_PGL50H_AI_Template](https://github.com/WUSONGYUAN2110/MES50HP_PGL50H_AI_Template) | **MES50HP / PGL50H-6-FBG484** | **PDS 2022.2-SP6.4**（+ ModelSim SE-64 10.7） | **无 CPU 核**（工程模板） | **脚本化 PDS 流程模板**：`config.tcl` 单一配置入口、`prj/run.tcl`、`scripts/invoke-pango.cmd {check,sim,compile,synth,pnr,timing,build,all}`、`doc/mes50hp_pinout.csv`（引脚单一真值源）、`AGENTS.md`。**对"可复现构建"很有参考价值** | 最后 commit **2026-08-18**；star **0** | **无 LICENSE 文件** |
| [HaoyangPing0324/OPHW_25H_TEST](https://github.com/HaoyangPing0324/OPHW_25H_TEST) | **小眼睛 OPHW-25H 开源板，PG2L25H-6IMBG325（Logos-2）** | PDS（Demo 工程） | **无 CPU 核**（板级测评例程） | `1_Demo 2_Hardware 3_IC_datasheet 4_Software 5_Referring documents 6_doc 7_Report 8_Video 9_Others` + `LICENSE`；含**原理图/PCB/IO 引脚分配总表 xlsx** | 最后 commit **2025-11-25**；star **3** | **GPL-3.0** |
| [BKMCICE/ILIAS](https://github.com/BKMCICE/ILIAS) | **PGL50H + RK3568** | PDS（`Odyssey.pds`） | **无 CPU 核**（FPGA 做采集/显示/颜色候选，RK3568 做识别） | 2026 集创赛紫光同创杯；`docs/ experiments/ hdmi_example/ ipcore/ scripts/arm/ sim/ source/ sw/ tools/` + `LICENSE` `NOTICE` | 最后 commit **2026-06-28**；star **1** | **Apache-2.0** |
| [zhuanshulz/PGL22G_SOC_Platform](https://github.com/zhuanshulz/PGL22G_SOC_Platform) | **PGL22G** | PDS（`PDS_project/`） | **ARM（Cortex-M 类，Keil5）**，**不是 RISC-V** | 2021 集创赛紫光同创杯；SPI SD 卡挂 AHB、文件系统移植、摄像头驱动、UDP 加速模块、RTOS+lwIP | 最后 commit **2021-07-03**；star **3** | **无 LICENSE 文件** |
| [onendless/SensorHub](https://github.com/onendless/SensorHub) | **PGL22G** | 未见 PDS 工程（纯 RTL） | **OR1200（OpenRISC）**，**不是 RISC-V** | `or1200/ wb_switch_b3/ uart16550/ simple_spi/ i2c/ gpio/ ram/ LCD1602/ ipcore/` + `or1200_basic_soc_top.v` —— Pango 上少见的**开源软核 SoC 全 RTL** | 最后 commit **2019-04-09**；star **0** | **无 LICENSE 文件** |
| [TomProMax/Cortex-M0-in-Pango-FPGA](https://github.com/TomProMax/Cortex-M0-in-Pango-FPGA) | **Pango 50K 底板** | PDS（`CortexM0demo.pds` + `.fdc` + `impl.tcl`，含 `.sbit`） | **ARM Cortex-M0**（AT510-MN-80001-r2p0-00rel0），**不是 RISC-V** | 可综合的 M0 + AHB/APB 外设 + CoreMark 工程 + 移植手册 MD | 最后 commit **2024-09-08**；star **2** | **无 LICENSE 文件** |
| [git.swordlost.top/SikongJueluo/FPGA_WebLab](https://git.swordlost.top/SikongJueluo/FPGA_WebLab)（**Gitea，非 GitHub**） | 含 **`EquipmentTemplates/PG2L100H_Pango100pro`** 模板 | 未读到 | 未读到 | 远程 FPGA 实验平台（C#），仓库约 17MB；PG2L100H_Pango100pro 设备模板见 [commit diff](https://git.swordlost.top/SikongJueluo/FPGA_WebLab/commit/8fbd30e69fe4ae47d9b2144708b382729edcd448.diff) | `updated_at` **2025-08-22**；star **0** | 站点未显示许可证 |
| [redlightASl/ConvKing2022](https://github.com/redlightASl/ConvKing2022) | **PGL22G** | PDS | **无 CPU 核**（CNN 水果检测） | FPGA-CNN 应用 | pushed **2022-08-24**；star **14** | 无 LICENSE 文件 |

**D 组 = 上游核 / 参考基线**

| 仓库 | 器件 | CPU 核 | 说明 | Star | License |
|---|---|---|---|---|---|
| [xiaowuzxc/SparrowRV](https://github.com/xiaowuzxc/SparrowRV)（GitHub）· [Gitee 镜像](https://gitee.com/xiaowuzxc/SparrowRV) | 器件无关 | **SparrowRV「小麻雀」RV32IM + Zicsr + Zifencei**，2 级流水线（IF → ID+EX+MEM+WB），哈佛，AXI4-Lite，JTAG，机器模式，固定入口中断 | **`hhhhhdaliyuan` 那个 PG2L100H 项目用的就是这个核**。GitHub 最后 commit **2023-01-15**；Gitee `pushed_at` **2024-10-21** | GitHub star **81**；**Gitee star 362 / fork 90** | **MIT** ✅ |
| [liangkangnan/tinyriscv](https://gitee.com/liangkangnan/tinyriscv) | 器件无关 | **RV32IM**，三级流水线 | 国内最流行的教学核；`kechen666`/`JerryYin777`/`232223vv` 都在用它做 Pango 移植 | **Gitee star 3487 / fork 883** | **Apache-2.0** ✅ |
| [UkiTenzai/tinyriscv](https://gitee.com/UkiTenzai/tinyriscv)（**Gitee**） | **PGL22G** | **RV32IM（TinyRISC-V）** | 描述原文："**将 liangkangnan 的 tinyriscv 移植到 PGL22G 上**" —— 即 `kechen666` 那条线的 Gitee 版本 | Gitee star **3** / fork 647；`pushed_at` **2023-07-14** | **Apache-2.0** |
| [T-head-Semi/wujian100_open](https://github.com/T-head-Semi/wujian100_open) | 器件无关 | **wujian100_open（E902，RV32ECM）** | `MongooseOrion/wujian100_open_PANGO` 的上游 | — | **MIT** |
| [riscv-mcu/e203_hbirdv2](https://github.com/riscv-mcu/e203_hbirdv2) | 器件无关 | **Hummingbird E203** | **未发现任何 Pango 移植**（见第 4 节负面结果） | star **1912**；pushed 2025-08-06 | **Apache-2.0** ✅ |

---

## 3. 你点名的 4 个仓库：逐条详述

### 3.1 [`MongooseOrion/wujian100_open_PANGO`](https://github.com/MongooseOrion/wujian100_open_PANGO) — 唯一真正跑通软核的"点名仓库"

- **目标平台（README 原文）**：`Pango Design Suite Lite 2022.2` + **`PGL50H-6FBG484` 芯片、`MES50HP` 开发板**。**不是 PG2L100H，也不是盘古100Pro+**。
- **CPU 核**：`wujian100_open`（平头哥 T-Head 开源 SoC）。README 给出的 CKLink 调试输出证明实际核是 **E902**：
  ```
  CPU Type is E902, in LITTLE Endian.
  MISA: (RV32ECM, Imp M-mode)
  ```
  即 **RV32E + C + M，仅机器模式**。SoC 为 1 条 AHB 主总线（`x_ahb_matrix_7_12_main`，**7 Master / 12 Slave**） + 1 条 AHB 从总线（1 Master / 6 Slave） + 2 条 APB（`x_sub_apb0_top` / `x_sub_apb1_top`），挂 TIM0/2/4/6、USI0/1/2、WDT、PWM 等；大量 `dummy` 模块为自定义预留接口。
- **调试链**：需要 **CKLINK 调试器** + 接 `TCK`/`TMS`，并用 **CSkyDebugServer** + **CDK** 做应用开发。
- **对你有直接价值的 PDS 踩坑记录（README 明确写出）**：
  1. **PDS 会无视设计文件子目录中的文件** —— `./soc/param/` 下的参数头文件要么与设计代码放同级，要么把 `include "[name]_params.v"` 改成相对路径 `include "./param/[name]_params.v"`。
  2. **系统时钟 `PIN_EHS` 要求 20MHz**，需用 PLL IP（`clk_wiz`）从 50MHz 分频出 20MHz 并在顶层例化。
  3. **`Place-0084: GLOBAL_CLOCK ... unreasonable. Sub-optimal placement for a clock source and a clock buffer`** —— 因为 `PAD_JTAG_TCLK` 未接全局时钟网。PDS **不支持** Vivado 的 `set_property CLOCK_DEDICATED_ROUTE FALSE`；且只对 `PAD_JTAG_TCLK` 或 `x_PAD_JTAG_TCLK.PAD` 单独设置无效。**有效解法**是在 `.fdc` 里对**整条网络的每个节点**逐个加：
     ```tcl
     define_attribute {n:PAD_JTAG_TCLK}      {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.PAD} {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.ID}  {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.IEN} {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.N2}  {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.N3}  {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.OD}  {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     define_attribute {n:x_PAD_JTAG_TCLK.OEN} {PAP_CLOCK_DEDICATED_ROUTE} {FALSE}
     ```
  4. 约束参考混用了 `./fpga/xdc/XC7A200T3B.xdc`（Vivado 遗留）与 `gensys2.xdc`，端口说明见 `doc/constraint.md`。IO 概况：**GPIO 32 个、PWM 13 个、USI 3 组**；关键端口 `PIN_EHS`(20MHz 全局时钟)、`PAD_MCURST`(复位)、`PAD_JTAG_TCLK`、`PAD_JTAG_TMS`。
- **内容**：完整 SoC 源码树 + `sdk/` 软件工具包 + `regress/` 回归 + `tb/` + `lib/` + `workdir/`；README 特别提示"某些文件相对原始版本已被删除或修改"。
- **活跃度/许可**：最后 commit **2023-04-26**（`MY-v0.9`，共 20 条 commit feed），star **1**，**MIT**。

### 3.2 [`kechen666/FPGA_Competition-RISC-V_Processor-in-PGL22G`](https://github.com/kechen666/FPGA_Competition-RISC-V_Processor-in-PGL22G)

- **目标**：**PGL22G** FPGA 开发板。README 报告指标：**最高 47MHz、1.915 CoreMark/MHz、功耗 0.3392W**。
- **CPU 核**：**TinyRISC-V**（[liangkangnan/tinyriscv](https://gitee.com/liangkangnan/tinyriscv)，RV32IM，三级流水线）。
- **分支结构**：`main` = Pango Design Suite 工程文件；`master` = TinyRISC-V 源码。使用方式："用 PDS 打开工程，后续步骤同 tinyriscv"。
- **内容**：PDS 全流程产物都在版本库里 —— `source/ ipcore/ synthesize/ place_route/ generate_netlist/ generate_bitstream/ device_map/ report_timing/ report_power/ log/ logbackup/ constraint_backup/ compile/`、`tinydram.pds`、`tinydram.fdc`、`impl.tcl`、`pre_constraint_check.rpt`、`pds.log`、`run.log`。**这是少数把 `.pds` 工程 + `.fdc` 约束都开出来的完整参考**。
- **同源仓库**：[`JerryYin777/FPGA_Competition-RISC-V_Processor-in-PGL22G`](https://github.com/JerryYin777/FPGA_Competition-RISC-V_Processor-in-PGL22G)（star **12**，pushed **2023-09-01**，文件树几乎完全一致，README 仅 172 字节："这是 tinyriscv 的文件"）。**Gitee 侧**：[`UkiTenzai/tinyriscv`](https://gitee.com/UkiTenzai/tinyriscv)（Apache-2.0，star 3，fork 647）。
- **活跃度/许可**：最后 commit **2022-12-27**；star **0**；**无 LICENSE 文件**（下游 fork 需注意上游 tinyriscv 是 Apache-2.0）。

### 3.3 [`whu-gyn-2006/fpga-defect-sorting-system`](https://github.com/whu-gyn-2006/fpga-defect-sorting-system)

- **目标**：README 写"**盘古100pro FPGA 开发板**"，**未给出具体 PN**；工具链写 **Pango Design Suite (PDS) V2023.2**。
- **CPU 核**：**没有**。这是一个纯 Verilog 硬件加速系统：OV5640 摄像头 + TFMini-Plus 激光雷达 → 三维定位 (X,Y,Z) → "双级连通域分析"缺陷检测 → HDMI OSD 显示 + 双向 UART + 声光报警 → 状态机驱动舵机分拣。**全流程无处理器、无 C 代码、无软核**。
- **内容**：文件树只有 `README.md`、`LICENSE`、`.gitignore`、**`source.zip`**。README 里描述的目录结构（`source/` + `constraint/constraints.pdc`）**在文件树中并不存在** —— 实际 RTL 打包在 `source.zip` 内，无法在线浏览、也无法按文件 diff。
- **活跃度/许可**：最后 commit **2025-11-07**（5 条 commit，一次性上传）；star **10**；**MIT**（`Copyright (c) [2025] [像素探险队]`，LICENSE 里的年份和持有人是占位符未替换）。
- **同作者相关**：[`whu-gyn-2006/fpga-pcie-video-control-codex`](https://github.com/whu-gyn-2006/fpga-pcie-video-control-codex)（**PG2L100H-6-FBG484**，HDMI→PCIe DMA Gen2×2→RK3568，`hdmi_loop.pds`，0 star，2026-08-13）。

### 3.4 [`chili-chips-ba/tango-with-pango`](https://github.com/chili-chips-ba/tango-with-pango)

- **目标**：**PGL25G**（Logos 家族，25K LUT5）。README 明确："The first Pango chip we shall play with is **PGL25G**"。它指出 **Logos 家族与 Xilinx Spartan-7 LUT6 硅片引脚兼容**，并把 PGL25G 对标 Gowin **GW2AR-18**（20K LUT4）与 CologneChip **GateMateA1**（20K LUT8-tree），目标是实测"可用容量与 Fmax"。
- **PDS 版本**：README 未提。**CPU 核**：README 未提，无 RISC-V 内容。
- **内容**：`.github/ 0.Doc/`（含 `artwork/Tango-with-Pango.png`）`5.TetriSaraj/ 8.StressTest/` + `.gitattributes` `.gitignore` `README.md`。README 以 `### End-of-Document` 结尾，非常短。
- **活跃度/许可**：最后 commit **2025-09-02**；star **4**；**根目录无 LICENSE 文件**（许可状态不明）。

---

## 4. 明确查不到的东西（负面结果）

以下每一项都做了多组查询，**均无结果**，不含任何推测：

| 查询目标 | 结果 |
|---|---|
| GitHub 上 `MES2L676` | **0 个仓库**（`q=MES2L676` → `total_count: 0`，加 `in:readme` 仍为 0） |
| GitHub 上 `Pango` + `E203` / `e203` + `pango` | **0 个仓库**（两次查询均 `total_count: 0`）。**没有发现任何 E203/hummingbird 的 Pango 移植** |
| GitHub 上 `Pango` + `Nuclei` | **0 个仓库** |
| GitHub 上 `Pango` + `VexRiscv`（仓库搜索） | **0 个仓库**（但 VexRiscv **出现在 Pango 官网转载的论文里**，见第 5 节） |
| GitHub 上 `Pango` + `softcore` | **0 个仓库** |
| GitHub 上 `PG2L100H-6FB676`（精确型号） | **0 个仓库**（只有 `in:readme` 的宽泛匹配能捞到 11 个） |
| GitHub 上 `PG2L100H` + `pango` 组合 | **0 个仓库** |
| `pangu100` / `盘古100` 作为仓库名或描述 | 无 FPGA 相关结果（只有无关中文项目） |
| wujian100 的**其他** Pango 移植 | **未发现**。`MongooseOrion/wujian100_open_PANGO` 是唯一一个，且目标为 **PGL50H 而非 PG2L100H** |
| wujian100 / E203 移植到 **PG2L100H** | **未发现任何仓库** |
| 带**宽松许可证**的 PG2L100H + RISC-V 软核项目 | **未发现**。PG2L100H + RISC-V 唯一命中是 `hhhhhdaliyuan/FPGA-Sparrow-RISC-V`，且**无 LICENSE** |
| PG2L100H 的 `.pds` 工程 + 软核 + 约束三件套 | **未发现**。`hhhhhdaliyuan` 只有 RTL/IP/固件；`zhccccc111-byte` 有 `.pds` 但无 CPU |
| **Gitee 搜索 API** | ⚠️ **不可用**：`https://gitee.com/api/v5/search/repositories?q=<任意词>` 对 `PG2L100H`、`紫光同创`、甚至 `riscv` 都返回 `[]`（空数组，非报错）—— 未认证时搜索接口被静默禁用；Gitee 侧发现只能靠 web 搜索 + 已知用户/仓库直查 API |
| Gitee 上 PG2L100H 专属项目 | 通过 web 搜索未找到 PG2L100H 专属 Gitee 仓库；找到的是 **PGL22G** 的 [`UkiTenzai/tinyriscv`](https://gitee.com/UkiTenzai/tinyriscv) 与远程实验箱镜像 [`alivender/pango_-remote_-lab`](https://gitee.com/alivender/pango_-remote_-lab)（star **1**，`updated_at` 2026-05-02） |
| `chili-chips-ba/tango-with-pango`、`hhhhhdaliyuan/FPGA-Sparrow-RISC-V`、`kechen666/...` 的许可证 | **仓库根目录不存在 LICENSE 文件**（逐个尝试 `LICENSE`/`LICENSE.md`/`LICENSE.txt`/`COPYING` + `master`/`main` 分支） |

---

## 5. Pango 的 PDS 到底有没有随附 RISC-V 参考设计 / 软核 IP？

**结论：没有找到任何证据表明 PDS 随附 RISC-V 软核 IP 或官方 RISC-V 参考设计。**

**我做了什么：**
1. 枚举 Pango 官网 IP 资源库。`sitemap.xml` 给出 6 个类别 URL：`/resources/ip/{Memory,Interface,Communication,Algorithm,Embedded,Tool}/`。**逐个访问这 6 个 URL（以及 `?catid=27/28/29/31/32/33`、`?page=1..8`、`?id=32`、`/resources/ip/32/`），HTML 中渲染出的 IP 列表完全相同，只有 5 条、全部属于"存储器"类**：
   - `HMIC IP(Soft HPIO DDR4 IP)` — PG2T/PG2K
   - `HMIC IP(Soft HRIO DDR IP)` — PG2L/PG2T/PG2K
   - `MCDQ IP(Soft DDR3 IP)` — PGT（供应商：紫光同创）
   - `HMIC_H IP(Harden DDR3 IP)` — PGL
   - `HMIC IP(Soft DDR3 IP)` — PGL
   页面的分类筛选是前端 JS（`url = window.location.pathname + "?page=" + page + "&catid=" + catid`），服务端不按 catid 过滤，**"嵌入式"类目的真实内容没有出现在 HTML 里**。→ 我**无法证明**该类别下没有 RISC-V IP，但**在这些页面的完整 HTML 中检索 `RISC` 零命中**，且通过 web 搜索也**找不到**任何 Pango 官方 RISC-V 软核 IP 的存在证据。
2. **最接近"官方 RISC-V 参考设计"的材料是一篇论文，不是 IP**：Pango 官网公司新闻 [《基于RISC-V软核CPU的国产FPGA CNN异构方案的实现》](https://www.pangomicro.com/about/news/company/1921.html)（2022-11-08），转载自 **ICTA 2022** 会议论文，作者为**中山大学电子与信息工程学院 吴海龙/李金东/陈翔**。要点：
   - 器件：**紫光同创 PG2L100H**（与 X7Z020 对比）；
   - 软核：**VexRiscv**（论文原文："使用 RISC-V 软核 **VexRiscv** 代替 Ibex"）；
   - SoC：RISC-V 软核 + 指令/数据存储器 + 总线桥 + 外设（I2C/SPI 走 **APB3**）+ **DMA** + 卷积加速器（DMA 与加速器走 **PMB** 总线）；
   - 加速器指标：峰值 **153.6 GOP/s**，仅占 **14K LUT、32 DRM、208 APM**；PG2L100H 上加速器 **200MHz** 收敛、**RISC-V 软核只能 100MHz** 收敛；
   - 为 Pango DDR3 IP（提供简化 AXI4 接口）**另写了一个 DMA**（Simple-AXI 与标准 AXI 存在差异）；
   - 结论：**这是学术论文，没有随附源码或 IP 交付**。
3. 各开源仓库**实际用到的 Pango 官方 IP**（可反推 PDS 自带 IP 清单）：`ddr3_100h`（PG2L100H DDR3，见 [Sparrow 项目 ipcore/](https://github.com/hhhhdaliyuan/FPGA-Sparrow-RISC-V/tree/master/ipcore)）、`Pango Logos2 PCI Express (1.2c)`（见 [Msuidvg/pangu-traffic](https://github.com/Msuidvg/pangu-traffic)）、HSST、PLL/`cfg_pll`/`ref_clock`、`line_buffer`、`ipsxb_distributed_fifo`、FIFO 系列。**没有任何仓库引用 Pango 的 RISC-V 核**。

**PDS 版本实证汇总**（各仓库自报）：`PDS Lite 2022.2`（PGL50H wujian100）、**`PDS 2022.2-SP6.4`（PG2L100H-6FBG676，HDMI-ALPR）**、**`PDS V2023.2`（盘古100pro，缺陷分拣）**、`PDS 2022.1`（小眼睛厂商教程）、`PDS 2022.2-SP6.4`（MES50HP 模板）。→ **PG2L100H 上 2022.2-SP6.4 与 2023.2 都有成功案例。**

---

## 6. 给本项目（Pangu100Pro-SoC，自研 RV32I 五级流水线）的可行结论

1. **没有可直接抄的"PG2L100H + RISC-V 五级核"开源工程**。你的选型（RV32I 五级、2 路组相联 I/D Cache、BTB、完整异常/中断）在这个板子上**没有先例仓库**——`hhhhhdaliyuan` 用的是 2 级流水线 SparrowRV，`yanxun-SHARK` 是自研五级但**代码不在公开仓库**。
2. **最值得精读的两个仓库（互补）**：
   - [`hhhhhdaliyuan/FPGA-Sparrow-RISC-V`](https://github.com/hhhhdaliyuan/FPGA-Sparrow-RISC-V)：**PG2L100H 上的 SoC 集成范式**。特别看 `rtl/sirv_gnrl_icb32_to_axi64.v`（ICB32→AXI64 桥）、`rtl/axi_arbiter_3to1.v`（3:1 AXI 仲裁）、`rtl/soc/icb_2m8s.v`（2 主 8 从交叉开关）、`rtl/soc/plic.v`（中断控制器）以及 `ipcore/ddr3_100h` 的例化方式。**注意它没有 LICENSE**，只能"读思路"不能直接搬代码。
   - [`Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA`](https://github.com/Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA)：**MulanPSL-2.0（可合法复用）**，且是**唯一在 PG2L100H 上做过完整 AXI4 互联（3M/12S，含跨时钟域、超前传输、乱序）** 的开源工程。把 DDR3 从机、HDMI 采集、UDP、DDS 等 IP 集成进 SoC 时参考价值最高。**但作者没上传 `.pds` 工程**。
3. **许可证现实**：PG2L100H 相关仓库中，只有 `OurEDA-Pango-Remote-Lab-FPGA`（MulanPSL-2.0）、`OPHW_25H_TEST`（GPL-3.0，且是 PG2L25H）、`ILIAS`（Apache-2.0，PGL50H）是宽松/明确许可的。**目标板卡上的 RISC-V 项目一律无许可证**——若需引用，建议只借鉴方法与接口约定，代码自行实现，并保留来源标注。
4. **工程流程可直接借用**：[`WUSONGYUAN2110/MES50HP_PGL50H_AI_Template`](https://github.com/WUSONGYUAN2110/MES50HP_PGL50H_AI_Template) 的 `config.tcl` 单一配置入口 + `scripts/invoke-pango.cmd {check,sim,compile,synth,pnr,timing,build,all}` + `doc/*_pinout.csv` 作为引脚单一真值源的脚本化 PDS 流程，是与器件无关的，**很适合移植成 PG2L100H 版本以支撑"可复现构建"**。
5. **PDS 两个已知坑（务必先规避）**：设计文件子目录被 PDS 忽略（头文件走相对路径）；`PAP_CLOCK_DEDICATED_ROUTE` 需对**整条网络的每个节点**逐个 `define_attribute`（`.fdc`），Vivado 的 `CLOCK_DEDICATED_ROUTE FALSE` 语法**无效**。来源：[wujian100_open_PANGO README](https://github.com/MongooseOrion/wujian100_open_PANGO)。
6. **厂商资料站很薄**：小眼睛官方 Pangu100_pro 文档（[GitHub 源](https://github.com/meyewes/meyesemi_docs) / [在线站](https://meyewes.github.io/meyesemi_docs/)）只有 **PDS 安装教程 + 1 个流水灯例程**，**没有任何软核/RISC-V 例程**。SoC 级参考不能指望厂商例程。

---

## 7. 原始 URL 清单

**点名仓库**
- https://github.com/MongooseOrion/wujian100_open_PANGO
- https://github.com/kechen666/FPGA_Competition-RISC-V_Processor-in-PGL22G
- https://github.com/whu-gyn-2006/fpga-defect-sorting-system
- https://github.com/chili-chips-ba/tango-with-pango

**PG2L100H / 盘古100Pro+ 命中**
- https://github.com/hhhhdaliyuan/FPGA-Sparrow-RISC-V
- https://github.com/Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA
- https://gitee.com/alivender/pango_-remote_-lab
- https://github.com/yanxun-SHARK/FPGA_running_time
- https://github.com/zhccccc111-byte/HDMI-ALPR-System
- https://github.com/Msuidvg/pangu-traffic
- https://github.com/whu-gyn-2006/fpga-pcie-video-control-codex
- https://github.com/mnescola-lichun/plate-recognition-fpga
- https://github.com/meyewes/meyesemi_docs
- https://meyewes.github.io/meyesemi_docs/
- https://meyewes.github.io/meyesemi_docs/pangu100_pro/index.html
- https://git.swordlost.top/SikongJueluo/FPGA_WebLab

**相邻 / 上游**
- https://github.com/peiceliu/PicoRV32_ProtableLab
- https://github.com/spockman66/UniRISCV_pango
- https://github.com/232223vv/MSM
- https://github.com/WUSONGYUAN2110/MES50HP_PGL50H_AI_Template
- https://github.com/HaoyangPing0324/OPHW_25H_TEST
- https://github.com/BKMCICE/ILIAS
- https://github.com/zhuanshulz/PGL22G_SOC_Platform
- https://github.com/onendless/SensorHub
- https://github.com/TomProMax/Cortex-M0-in-Pango-FPGA
- https://github.com/redlightASl/ConvKing2022
- https://github.com/JerryYin777/FPGA_Competition-RISC-V_Processor-in-PGL22G
- https://github.com/xiaowuzxc/SparrowRV · https://gitee.com/xiaowuzxc/SparrowRV
- https://gitee.com/liangkangnan/tinyriscv · https://gitee.com/UkiTenzai/tinyriscv
- https://github.com/T-head-Semi/wujian100_open
- https://github.com/riscv-mcu/e203_hbirdv2

**厂商 / 官方**
- http://www.meyesemi.com/ProDetail.aspx?ProId=55 （盘古100Pro+ / MES2L676-100HP / PG2L100H-6IFBG676）
- https://www.pangomicro.com/open/4301.html （PG2L100H开发板/盘古100K，PG2L100H-6IFBG484）
- https://www.pangomicro.com/about/news/company/1921.html （PG2L100H + VexRiscv CNN 论文）
- https://www.pangomicro.com/resources/ip/Memory/ （IP 库，仅渲染出 5 个存储器 IP）
- https://www.pangomicro.com/en/open/4079.html （ALINX AXP110，Logos-2 PG2L100H 开发板）
- https://www.pangomicro.com/sitemap.xml （IP 类别 URL 来源）
