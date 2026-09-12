# 盘古100Pro+ / MES2L676-100HP（PG2L100H-6IFBG676）开发环境调研报告

> 调研范围：下载器 / Windows 与 Linux 烧录工具 / 位流格式 / PDS 工具链 / RISC-V 参考工程
> 标注约定：**✅ 已验证**（有一手 URL）｜**⚠️ 推断**（由已验证事实推出，非文档原文）｜**❌ 未找到/否定**

## 主要一手来源

| 来源 | URL |
|---|---|
| 官方硬件手册《盘古100Pro+开发板FPGA硬件实验指导手册 V1.2》 | https://szlogicmatrix.com/wp-content/uploads/2025/12/教程1_硬件实验指导手册_盘古676系列100Pro开发板.pdf |
| 同上（厂商 upload 镜像，字节一致） | http://www.meyesemi.com/upload/202506161418027.pdf |
| 官方《FPGA&CPLD的下载与固化 v1.1》 | https://szlogicmatrix.com/wp-content/uploads/2026/01/软件工具指南-FPGACPLD的下载与固化_v1.1.pdf |
| 官方《【紫光同创PG2L100H】双Flash代码固化配置》 | http://www.meyesemi.com/upload/202506161423003.pdf |
| 官方《PDS安装指导手册》 | https://szlogicmatrix.com/wp-content/uploads/2026/01/软件工具指南-PDS安装指导手册.pdf |
| 官方《PDS快速使用手册》 | https://szlogicmatrix.com/wp-content/uploads/2026/01/软件工具指南-PDS快速使用手册.pdf |
| Pango《Fabric Configuration User Manual》 | https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt |
| Pango《PDS 2023.2-SP1 Release Notes》 | https://archive.org/download/pango-micro/PDS_2023.2_SP1Release_Notes_microterra_djvu.txt |
| Pango《Logos2 Configuration UG040005 V1.3》 | http://pangomicro.com/en/uploads/69345021_1729131793.pdf |
| Pango《Logos 系列 FPGA 配置 UG020005》 | https://archive.org/download/pango-micro/Logos%20系列%20FPGA%20配置（configuration）用户指南_djvu.txt |

---

## 1. 下载器

**结论：盘古100Pro+ 没有板载 USB-JTAG，必须外接 JTAG 下载器。**

### ✅ 已验证

- 官方硬件手册原文：「JTAG 接口：**10 针 2.54mm 间距的双排排针口**，用于 FPGA 程序的下载和调试。」
- 同一手册：「USB 转串口 *1 …… USB-UART 芯片是 **CP2102**，USB 接口采用 **USB Type C** 接口」→ **Type-C 仅串口**（FPGA_UART_RXD=B24 / TXD=C24），不能烧程序。
- 核心板「正面左上角预留 JTAG 触点」，可无底板调试。
- 官方配件分类（Typeid=8）只有教材/FMC 子卡/AD-DA/OV5640/PMOD 音频；站内搜索「下载器」0 结果 → **不捆绑、不单卖**。
- 对照：同厂 **PGX-NANO 用 FT2232HL 做板载 USB-JTAG**（http://www.meyesemi.com/ProDetail.aspx?Proid=68 ）；**盘古EU22K「集成下载器芯片」**（Proid=63）。100Pro+ 大板两样都没有。

### ✅ JTAG J12 引脚定义（位号 J12，型号 254_2V10，「简牛座 2.54mm，2*5pin」）

| 脚 | 信号 | 脚 | 信号 |
|---|---|---|---|
| 1 | FPGA_TCK | 2 | GND |
| 3 | FPGA_TDO | 4 | A3V3 (3.3V) |
| 5 | FPGA_TMS | 6 | NC |
| 7 | **NC** | 8 | NC |
| 9 | FPGA_TDI | 10 | GND |

另有 4.7K 上拉 R209/R210/R218 → A3V3，**BAT54S** 保护二极管 D3/D30/D31/D32。
（该引脚表由两条独立调研路径各自从官方原理图图片逐脚核对，结论一致。）
⚠️ 该顺序是 **Altera USB-Blaster 风格**（芯路恒：「紫光大部分开发板都和 Altera 的接口标准和引线顺序一致」），**不是** ARM 标准 2×5。

### ✅ 电缆命名（紫光同创原厂）

官方 Fabric Configuration 手册：「Support **Pango USB Cable I**, **Pango USB Cable II**, **Pango Parallel Cable I** download cables」。
Pango USB Cable II 官方说明书特性：15 Mb/s、USB2.0 HS/FS、支持 **IEEE1149.1 (JTAG)** 与 **IEEE1532**、支持 24/32bit SPI Flash、**Mini-USB** 线、适用 Pango 全系列 —— https://bbs.16rd.com/forum.php?mod=viewthread&tid=596121

### ✅ 第三方兼容线

- **创龙 TL-PGMCable**（「PGMCable」是创龙商品名，原厂无此产品页）：适配 Titan-2/Logos-2/Logos，Win7/Win10，**免装驱动**，15Mbps，支持 PGL25G/PGL50G/**PG2L100H**。14pin 2.0mm 引脚：**2=VJTAG, 4=TMS, 6=TCK, 8=TDO, 10=TDI, 12/14=NC, 奇数脚全 GND**。https://www.tronlong.com/productinfo261.html
- ⚠️ **PGMCable 是 14pin/2.0mm，板端 J12 是 10pin/2.54mm ⇒ 不能直插，需转接。**
- 其他：ALINX **AL232**（英文品名 "Platform Cable USB Blaster for PANGOMICRO FPGA"）、正点原子 **PTD05**、芯路恒 5 合 1 的「紫光模式」。

### ✅ Windows 驱动

PDS 安装时会提示装 **USB Cable Driver**（「否则可能导致下载器无法正常使用」）+ **ParellelPortDriver**（并口驱动，与 USB 线无关）。
**USB Cable Driver = FTDI 原生驱动**（芯路恒：「高云\紫光\Xilinx 用的是 ftdi原生驱动」，https://corecourse.cn/archiver/?tid-29664.html ；交叉印证：PGX-Nano 板载即 FT2232HL）。手动补装 `dpinst-amd64.exe`。
⚠️ UNCERTAIN：`\driver\dp-chooser.exe`、`\parellel_driver\Win32\InstallDriver.exe` 仅有搜索引擎摘要级证据。

### ❌ 否定

- **openFPGALoader 不支持紫光同创**（README 仅列 Xilinx/Altera/Lattice/Gowin/Efinix/Anlogic/Cologne Chip）→ Linux 下无开源第三方烧录方案。
- 淘宝反爬（官方商品 id=694482461265，h5api 返回 RGV587_ERROR::SM），**套餐是否含下载器无法核实**。

---

## 2. Windows 烧录工具

### ✅ 名称与位置

**不叫 "Pango Programmer"**（"programmer" 在 23 份官方 PDF 全文中 0 命中）。官方名 **Fabric Configuration**（PDS 组件名 **Configuration**，缩写 **CFG**），市场名 **Pango Configuration**。
可执行文件 **`cdt_cfg.exe`**（GUI+CLI），位于 **`<PDS安装根>\bin\`**（例如 `C:\pango\PDS_2021.1-SP7.1\bin\cdt_cfg.exe`）；终端版 **`cdt_cfg_shell.exe`**；JTAG 服务 **`cdt_js`**。
`...\programmer\bin\` 路径**被否定**。

### ✅ 厂商官方流程（小眼睛科技《FPGA&CPLD的下载与固化 v1.1》2024/09/24）

**SRAM 下载**：生成 .sbit → JTAG 下载器接板并上电 → 菜单 **【Tools】→【Configuration】** → **【Scan Device】** → 加载 .sbit → 选中器件右键 **【Program】** → 出现 `COMMAND[Program] execute successfully..` 即完成。

**SPI Flash 固化**：**必须先把 .sbit 转成 .sfc** → 菜单 **【Operations】→【Convert File】→ Generate Flash Programming File** → 选 Flash 厂家/型号 + .sbit → OK。
然后选中器件右键 **【Scan Outer Flash】** → 选 .sfc → Open → 右击 **【Outer Flash】→【Program…】**。
不支持的自定义 Flash 需先经 **Operations → Flash Operator** 添加厂商/系列/ID（ID 由 Scan Outer Flash 扫出，如 0xb4018）。

### ✅ 双启动 / 远程升级

- Fabric Configuration「**Generate Multi Revision File**」支持：**SPI Upgrade Data Stream（远程升级）**、**BPI Upgrade Data Stream**、**Multi Boot Data Stream（仅 Logos/Logos2/Titan2）**、Multi Function Data Stream（仅 Logos）、Master Auto And Dual Boot（仅 Compact）。最多合并 4 条数据流。
- 启动模式：**Master Auto Mode**（主自加载，从内嵌 Flash）/ **Master SPI Mode**（从外部 SPI Flash）/ **None**；并有 **Dual Boot Mode = Disable(default)/Dual boot** 选项。
- Logos 系列配置手册（UG020005）：「Logos 系列 FPGA 支持 Master SPI 和 Master BPI 接口的**远程升级**。远程升级时，用户逻辑通过通信协议（例如 TCP/IP、PCI、UDP、UART 等）或专有接口从远端接收位流」→ 程到内部或外部 Flash。
- 多启动（Multi-boot）机制：Flash 最少存 2 套位流，位流 0 为**黄金位流**，起始地址 0；错误触发回退（**器件 ID 错 / CRC 错 / 看门狗超时**）；需开看门狗；用 **IRSTCTRLR / IRSTADRR** 寄存器指定热启动地址。
- ✅ **盘古100Pro+ 官方例程第 38 条即「基于 FPGA 双启动的远程升级模块」**（http://www.meyesemi.com/ProDetail.aspx?Proid=70 ）。

### ✅ CLI（存在，且完整）

- `cdt_cfg.exe --help`
- `cdt_cfg.exe -ip 127.0.0.1 -port 65420 -file X.tcl`（shell 模式不显示 GUI，可指向**远程主机**）
- `cdt_cfg.exe -file test.tcl -args { D:/a.sbit }`（Tcl 内 `%s` 占位符顺序替换）
- Tcl 命令集：`cfg_connect / cfg_add_device / cfg_program / cfg_verify / cfg_readback / cfg_flash_* / cfg_jtag_flash_* / cfg_load_dir / cfg_program_user_efuse` …（`cfg help` 自省）；Debugger 侧 `dbg_*`
- PDS 主程序：`pds.exe -project X.pds -run gen_bit_stream`；`-run` 取值 compile / synthesize / dev_map / pnr / report_timing / report_power / gen_netlist / gen_bit_stream

---

## 3. Linux 烧录工具

### ✅ 已验证

- **Linux 版存在且可下载**：官网下载页列出 `PDS_2022.2-SP6.7-ads-CentOS7.3-x64`（2413.26M，2025-06-19）；英文站还有 `PDS_2024.2-SP2-EN-ads-CentOS7.3-x64`、`2025.2-SP3`。
  下载中心：https://www.pangomicro.com/resources/software/pds/ ｜ https://www.pangomicro.com/en/resources/software/pds/
  （`http://www.pangomicro.com/download/` **是 404**。）
- **命名规则**：`PDS_<年>.<发布>-<SP>-ads-<OS><版本>-x64.tar.gz`（**不是** `Pango_Design_Suite_linux_*.tar.gz`）。Linux 构建为 **CentOS7.3-x64**（2022.2）或 **RHEL6.6-x64**（更早）。
- ★ **免登录直链**（已验证 HTTP 200，**2,530,495,014 字节**）：
  https://www.pangomicro.com/uploads/soft/PDS/PDS_2022.2-SP6.7.1-ads-OW/CentOS-64bit/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64.tar.gz
  （更新的 2024.2-SP2 / 2025.2-SP3 走 `/api/member/dow_key?id=…`，**需登录**。）
- 官方支持平台：**CentOS7.4+/8+、RHEL7.4+/8+**（PDS 2023.2 Release Notes）。
- **PDS 主程序 CLI**：`pds -continue -project led_PGL22G.pds -run gen_bit_stream`；**`pds_shell -project led_PGL22G.pds -run gen_bit_stream`**（无 UI，可综合+生成位流，适合 CI）。GUI 需 `export QT_QPA_PLATFORM=vnc` + VNC。http://www.openedv.com/forum.php?mod=viewthread&action=printable&tid=350599
- **Linux 烧录工具链 = PDS `bin/` 下的一组进程，而不是单个 "pango_programmer"**：

| 程序 | 作用 |
|---|---|
| **`cdt_js`** | **JTAG 下载服务**（TCP/IP）。`cdt_js --port 65420`、`cdt_js --help`；**2025.2 默认端口改为 65425** |
| **`cdt_cfg`** | **Fabric Configuration（编程器）** GUI + Tcl 控制台；无头 CLI `cdt_cfg -file script.tcl` / `-ip` / `-port` / `-args` |
| **`cdt_cfg_shell`** | Fabric Configuration 的 Tcl 终端模式 |
| **`cdt_dbg`** | Fabric Debugger（在线逻辑分析仪 / ILA） |

  Windows 下同名带 `.exe`；Linux 版 Configuration 在官方手册中被明确记载。
- **编程脚本化**：`cfg_*` Tcl 命令（`cfg_connect` / `cfg_scan_chain` / `cfg_assign_file` / `cfg_program` / `cfg_jtag_flash_program` / `cfg_verify` …）。
- **Fabric Configuration 手册明写**：「Execute under the console of Configuration software (**including Windows version and Linux version**)」。
- **License 绑定网卡 MAC**：Docker 中须用 `--mac-address` 对齐授权机 MAC → 这解释了厂商教程为何要用 TAP-Windows 改虚拟网卡 MAC。
  ⚠️ TAP-Windows + MAC `00e2698e2618` 是**社区做法而非官方机制**；社区反馈新版 PDS 可能已改 License 机制。

### ★★ `99-zpangodevices-udev.rules` 原文 + VID:PID【已验证，一手解包】

**取证方式**：实际下载并解包官方 Linux 安装包（2,530,495,014 字节 / 53,690 条目），
**SHA256 = `d7e00eadd36ce24b1ccef778af6117f6c4a0dcde26ee871a94ef281ba2ec8b92`**，与 AUR `.SRCINFO` 登记值逐字节一致（https://aur.archlinux.org/cgit/aur.git/plain/.SRCINFO?h=pango-design-suite-bin ）→ 确为官方原物。
文件路径：`./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/99-zpangodevices-udev.rules`（1746 字节）。**生效的只有 2 行**：

```udev
# This udev rules file is used to support pango usb device under CentOS 7.2 1511
# to prevent using root privilege to start JTAG Server
# First put the usbserial and ftdi_sio module into system module blacklist file, and then reboot your system.
# Then put this file to /etc/udev/rules.d and then run:
# 'sudo udevadm control --reload' to take effect.
# ... (以下被注释掉的旧规则略)

# The following udev rules support all Pango USB Cable using FTDI FT2232H
# Only vendor id and model id are needed to match
ACTION=="add", ENV{DEVTYPE}=="usb_device", ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010", GROUP="users", MODE="0666"

# For Pango Parallel Cable
ENV{SUBSYSTEM}=="ppdev", ENV{DEVNAME}=="/dev/parport*", GROUP="users", MODE="0666"
```

**★ USB VID:PID = `0403:6010`（FTDI FT2232H 出厂默认，紫光未使用自定义 PID）。** 三条独立证据：
1. **udev 原文**（最强）：`ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010"`，注释明写 *"support all Pango USB Cable using FTDI FT2232H"*；并口电缆走 `SUBSYSTEM=="ppdev"` / `/dev/parport*`。
2. **驱动是 FTDI D2XX**：包内 `driver/` 只有 `libftd2xx.a`、`libftd2xx.so.1.3.6`、`libftd2xx.txt`。社区实测 `cdt_cfg` 打开线缆时日志显示 **"D2XX DLL"**、选中 **"USB Cable II"**、IDCODE `0x00603899`。
3. **第三方实现**：`pango-mcp` 裸机层注明 cable 是 2 通道 FT2232，由 `ftd2xx.dll` 直接暴露；JTAG 引脚 = FT2232 MPSSE 低字节 **AD0=TCK, AD1=TDI, AD2=TDO, AD3=TMS**。

⚠️ **因用标准 `0403:6010`，同机其它 FT2232H 无法靠 VID:PID 区分** → **建议只插一根下载线**（pango-mcp 因此不按 VID/PID 过滤，改用 `FT_Open(index)`）。

### ★ 是否需要 root：分两阶段【已验证】

**(a) 安装阶段需要 root。** 官方 `install.sh` 开头即：
```bash
if [ $UID -ne 0 ]; then echo "ERROR: Change your privilege to user ROOT!"; exit 1
```
root 阶段做三件特权事：
1. `driver/libftd2xx.*` → `/usr/local/lib`（`chmod 0755 libftd2xx.so.1.3.6` + 软链 `libftd2xx.so`）；
2. `99-zpangodevices-udev.rules` → **`/etc/udev/rules.d/`** + `udevadm control --reload`；
3. **把 `usbserial` 和 `ftdi_sio` 加入内核模块黑名单**（写 `/etc/modprobe.d/blacklist.conf` 或 `/lib/modprobe.d/dist-blacklist.conf` 或 `/etc/modprobe.d/50-blacklist.conf`）并 `rmmod`。
   ⇒ **第 3 点是关键坑**：不屏蔽内核自带 `ftdi_sio`，它会抢占 FT2232H，专有 D2XX 驱动无法工作。
   脚本还会 `chmod -R 777 <PDS>/bin`（安全上值得注意）。卸载：`rm -f /usr/local/lib/libftd2xx*`。

**(b) 运行阶段不需要 root** —— 这正是 udev 规则的目的（文件首行注释：*"to prevent using root privilege to start JTAG Server"*）。
- `MODE="0666"` ✅ 用了｜`GROUP="users"` ✅ 用了（CentOS/RHEL 默认用户组）
- `GROUP="plugdev"` ❌ **未用**（Debian/Ubuntu 习惯）｜`TAG+="uaccess"` ❌ **未用**

旁证：AUR 打包者 `pango-design-suite-bin` 必须把 `users` 换成 Arch 存在的组（`sed -i 's|users|uucp|g' .../99-zpangodevices-udev.rules`），装完 `udevadm control --reload; udevadm trigger`。
⚠️ **推断**：Ubuntu 上 `users` 组通常无实际登录用户，真正生效的是 `MODE="0666"`（对本机所有用户开放）。

### ✅ 可执行落地步骤

```bash
# 1) 下载 + 校验（2.53GB）
curl -L -o pds.tar.gz \
 https://www.pangomicro.com/uploads/soft/PDS/PDS_2022.2-SP6.7.1-ads-OW/CentOS-64bit/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64.tar.gz
sha256sum pds.tar.gz   # d7e00eadd36ce24b1ccef778af6117f6c4a0dcde26ee871a94ef281ba2ec8b92
tar -xzf pds.tar.gz && cd PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64

# 2) 装驱动（一次性，需 root；提示 "Install USB Cable Driver or not(y or n)" 输入 y）
sudo ./install.sh
sudo reboot            # udev 文件注释要求先加黑名单再重启

# 3) 验证（普通用户即可）
lsusb | grep 0403:6010
ls /etc/udev/rules.d/99-zpangodevices-udev.rules

# 4) 编程
cd <PDS>/bin
./cdt_js --port 65420 &        # 常驻 JTAG Server（2025.2 用 65425）
./cdt_cfg -file program.tcl    # 或 ./cdt_cfg_shell 进 Tcl 终端
```

最小 Tcl 流程：
```tcl
cfg_set_tcl_break -flag true
cfg_connect -ip 127.0.0.1 -port 65420
cfg_scan_chain
cfg_assign_file -file design.sbit -device_index 0
cfg_program -device_index 0        ;# 成功打印 "The done bit is 1"
cfg_disconnect
cfg_close
```
从 Linux `bin/cdt_cfg` 二进制 `strings` 直接提取到的 CLI 格式串：`-ip` / `-port` / `-file` / `-args {…}`（替换 tcl 中 `%s`）/ `-device_index` / `-mode` / `-clock_mode`；`cdt_js --port` / `--help`。共约 **85 条 `cfg_*`** 命令。
⚠️ 架构要点：**`cdt_js` 独占持有 USB Cable**，`cdt_cfg` 只能通过 TCP/IP 连它。
License 服务器在 `<PDS>/bin/PCL/bin/`（`lic_server`/`lic_tool`/`lic_manager`），含 systemd 单元 `<PDS>/bin/PCL/pango.service`。

### ❌ 未找到（明确声明）

- **未找到**任何 Pango **自定义 VID/PID**（用的就是 FTDI 默认 `0403:6010`）。
- **未找到** `PGMCable` 这个驱动名（驱动即 FTDI D2XX）。
- **未找到** `usb.ids`（http://www.linux-usb.org/usb.ids ，25705 行）中的 Pango 厂商条目。
- **未找到** 2024.2 / 2025.2 的免登录直链（试了 `-OW/CentOS-64bit/`、`-OW/`、`PDS_EN/`、`pds/` 等 5 种变体全 404）。
- **未找到** `programmer.sh` / `pds_programmer.sh`（包根目录只有 `install.sh` 一个脚本）。
- **未找到**任何基于 libusb/libftdi/pyftdi 的开源 Pango 编程器；**未找到**任何独立的 Pango `.sbit` 位流解析/生成开源实现。
- 该 udev 文件**在公网无任何已索引副本**：DuckDuckGo 对 `"99-zpangodevices-udev.rules"` 返回 "No results found"；Sourcegraph `matchCount: 0`；grep.app 被 Vercel 拦截；gitcode/Gitee 无结果；变体名 `99-pangodevices-udev.rules`、`zpango`、`z-pango` 均无存在证据。
  ⇒ **本报告的解包结果是该文件目前唯一的权威公开内容。**
- ✅ 已验证否定：**openFPGALoader 完全无 Pango 支持**（cable 与 FPGA 兼容列表、`doc/vendors/`（仅 7 个厂商 rst，无 pango.rst）、GitHub issues 均 0 提及）。
- ✅ **第三方 Linux/开源烧录方案实质只有** https://github.com/Renkos1/pango-mcp —— 驱动 PDS 全流程的 MCP server；其裸机 FT2232 MPSSE 路径**仅限 Windows**（`ctypes.WinDLL` 调 `ftd2xx.dll`），Linux 下仍须走官方 `cdt_js`/`cdt_cfg`。
- ✅ **PDS Lite 不支持 PG2L100H**：官网写「支持 Logos 系列 **PGL50H 及以下**规模所有器件；支持 Compa 系列 PGC10KD 及以下」，且只有 win64 版 → PG2L100H 必须用**完整版 PDS + 申请 License**。https://www.pangomicro.com/resources/software/pdslite/
- ✅ **AUR 有现成包**：`pango-design-suite-bin`（https://aur.archlinux.org/packages/pango-design-suite-bin ），其 PKGBUILD 把 udev 规则里的 `users` 组替换为 `uucp`。（此前一轮 AUR 检索因 JSON 解析失败误报 0 结果，此处更正。）

---

## 4. 芯片配置 / 位流格式

### ✅ 文件扩展名

| 扩展名 | 含义 |
|---|---|
| **.sbit** | 默认位流文件，**含 header**（位流名/日期）；Configuration 识别 header 但**不写入 FPGA**；可经 Cable 直接下载进 FPGA |
| **.bin** | **无 header 的纯位流**，用于用户自定义配置方案（如 MCU 配置）；Generate Bitstream 勾 Create Bin File 时生成 |
| **.sfc** | **写 Flash 用的位流文件，由 .sbit 转换而来** |
| .svf / .pef | 烧录脚本（JTAG 通用配置文件） |
| .nky | 加密密钥；.msk/.smsk；.bsm(BSDL)；.fdc；.pds；.fic |

❌ **`.fs` 和 `.bit` 都不是 Pango 的扩展名**（前者是高云 Gowin，后者是 Xilinx）——官方文档 0 命中。
✅ PG2L100H 未压缩 `.sbit` ≈ **3.61 MB**（官方 Table 3-3）。
✅ 生成选项：Create Bit File / Create Bin File / Reverse Bit In a Byte / Reverse Byte In a Word / **Compress Bitstream** / 加密 + RSA-2048 认证。

### ✅ 配置流程

1. **SRAM 下载**（掉电丢失）：Generate Bitstream → .sbit → JTAG/Configuration → Program。
2. **SPI Flash 固化**（上电自加载）：.sbit → **Convert File → .sfc**（选 Flash 型号）→ Scan Outer Flash → Program。启动模式须设为 **Master SPI Mode**。
3. 配置模式还支持 JTAG / Slave Parallel / Slave Serial（官方双 Flash 文档）。

### ★ 双 Flash + SPI X8（本板专属，**修正「16MB QSPI Flash」**）

✅ 核心板实为**两颗 WinBond W25Q128JV（兼容 XT25BF128FSSIGU-W）4-bit QSPI NOR，容量共 256Mb（=32MB），最高支持 8bit 模式**；位号 U15 / U9。
引脚：SPI_CLK=H13；U15: CS=P18, D0=N16, D1=N17, D2=R16, D3=R17；U9: CS=F25, D0=R14, D1=R15, D2=P14, D3=N14。

✅ 官方固化步骤（《【紫光同创PG2L100H】双Flash代码固化配置》）：
Tools → Configuration → Scan Device → Convert File → 选 Flash 型号 + **勾选 "Read Mode is SPI X8"** → OK（会额外生成带 `_1` / `_2` 的两个 .sfc）→ 器件右键 **【Operate Outer Flash Through FPGA】** → 勾 **SPI X8**、添加这两个 .sfc、BANK 电压选 **3V3** → OK。
http://www.meyesemi.com/upload/202506161423003.pdf

### ✅ 双启动 / 远程升级机制

- **多启动**：Flash ≥2 套位流，位流 0 = 黄金位流（地址 0）；其它为应用位流。
- 回退触发条件：**器件 ID 错误 / CRC 错误 / 看门狗超时**（看门狗必须打开）。
- 关键寄存器：**IRSTCTRLR**（热启动控制，VS[1:0] 版本选择）、**IRSTADRR**（热启动地址，R/W 10000）。
- 黄金位流含写 IRSTADRR 的指令；热启动时无需重复写。
- CLI：`cfg gen_multi_file -type 1 -infile (golden.sfc app.sfc)`；每个合并流额外加 **108 字节** 头；SPI/BPI Upgrade 数据流每条应用流再加 **8KB** 头；起始地址须 **4K 对齐**。

---

## 5. PDS 套件工具

### ✅ 官方 17 个独立模块（PDS Release Notes 原文）

| 缩写 | 名称 | 作用 |
|---|---|---|
| PDS | Pango Design Suite | FPGA 集成开发环境（主 IDE） |
| PDS SHELL | Pango Design Suite Shell | 命令行集成工具 |
| **ADS** | Architecture-Driven Synthesis | **紫光自研逻辑综合** |
| IPC | IP Compiler | IP 模块生成 |
| UCE | User Constraint Editor | 用户约束（时序 + 逻辑） |
| PCE | Physical Constraint Editor | 物理约束（Post-Map） |
| RCE | Route Constraint Editor | 布线约束 |
| DE | Design Editor | 布局布线结果查看与手工调整 |
| TA | Timing Analyzer | 时序分析（STA） |
| PPP | Pango Power Planner | 功耗预估 |
| PPC | Pango Power Calculator | 功耗分析 |
| PNE | Pango SSN Estimator | 同步开关噪声预估 |
| PNA | Pango SSN Analyzer | 同步开关噪声分析 |
| INS | Fabric Inserter | **自动插入 DebugCore** |
| **CFG** | Fabric Configuration | **芯片配置 / 下载固化（= Windows 烧录器）** |
| **DBG** | Fabric Debugger | **在线调试 / 在线逻辑分析仪** |

另有 **Fabric JtagServer**（`cdt_js`，TCP 65420，支持远程 IP）、Simulation（ModelSim 联仿）、Schematic Viewer、Language Templates、内置文本编辑器。

### ✅ 关键流程与注意点

- 流程：**Compile → Synthesize → Device Map → Place & Route → Report Timing → Report Power → Generate Netlist → Generate Bitstream**。
- **ADS 需要前置 Compile 步骤**（官方 PDS 快速使用手册）。
- 综合引擎：**PDS with Synplify Pro** 版可选 Synplify Pro + ADS；**PDS without Synplify Pro** 版**只有 ADS**。官网当前 **PDS_2022.2-SP6.x 全系「综合工具」列均标 ADS** ⇒ 该系列**不含 Synplify Pro**。
- 在线调试：**Fabric Inserter** 插 DebugCore（最多 15 个）→ 配 JtagHub → 配 Trigger Parameters / Net Connections / PowerOn Init Parameters → 生成 **.fic**；再用 **Fabric Debugger** 扫 JTAG 链、Configure BitStreamFile、载 .fic、设 Trigger Mode（单触发/连续触发），在 Waveform / Listing 窗口看波形。
- 时序约束：Tools → **User Constraint Editor (Timing and Logic)** → Pre/Post Synthesize UCE → Timing Constraints → Create Clock；物理约束在 UCE → Device → I/O，保存生成 **.fdc**。

### ❌ 不存在的候选名

`Pango Programmer`、`PangoProgrammer.exe`、`Pango BitGen`（官方叫 Generate Bitstream / `gen_bit_stream`）、`Pango PAR`（官方叫 Place & Route / `pnr`）、`Pango File Editor`。
⚠️ 命名不准：`Pango Synplify` → **Synplify Pro**；`Pango Constraints Editor` → **UCE + PCE + RCE** 三个；`Pango Power Analyzer` → **Power Calculator + Power Planner**。

### ✅ License

- `PANGO_LICENSE_FILE` → PDS License（`.lic` 路径或 `27004@host`）；`SNPSLMD_LICENSE_FILE` → Synopsys/Synplify OEM License。
- 申请：https://www.pangomicro.com/resources/software/pds/#sq ，类型 **NODE-LOCKED**，需提供 MAC，marketing@pangomicro.com。
- License Server 集成在包内：`.\bin\PCL`（PANGO.exe + lmgrd.exe）、`.\syn\SCL`（snpslmd.exe + lmgrd.exe）。
- 只写 Verilog 只需 PDS License；用 VHDL/SystemVerilog 还需 Synplify license。
- 安装器另装 vcredist_VS2017、USB Cable Driver（需管理员）、Parallel Port Driver。默认路径 `C:\pango\<版本>`。

---

## 6. RISC-V / SoC 参考工程

### A 组 = 任务点名的 4 个仓库（含修正）

| 仓库 | 器件/板卡 | 工具链 | CPU 核 | 许可 / 活动 |
|---|---|---|---|---|
| `MongooseOrion/wujian100_open_PANGO` | **PGL50H-6FBG484 / MES50HP（非 PG2L100H）** | **PDS Lite 2022.2** | **wujian100（实测 E902，MISA=RV32ECM，仅 M-mode）** | **MIT**；1★；末次 2023-04-26 |
| `kechen666/FPGA_Competition-RISC-V_Processor-in-PGL22G` | **PGL22G** | **PDS**（`tinydram.pds`/`impl.tcl`） | **TinyRISC-V（RV32IM）**，47MHz / **1.915 CoreMark/MHz** / 0.3392W | **无 LICENSE**；0★；末次 2022-12-27。同源 `JerryYin777/...`（12★，跑 FreeRTOS+CoreMark） |
| `whu-gyn-2006/fpga-defect-sorting-system` | **盘古100pro（484 封装，非 100Pro+）** | **PDS V2023.2** | **无 CPU 核**（纯 Verilog 图像流水线） | **MIT**；10★；代码全在 `source.zip` 内 |
| `chili-chips-ba/tango-with-pango` | **PGL25G** | README 未提 | 未提任何 CPU | **根目录无 LICENSE**；4★；极早期沙盒 |

### ★ B 组 = 真正命中 PG2L100H / 盘古100Pro+

| 仓库 | 器件 | CPU 核 | 许可 / 说明 |
|---|---|---|---|
| ⭐ `hhhhhdaliyuan/FPGA-Sparrow-RISC-V` | **盘古100Pro+ / PG2L100H-6FB676（与本板一致）** | **SparrowRV 小麻雀 RV32IMZicsr**，2 级流水，哈佛，AXI4-Lite | ❌ **无 LICENSE**（4★）。上游 `xiaowuzxc/SparrowRV`（MIT，GitHub 81★/Gitee 362★）。有 `icb_2m8s.v`（2主8从交叉开关）、`plic.v`、`ipcore/ddr3_100h`；**无 .pds 工程**。可借鉴 `sirv_gnrl_icb32_to_axi64.v`、`axi_arbiter_3to1.v`，**不可搬代码** |
| `Alivenderwww/OurEDA-Pango-Remote-Lab-FPGA` | 双 PG2L100H（Ctrl=野火板，Lab=小眼睛板） | **无 CPU 核** | ✅ **MulanPSL-2.0**（唯一许可证干净）；**AXI4 互联 3 Master/12 Slave**（跨时钟域/超前传输/乱序）+ DDR3 + HDMI + UDP + DDS + DSO + 逻辑分析仪。⚠️ **未上传 .pds**。3★ |
| `yanxun-SHARK/FPGA_running_time` | **PG2L50H / PG2L100H** | 自研 **RV32IM 五级**（IFU/IDU/EXU/LSU/CSR/Cache/BPU）+ ACC1 | ❌ **仅限非商业用途**，无 OSS 许可（0★）。**CPU RTL 未开源**，只放 C 运行时。AXI4 64bit、2M×3S、100MHz（冲刺 130MHz）、无硬件缓存一致性 |
| `zhccccc111-byte/HDMI-ALPR-System` | **PG2L100H-6（FBG676，同封装）** | 无 CPU | ❌ 无 LICENSE；**PDS 2022.2-SP6.4**；含 `HDMI_IN_DDR3_gamma.pds` + `.fdc` + `impl.tcl`（少数带完整 .pds 的同封装工程） |

### C 组 = 同生态相邻（有复用价值）

| 仓库 | 器件 | CPU 核 | 要点 | 许可 |
|---|---|---|---|---|
| `peiceliu/PicoRV32_ProtableLab` | 盘古50 / PGL50H | **PicoRV32** | 2024 集创赛紫光同创赛题一，**国家二等奖** | 无 LICENSE；39★ |
| `spockman66/UniRISCV_pango` | PGL22G | **UniRISCV** | 少数把「软核 + PDS 工程 + 软件」全套开出的（`02-UniRISCV/UniRISCV_final.pds`），50MHz | 无 LICENSE；2★ |
| `WUSONGYUAN2110/MES50HP_PGL50H_AI_Template` | MES50HP / PGL50H | 无 CPU | **器件无关的脚本化 PDS 流程**：`config.tcl` 单一入口 + `invoke-pango.cmd {check,sim,compile,synth,pnr,timing,build,all}` + `doc/*_pinout.csv` 引脚单一真值源 | 无 LICENSE |
| `onendless/SensorHub` | PGL22G | **OR1200（OpenRISC）** | Pango 上少见的全 RTL 软核 SoC（or1200 + wb_switch + uart16550 + simple_spi + i2c + gpio） | 无 LICENSE |
| `TomProMax/Cortex-M0-in-Pango-FPGA` | 盘古50K | **ARM Cortex-M0** | 可综合 M0 + AHB/APB + CoreMark；`.fdc` 约束 | 无 LICENSE；2★ |
| `zhuanshulz/PGL22G_SOC_Platform` | PGL22G | ARM Cortex-M + RTOS | SPI SD 卡挂 AHB、文件系统、UDP 加速 | 无 LICENSE |
| `meyewes/meyesemi_docs` | 小眼睛 Pangu100_pro 官方资料站源码 | 无 RISC-V | 在线 https://meyewes.github.io/meyesemi_docs/ ；**只有 PDS 安装教程 + 1 个流水灯例程** | 无 LICENSE |

### ❌ 负面结果（多路验证）

- GitHub `MES2L676` → **0 仓库**；`PG2L100H-6FB676` 精确型号 → **0 仓库**。
- **Pango + E203 / hummingbird → 0**；**Pango + Nuclei → 0**；Pango + VexRiscv（仓库搜索）→ 0。
- **不存在**带宽松许可证的 PG2L100H + RISC-V 软核项目。
- **不存在** PG2L100H 的「`.pds` 工程 + 软核 + 约束」三件套（`hhhhhdaliyuan` 有 RTL 无 `.pds`；`zhccccc111-byte` 有 `.pds` 无 CPU）。
- wujian100 的 Pango 移植**只有 `MongooseOrion` 一个，且是 PGL50H**。
- **PDS 未随附任何 RISC-V 参考设计/IP**：官网 6 个 IP 类别 URL 与 `?catid=27..33`、`?page=1..8` 渲染出的列表始终只有 5 条存储器类 IP，**全站检索 `RISC` 零命中**。最接近的官方材料是官网转载的 **ICTA 2022 论文**（中山大学）：**PG2L100H + VexRiscv + CNN 加速器**，153.6 GOP/s、仅占 14K LUT/32 DRM/208 APM；**加速器 200MHz、RISC-V 软核只能 100MHz 收敛**——**是论文，无源码/IP 交付**。
- ⚠️ Gitee 搜索 API 未认证时被静默禁用（任意词均返回 `[]`）。

### ✅ PDS 版本实证（PG2L100H 上）

`PDS 2022.2-SP6.4`（HDMI-ALPR）+ `PDS V2023.2`（缺陷分拣）**均有成功案例**。

### ⚠️ 封装陷阱（重要）

**盘古100Pro+ = MES2L676-100HP = PG2L100H-6IFBG676（676 脚，8 路 HSSTLP）**；
而 盘古100K / RK3568-MES2L100H = **PG2L100H-6IFBG484（4 路 HSST）**。
**引脚约束不可跨封装复用**——很多仓库写的是 484 版，直接抄约束会失败。

### 两条可直接落地的 PDS 工程经验（来自 wujian100_open_PANGO README）

1. **PDS 会忽略设计文件子目录中的文件** → 参数头文件要么与设计同级，要么把 `include "[n]_params.v"` 改成 `./param/[n]_params.v`。
2. **`Place-0084: GLOBAL_CLOCK ... unreasonable`** → PDS **不支持** Vivado 的 `set_property CLOCK_DEDICATED_ROUTE FALSE`，且只对单节点设置无效；必须在 `.fdc` 里对**整条网络的每个节点**逐个加：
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

### 选型结论

开发者的「**RV32I 五级流水 + 2 路组相联 Cache + BTB + 完整异常/中断**」在本板上**没有先例仓库**，属差异化空间。建议路径：
`Alivenderwww`（MulanPSL-2.0）取走 AXI4/DDR3/HDMI 集成骨架 → 自研 CPU 核 → 用 `WUSONGYUAN2110` 模板做脚本化构建 → 用 Fabric Inserter + Fabric Debugger 做在线调试。

---

## 7. 实操建议

1. **采购**：必须单独买 JTAG 下载器。优先 **Pango USB Cable II**（原厂，Mini-USB，直配 10pin 标准）或 **FTDI 方案且明确支持 PDS** 的线（ALINX AL232 / 正点原子 PTD05 / 芯路恒五合一）。买创龙 TL-PGMCable 需**另配 14pin2.0mm→10pin2.54mm 转接**。
2. **软件**：装 PDS 2022.2-SP6.x（**完整版，非 Lite**），装完务必对 **USB Cable Driver** 点「是」。申请 **NODE-LOCKED License**（绑 MAC），设 `PANGO_LICENSE_FILE`。
3. **烧录**：`Tools → Configuration → Scan Device → 右键 Program`（.sbit）；固化先 `Operations → Convert File` 出 .sfc。
4. **双启动/远程升级**：按 `Generate Multi Revision File → Multi Boot Data Stream` + IRSTADRR/IRSTCTRLR + 看门狗 模型；双 Flash 走 SPI X8（生成 `_1`/`_2` 两个 .sfc + `Operate Outer Flash Through FPGA`）。参考官方例程第 38 条。
5. **Linux/CI**：可用 `pds_shell`（无 UI）做综合与位流生成；烧录用 Linux 版 Configuration 的 Tcl 控制台 / `cdt_cfg`。**License 绑 MAC，容器里要 `--mac-address` 对齐**。**udev 规则与 VID:PID 未能查证，不要臆造。**
6. **RISC-V**：本板无现成 RV32I 五级 + Cache + BTB 先例。调试用 Fabric Inserter + Fabric Debugger（在线逻辑分析仪），不要指望 openFPGALoader/GDB 直连。

---

## 附：相关工作区文档

- `docs/RESEARCH_PDS_TOOLCHAIN.md` — PDS 工具链与 Windows 烧录工具专项（含官方 PDS_2022.2-win64.zip 包内手册解包取证）
- `docs/RESEARCH_BOARD_DOWNLOADER.md` — 下载器 / JTAG 引脚 / 驱动专项
- `docs/RESEARCH_OPENSOURCE_PANGO_RISCV.md` — 开源 RISC-V / SoC 工程专项（逐仓库对照表 + 原始 URL 清单）
- `docs/TOOLCHAIN.md` — 工具链速查
