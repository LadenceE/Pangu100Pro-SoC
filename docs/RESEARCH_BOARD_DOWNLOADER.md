# 盘古100Pro+（MES2L676-100HP）下载器 / JTAG 调研报告

调研对象：深圳市小眼睛科技（Meyesemi）**盘古100Pro+** 开发板，板卡型号 **MES2L676-100HP**，主控 **紫光同创 PG2L100H-6IFBG676**（Logos-2，676 封装）。
调研方式：官网/官方手册 PDF 下载 + 文本与原理图图像提取 + 论坛/分销商/B站检索。**凡未找到的均明确写"未找到"，未编造任何引脚或型号。**

---

## 0. 结论速览

| 问题 | 结论 | 置信度 |
|---|---|---|
| 1. 需要哪种下载器？ | **必须外接 JTAG 下载器**（板载无 USB-JTAG）。官方**未捆绑、也未单独销售**下载器产品 | 已验证（板载无）+ 强推断（未捆绑） |
| 2. JTAG 排针引脚 | **J12 简牛座 2.54mm，2×5 = 10 pin**：1=TCK，2=GND，3=TDO，4=3.3V，5=TMS，6/7/8=NC，9=TDI，10=GND | **已验证**（官方硬件手册原理图） |
| 3. 板载 USB-JTAG？ | **没有**。Type-C 仅经 **CP2102** 做 USB 转 UART；JTAG 是独立排针 | **已验证**（官方硬件手册） |
| 4. 教程/教材用什么下载器？ | 官方教程与手册**通篇只用泛称"下载器/JTAG下载器"，从未点名任何型号** | 已验证（负面结论） |
| 5. 紫光同创官方下载器 | **官网无下载器/编程器产品页**。"PGMCable"是**创龙科技**在售的名称（TL-PGMCable） | 已验证（负面）+ 已验证（创龙） |
| 6. Windows 驱动 | PDS 安装时选装 **USB Cable Driver**（紫光/高云/Xilinx 系用 **FTDI 原生驱动**）+ **ParallelPortDriver**（并口驱动） | 部分已验证，见 §6 |

**一句话**：这块板子**不带板载下载器**，必须自备一个 **FTDI 方案、兼容紫光同创 PDS 的 JTAG 下载器**，插到板上 **J12（2×5、2.54mm）** 排针上使用。

---

## 1. 板卡官网页面：配件 / 包装 / 下载器

**URL**：<http://www.meyesemi.com/ProDetail.aspx?Proid=70>

完整抓取（含 HTML）后的结论：

- 参数指标中与调试相关的只有两条：`▲1路USB 转UART`、`▲1路JTAG 接口，用于 FPGA 程序的下载和调试`；产品优势段落写"调试接口：提供JTAG接口和USB转串口接口"。**全页未出现任何下载器型号、配件清单或包装清单。**
- 页面有三个 Tab：`详细内容 / 规格参数 / 产品包装`。**"产品包装" Tab 的内容是空的**（原始 HTML 中该 `<div class="ml_descriptioncon_fy">` 内只有一个空 `<p></p>`）。→ **官网没有公布包装清单**。
- 页面"详细内容"Tab 的 12 张图全部是营销海报（已逐张下载查看：产品主图、PG2L100H 卖点图、核心板图、参数海报等），**无一张含配件/包装清单，也无下载器实物**。

### 1.1 官网产品线里没有"下载器"这个商品

- 分类枚举（`Product.aspx?Typeid=1..11`）覆盖全部产品。**Typeid=8 = "功能模块及配件"**，其下只有 5 件商品：
  1. 《国产FPGA权威设计指南》教材
  2. FMC 扩展子卡
  3. 高速 AD/DA 转换模块
  4. 双目摄像头 OV5640
  5. PMOD 音频输入输出模块
  → **没有下载器、没有下载线**。<http://www.meyesemi.com/Product.aspx?Typeid=8>
- 站内搜索 `下载器`：<http://www.meyesemi.com/ProSearch.aspx?q=下载器> → **结果为空**（返回页只有"搜索结果"标题，无任何商品）。
- `Download.aspx` / `Data.aspx` / `xiazai.aspx` / `DownloadList.aspx` 全部 **302 跳转**，即**该站没有"资料下载"栏目**。
- 全站导航中的"官方商城"直接外链淘宝：<https://shop372525434.taobao.com> 。

> **结论（已验证）**：官网层面，盘古100Pro+ 既不捆绑、也不单独售卖下载器。

---

## 2. JTAG 排针引脚定义（★核心结论，已验证）

### 2.1 官方手册原文

**《盘古100Pro+开发板 FPGA 硬件实验指导手册 V1.2》**（小眼睛科技，2025/1/7，共 61 页）

- 官方社区文档页：<https://szlogicmatrix.com/388.html>
- **PDF 直链**：`https://szlogicmatrix.com/wp-content/uploads/2025/12/教程1_硬件实验指导手册_盘古676系列100Pro开发板.pdf`
- 同一文件在官网服务器（字节完全相同，SHA256 一致）：<http://www.meyesemi.com/upload/202506161418027.pdf>

关键原文：

- 外设资源列表（P18）：
  > `10针2.54mm间距的双排排针口，用于FPGA程序的下载和调试。`  `JTAG接口`
- 核心板（P23，§2.1.2.2.5 JTAG接口）：
  > `MES2L676-100HP核心板正面左上角预留JTAG触点，可在没有底板的情况下调试核心板。FPGA的JTAG信号通过高速板对板连接器与底板JTAG接口相连，用于下载FPGA位流文件或在线调试。`
- 扩展底板（P44，§2.1.3.2.6 JTAG）：
  > `MES2L676-100HP扩展底板上的JTAG接口用于下载FPGA程序或者固化程序到FLASH。在硬件设计上在JTAG信号位置添加了保护二极管来保证信号的电压在FPGA接受的范围，但仍需注意在通电的情况下，应避免插拔jtag接口的操作。`
- 板对板连接器引脚表（P34）中 JTAG 网络（`*` 表示 1.5V 电平）：
  > `119 FPGA_TDO | 120 NC`
  > `117 FPGA_TDI* | 118 R5_G3_19N R5`
  > `115 FPGA_TMS* | 116 R5_G3_22N R6`
  > `113 FPGA_TCK* | 114 R5_G3_22P R7`

### 2.2 原理图给出的确切引脚（已从 PDF 内嵌图像中提取并放大核对）

手册 §2.1.3.2.6 的插图**《JTAG连接座原理图》**（该图在 PDF 第 44 页）明确标注：

- 标题：**`简牛座2.54mm，2*5pin`**
- 元件位号 **J12**，器件型号 **`254_2V10`**（即 2.54mm 间距 2×5 简牛/IDC 座）
- 左侧网络标号自上而下：**`FPGA_TCK`、`FPGA_TDO`、`FPGA_TMS`、（空一行）`FPGA_TDI`**
- 这 4 根线分别接到 **1、3、5、9** 脚；**7 脚悬空**
- 右侧：**2 脚**经竖线并入 **10 脚**后接 GND 符号；**4 脚**接 **A3V3（3.3V）**；**6、8 脚无连线**
- 三只 **4.7K 上拉电阻 R209/R210/R218** 上拉到 A3V3（接在 TCK/TMS/TDI 上）
- 四只 **BAT54S** 保护二极管 **D3/D30/D31/D32** 分别钳位 4 根 JTAG 信号（对应手册正文"添加了保护二极管"）

### 2.3 最终引脚表（**已验证**）

| J12 引脚 | 信号 | 说明 |
|---|---|---|
| 1 | **FPGA_TCK** | JTAG 时钟 |
| 2 | **GND** | 地 |
| 3 | **FPGA_TDO** | JTAG 数据输出（FPGA→下载器） |
| 4 | **A3V3** | 3.3V（JTAG 参考电压 VJTAG/VREF） |
| 5 | **FPGA_TMS** | JTAG 模式选择 |
| 6 | 悬空 NC | — |
| 7 | 悬空 NC | — |
| 8 | 悬空 NC | — |
| 9 | **FPGA_TDI** | JTAG 数据输入（下载器→FPGA） |
| 10 | **GND** | 地 |

> 提取出来的原理图与引脚图已存盘：`research/img_hw/p44_o311_954x751.jpg`（整图）、`research/img_hw/jtag_pwr.png`（右侧电源脚放大）。
>
> **注意**：这个顺序**不是** ARM 标准 2×5 JTAG（ARM 的是 1=VTREF,5=TDI,7=TMS,9=TCK），而是 **Altera/Intel USB-Blaster 风格的顺序**（TCK/GND/TDO/VCC/TMS/…/TDI/GND）。见 §5.3 的旁证。

---

## 3. 板载 USB-JTAG？——**没有**

**已验证（同一本官方硬件手册）**，P43，§2.1.3.2.5 串口：

> `MES2L676-100HP扩展底板上集成了一路USB转串口模块，采用的USB-UART芯片是CP2102，USB接口采用USB TypeC接口，可用USB TypeC线连接到PC端进行串口数据通信。`

配套引脚表：

| 信号 | 描述 | PG2L100H-676 管脚 |
|---|---|---|
| FPGA_UART_RXD | UART 数据输入 | B24 |
| FPGA_UART_TXD | UART 数据输出 | C24 |

→ **板上唯一的 Type-C 只走 UART（CP2102），与 JTAG 无关。** 要下载/固化程序，必须用外置下载器接 J12。

### 3.1 对照：小眼睛科技自家"带板载下载器"的板子长什么样

| 板卡 | 板载下载方案 | 出处 |
|---|---|---|
| **盘古100Pro+（本板）** | ❌ 无；仅 CP2102 UART + J12 排针 | 硬件实验指导手册 P43/P44 |
| 盘古 **PGX-Nano** | ✅ **FT2232HL** 做 USB 转 JTAG，两路 Type-C（一路 JTAG+供电、一路 UART+供电），另预留 J3 外接下载器 | <http://www.meyesemi.com/upload/202506161422200.pdf>（§2.1.3 JTAG接口）；产品页 <http://www.meyesemi.com/ProDetail.aspx?ProId=68> 标题即"板卡合并下载器" |
| 盘古 **PGX-MINI 4K** | ✅ 内置 JTAG 下载芯片（同一颗芯片兼 JTAG 与串口，二者不能同时用） | <http://www.meyesemi.com/upload/202506161422015.pdf> §2.1 JTAG |
| 盘古 **PGX-Lite 7K** | ✅ 内置 JTAG 下载芯片 + 预留外置下载器接口 | <http://www.meyesemi.com/upload/202506161421426.pdf> §2.1 JTAG |
| 盘古 **EU22K** | 官方称"盘古EU22K(**合并下载器**)" | 硬件实验指导手册 P8 |

> 即：小眼睛只在 PGX 系列小板（Nano/Mini/Lite）上做板载下载器；**100Pro+ / 676 系列这类核心板+底板的大板一律靠外置下载器**。

---

## 4. 教程 / 教材里用的下载器叫什么？——**没有型号，只有泛称**

1. **厂商教程**（家长帖）<https://bbs.elecfans.com/archiver/?tid-2478397.html>
   ——《盘古676系列——FPGA 开发工具使用》全文只讲 PDS 安装、License、tap-windows，**未出现任何下载器型号**；仅在两处驱动提示中出现"下载器"：
   > `完成安装后，会提示是否需要安装 USB Cable Driver。安装点击"是"，否则可能导致下载器无法正常使用。`
   > `完成安装后，会提示是否需要安装 ParellelPortDriver。安装点击"是"。`

2. **官方《实验指导手册 V1.2》**（214 页，`http://www.meyesemi.com/upload/202506161415420.pdf`）
   - §1.6.9 下载生成的位流文件 → 只讲 PDS 的 `Tools → Configuration → Scan Device` 扫描 JTAG 链、Program；
   - §1.6.10 上板验证原文：`连接好电源和jtag，然后打开板卡上的电源；`
   - §12.4 实验现象原文：`接入12V1A或2A的电源，连接下载器后，板卡上…`
   → **全程泛称"下载器/jtag"，无型号。**

3. **官方《图像实验指导手册 V1.2》**（`http://www.meyesemi.com/upload/202506161416296.pdf`）每个实验都写 `连接好下载器，电源、HDMI_IN口…然后下载程序。` —— 同样**无型号**。

4. **官方《双Flash代码固化配置》**（`http://www.meyesemi.com/upload/202506161423003.pdf`）：
   > `生成位流文件（.sbit）后，可以把.sbit文件下载到FPGA中，首先将JTAG下载器与PCB板连接并上电…`
   —— 仍是泛称 **"JTAG下载器"**。

5. **《国产FPGA权威设计指南/开发指南》教材**：由紫光同创携手小眼睛科技编写，配套硬件即盘古676系列（<https://bbs.elecfans.com/archiver/?tid-2476934.html>）。我抓到的小眼睛服务器第二份"书稿型"PDF（`http://www.meyesemi.com/upload/202506161417127.pdf`，7.2MB）**文本层是坏的**（字体对象缺失/编码错乱），无法检索其正文是否提到下载器型号 —— 见 §7"未能证实"。

> **结论（已验证的负面结论）**：小眼睛科技的所有公开教程、实验手册、教材配套资料**都没有点名下载器型号**，一律用"下载器/JTAG下载器"泛称。

---

## 5. 卖的是什么下载器？

### 5.1 紫光同创原厂官网：**没有下载器产品**

- 官网首页 <http://www.pangomicro.com/> 与网站地图 <https://www.pangomicro.com/map/> 全量枚举：产品中心只有 **Kosmo / Titan / Logos / Compa 四个芯片家族 + PDS 软件**；资源与技术只有 **软件与license / IP资源 / 微视频 / 大学计划 / 合作伙伴**。**没有"下载器 / 编程器 / Cable / 配件"栏目。**
- PDS 下载页 <https://www.pangomicro.com/resources/software/pds/> 只提供 PDS 安装包（PDS_2022.2-SP6.7.1 等）与 License 申请，**无任何下载器硬件**。
- 官网 `/open/` 页是**方案商产品通告**（例如 ALINX AVP50G 开发板 <https://www.pangomicro.com/open/4265.html>，页面里给的购买渠道是 ALINX 自己的天猫/京东店）。

> **结论（已验证）**：紫光同创原厂**不直销下载器**，"PGMCable"不是紫光同创官网的产品名，而是生态伙伴给"紫光同创 FPGA 用下载器"起的商品名。

### 5.2 "PGMCable"——创龙科技在售（**已验证**）

**创龙科技（Tronlong）紫光同创 PGMCable 下载器**
产品页：<https://www.tronlong.com/productinfo261.html>（分类"仿真工具 → 下载器"，该类目下并列 **Xilinx DLC10 / 紫光同创PGMCable / 安路AL-LINK**）
规格书 PDF：`https://www.tronlong.com/upload/download/TL-PGMCable下载器规格书.pdf`

从产品页与规格书提取到的信息：

- 名称/订购型号：**TL-PGMCable**（"紫光同创PGMCable下载器"）
- 调试软件：**Pango Design Suite (PDS)**；适配平台：**Titan-2、Logos-2、Logos**
- 操作系统：Win7、Win10 等
- 机械尺寸：68mm × 45mm × 18.5mm
- **发货清单**：TL-PGMCable 下载器 ×1、USB 数据线 ×1（赠品）、**14pin 2.0mm 间距排线 ×1**（赠品）、下载器用户手册 ×1
- 规格书 5 引脚定义图为图 3，我已从 PDF 内嵌图像中提取还原（见下）

**TL-PGMCable 侧 14-pin（2.00mm 间距）引脚定义（已从规格书图 3 还原，已验证）**：

| PIN | PIN NAME | PIN | PIN NAME |
|---|---|---|---|
| 2 | **VJTAG** | 1 | GND |
| 4 | **TMS** | 3 | GND |
| 6 | **TCK** | 5 | GND |
| 8 | **TDO** | 7 | GND |
| 10 | **TDI** | 9 | GND |
| 12 | NC | 11 | GND |
| 14 | NC | 13 | GND |

（连接器外形图标注 `2.00 mm` 排距、`0.50 mm` 针；奇数脚全为 GND，偶数脚为信号。）

> ⚠️ **重要不一致**：PGMCable 的线是 **14pin / 2.0mm**，而盘古100Pro+ 板端 J12 是 **10pin / 2.54mm**。**两者不能直插**，需要转接（或使用带 2×5 2.54mm 头的兼容下载器/转接线）。
> ⚠️ 规格书 PDF 的文本层存在**字序错乱**（例：把 TL-PGMCable 抽成 "TL-GMCPable"），其中"…**免装驱动**…"字样**不确定**（页面版本未提"免驱"），故本报告不把"免驱"当作已验证结论。

### 5.3 其他在售的"紫光同创可用"下载器（旁证）

| 产品 | 关键信息 | 出处 |
|---|---|---|
| **ALINX AL232** | 商品名直译即"**Platform Cable USB Blaster for PANGOMICRO FPGA** JTAG Program Download" —— 用 **USB-Blaster 方案**给紫光同创 FPGA 下载 | <https://en.alinx.com/Product/Add-on-Modules/AL232.html>、京东 <https://ic-item.jd.com/100061119040.html> |
| **正点原子 PTD05 下载器** | 京东套餐名："正点原子FPGA开发板PGL22G国产紫光同创Logos系列 **主板+PTD05下载器**+4.3英寸RGB屏" → 说明正点原子用 PTD05 给紫光同创 FPGA 下载 | <https://ic-item.jd.com/10065825434341.html> |
| **芯路恒 5合1 下载器** | 可切换到"**紫光模式**"；官方问答明确：**"下载器侧面的排针接口是按照 Altera 的标准顺序和规格引出的"**，并解释"**紫光大部分[开发板]都是和Altera的接口标准和引线顺序一致**" | <https://corecourse.cn/archiver/?tid-29664.html> |

> 这三条独立旁证共同支持 §2.3 的推断：**盘古100Pro+ 的 J12 走的是 Altera USB-Blaster 那一套 10-pin 顺序**，因此市面上"USB-Blaster 兼容 / 紫光模式"的下载器在物理与信号上都对得上。

---

## 6. Windows 驱动：USB Cable Driver 与 ParallelPortDriver

### 6.1 PDS 安装过程中的两个驱动提示（**已验证**，两个独立来源）

**来源 A：小眼睛科技官方《软件工具指南-PDS安装指导手册》**
文档页 <https://szlogicmatrix.com/824.html>；PDF 直链 `https://szlogicmatrix.com/wp-content/uploads/2026/01/软件工具指南-PDS安装指导手册.pdf`（11 页）
原文（PDF 抽取）：
> `（11）完成安装后，会提示是否需要安装USB CableDriver。安装点击"是"，否则可能导致下载器无法正常使用。`
> `（15）完成安装后，会提示是否需要安装ParellelPortDriver。安装点击"是"。`
> `（16）点击"是"进行并口驱动程序安装。`

**来源 B：电子发烧友厂商教程** <https://bbs.elecfans.com/archiver/?tid-2478397.html>（同样的 USB Cable Driver / ParellelPortDriver 提示，文字略有差异："ParellelPortDriver"）

### 6.2 这两个驱动到底是什么

- **USB Cable Driver = FTDI 原生驱动（D2XX/CDM 系）**。
  旁证（**已验证**）：芯路恒在《5合1下载器使用常见问题说明》中明确写道：
  > `易灵思的下载器设备和高云\紫光\Xilinx的是相同的，物理上是用的同一种方案，但是易灵思用的是libusb的驱动，而`**`高云\紫光\Xilinx用的是ftdi原生驱动`**`，这就导致如果您电脑之前装了易灵思驱动后，高云\紫光\Xilinx软件会检测不到下载器。`
  （<https://corecourse.cn/archiver/?tid-29664.html>）
  即：**紫光同创的下载器在 PC 侧走 FTDI 原生驱动**（这也解释了为什么易灵思 libusb 驱动与紫光/高云/Xilinx 驱动会互相冲突）。
- **交叉印证**：小眼睛科技自家带板载下载器的 PGX-Nano 用的正是 **FT2232HL**（FTDI 芯片）做 USB 转 JTAG（§3.1），PDS 必须通过 FTDI 驱动与之通信 → USB Cable Driver 必然是 FTDI 驱动。
- **ParallelPortDriver = 并口（LPT）下载电缆驱动**，服务于老的并口下载线，与本品所用的 USB 下载器**无关**；它只是 PDS 安装包里一并提供的遗留组件（中文界面对应"并口驱动程序"）。手册/教程均未说明它对应任何具体第三方驱动框架。
- **手动补装方式**（第三方论坛，**已验证可读**）：芯路恒《紫光同创FPGA下载器驱动安装说明》：
  > `（1）下载附件里面的drivers.rar文件夹 （2）解压并运行其中的"dpinst-amd64.exe"文件 （3）点几下下一步。就自动安装好啦`
  <https://corecourse.cn/archiver/?tid-29460.html> —— `dpinst-amd64.exe` 是 Windows **DPInst** 驱动安装器（FTDI CDM 驱动包惯用），进一步支持"FTDI 驱动"的判断。
- **安装路径**（**UNCERTAIN，仅搜索引擎摘要级证据**）：CSDN 文章摘要称 PDS 2022.2 安装后
  > `需选择性安装USBCableDriver和ParallelPortDriver驱动（路径分别为\driver\dp-chooser.exe和\parellel_driver\Win32\InstallDriver.exe）`
  来源（摘要）：<https://blog.csdn.net/wangjie36/article/details/161279902>
  ⚠️ 我**无法直接打开该文正文**（正文请求返回 HTTP 521，镜像取回的是另一篇内容），且 `parellel_driver` 的拼写错误与紫光官方 `ParellelPortDriver` 的错误拼写一致，看起来像真实 PDS 目录名，但**未经我本人直接验证**，故列为不确定。
- **附加：License 用的 tap-windows**（与下载器无关）：教程要求安装 tap-windows 生成虚拟网卡，并把网卡 MAC 改成 License 文件名后缀字符串。来源同 §6.1 两个链接。

---

## 7. 未能证实 / 未找到的部分（明确声明）

1. **官方从未公布过"本板需配 XX 型号下载器"**。所有官方文档只有"下载器/JTAG下载器"泛称（§4）。
2. **是否捆绑下载器**：官网商品页"产品包装"Tab 为空、配件分类无下载器、站内无下载器商品 —— 这些都是**强证据表明不捆绑**，但我**没有找到一句明说"不含下载器/需另购"的官方文字**，因此"不捆绑"定为**强推断**而非直接验证。
3. **淘宝店铺内容无法读取**：<https://shop372525434.taobao.com> 与商品页 <https://h5.m.taobao.com/awp/core/detail.htm?ft=t&id=694482461265>（该商品 ID 来自厂商在电子发烧友的官方帖 <https://bbs.elecfans.com/archiver/?tid-2476934.html>，即盘古100Pro+ 的官方淘宝链接）在 curl 下只返回 JS 壳；`h5api.m.taobao.com` 详情接口返回 `RGV587_ERROR::SM`（反爬/需登录）。**因此无法核实淘宝"套餐/SKU"里是否含下载器。** 这是本报告最大的证据缺口。
4. **B 站开箱视频无法观看**：小眼睛半导体官号确有开箱视频 —— **BV1PUNBepEGZ《盘古676系列|盘古100Pro+开发板(型号MES2L676-100HP)》**（<https://www.bilibili.com/video/BV1PUNBepEGZ>，发布于 2025-02-11），描述即为开箱演示；**BV1wnPLeJEDj** 为盘古200Pro+开箱。视频页无字幕（`subtitles: []`），我无法观看画面确认箱内清单。相关：官号视频《国产FPGA入门必备…盘古PGX-MINI 4K，**板卡集成下载器**，一键式便捷操作》（<https://space.bilibili.com/507416742>）。
5. **《国产FPGA权威开发指南》教材正文不可检索**：`http://www.meyesemi.com/upload/202506161417127.pdf`（7.2MB）字体对象缺失、文本层错乱（GBK/GB18030/UTF-16 解码均失败），**无法确认教材是否点名下载器**。
6. **ALINX AXP100B《Logos-2 FPGA 开发平台用户手册》**（<http://www.alinx.com/public/upload/file/AXP100B_UG.pdf>）被 ALINX 的 JS 反爬拦截，未能读取。
7. **PGMCable 是否"免驱"**：规格书文本层错乱，存在"…并免装驱动…"字样但不确定（§5.2）。
8. **PGMCable / Pango 下载器的 USB VID/PID**：**未找到**任何可靠来源。

---

## 8. 给使用者的实操结论（据以上证据）

1. 盘古100Pro+ **必须自备外置 JTAG 下载器**；板上的 Type-C 只能当串口用（CP2102，115200 等常规波特率），**不能用来烧程序**。
2. 下载器接到 **J12（2×5、2.54mm 简牛座）**，按 §2.3 的引脚表接线；若买的是创龙 TL-PGMCable（14pin/2.0mm），**需要 14→10 转接**，重点核对：TCK、TDO、TMS、TDI、GND、3.3V 六根。
3. 优先选 **FTDI 方案**、且明确支持 **PDS / 紫光同创** 的下载器（例：创龙 TL-PGMCable、ALINX AL232、正点原子 PTD05、芯路恒 5合1 的紫光模式）。**不要**用只支持 Xilinx/Altera 自家软件的纯原厂线（软件层面不认）。
4. Windows 上装 PDS 时**务必点"是"安装 USB Cable Driver**（否则"下载器无法正常使用"）；ParallelPortDriver 可装可不装。
5. 下载流程（官方手册 §1.6.9）：PDS → `Tools → Configuration` → `Scan Device` 扫 JTAG 链 → 选中器件右键 `Program` 载入 `.sbit`；固化到 Flash 则先 `ConvertFile` 生成 `.sfc`，再 `Scan Outer Flash` → `Program`。
6. 若只需调试核心板（无底板）：核心板**正面左上角预留 JTAG 触点**，可在无底板情况下调试（官方硬件手册 §2.1.2.2.5）。

---

## 附录 A：本次调研下载并解析的官方资料（可直接引用）

| 文档 | 直链 |
|---|---|
| 盘古100Pro+ FPGA **硬件**实验指导手册 V1.2（61 页，含 JTAG 原理图） | `https://szlogicmatrix.com/wp-content/uploads/2025/12/教程1_硬件实验指导手册_盘古676系列100Pro开发板.pdf` ＝ <http://www.meyesemi.com/upload/202506161418027.pdf> |
| 盘古100Pro+ **实验**指导手册 V1.2（214 页，通用+教材例程） | <http://www.meyesemi.com/upload/202506161415420.pdf> |
| 盘古100Pro+ **图像**实验指导手册 V1.2 | <http://www.meyesemi.com/upload/202506161416296.pdf> |
| 《双Flash代码固化配置》（含"JTAG下载器"用法） | <http://www.meyesemi.com/upload/202506161423003.pdf> |
| **软件工具指南-PDS安装指导手册**（USB Cable Driver / ParallelPortDriver） | `https://szlogicmatrix.com/wp-content/uploads/2026/01/软件工具指南-PDS安装指导手册.pdf` |
| 盘古 PGX-Nano 硬件使用手册（FT2232HL 板载 USB-JTAG） | <http://www.meyesemi.com/upload/202506161422200.pdf> |
| 盘古 PGX-MINI4K / PGX-Lite7K 硬件使用手册（内置 JTAG 下载芯片） | <http://www.meyesemi.com/upload/202506161422015.pdf> ／ <http://www.meyesemi.com/upload/202506161421426.pdf> |
| 创龙 TL-PGMCable 规格书（14pin 引脚定义图） | `https://www.tronlong.com/upload/download/TL-PGMCable下载器规格书.pdf` |

> 说明：小眼睛官网 `http://www.meyesemi.com/upload/` 下的资料**只走 HTTP**（HTTPS 连接失败）；上述 `upload/2025…pdf` 文件名是上传时间戳。我通过时间戳枚举在 `202506161414482`–`202506161426147` 区间内共发现 20 份官方 PDF（覆盖盘古各系列手册、EtherCAT 指南、模组手册等）。

## 附录 B：关键本地留档（本次生成）

- `research/img_hw/p44_o311_954x751.jpg` — 官方手册《JTAG连接座原理图》原图（J12 / 254_2V10 / 2×5 2.54mm）
- `research/img_hw/jtag_pwr.png` — 放大图：2 脚与 10 脚接 GND、4 脚接 A3V3、6/8 脚 NC
- `research/img_hw/jtag_labels2.png` — 放大图：网络标号 FPGA_TCK / FPGA_TDO / FPGA_TMS / FPGA_TDI 顺序
- `research/img_cable/pinout.png` — TL-PGMCable 14pin（2.0mm）引脚定义表原图
- `research/hw.txt`、`research/t_manual.txt` — 官方硬件/实验手册全文文本抽取
