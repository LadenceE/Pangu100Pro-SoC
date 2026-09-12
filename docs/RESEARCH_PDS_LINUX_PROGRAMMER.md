# Pango Design Suite (PDS) Linux 版器件编程器 — 调研报告

调研对象：紫光同创（Pango Micro）Pango Design Suite 的 **Linux 版本器件下载/编程器**。
调研方式：官方站点抓取 + 官方 Linux 安装包**实际下载与解包**（2,530,495,014 字节）+ 第三方代码托管/论坛检索。

## 证据等级说明

- **[已验证 VERIFIED]**：有可复现的 URL，或来自**官方安装包内文件的实际内容**（本报告最主要的一手证据）。
- **[推断 INFERRED]**：由已验证事实合理推得，但没有直接文档确认。
- **[未找到 NOT FOUND]**：明确检索失败（含检索入口与结果），**不臆造**。

**最关键的一手证据**：本报告作者实际下载了官方 Linux 安装包并解包，直接读出了
`99-zpangodevices-udev.rules`、`install.sh`、`driver/`、`bin/` 的**原始内容**。

```
URL : https://www.pangomicro.com/uploads/soft/PDS/PDS_2022.2-SP6.7.1-ads-OW/CentOS-64bit/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64.tar.gz
大小: 2,530,495,014 bytes  (与官网标注 2413.26M 一致)
SHA256: d7e00eadd36ce24b1ccef778af6117f6c4a0dcde26ee871a94ef281ba2ec8b92
```
该 SHA256 与 AUR 包 `pango-design-suite-bin` 的 `.SRCINFO` 中登记的校验值**逐字节一致**
（<https://aur.archlinux.org/cgit/aur.git/plain/.SRCINFO?h=pango-design-suite-bin>），
证明下载物与官方发行物一致、未被篡改。包内共 53,690 个条目。

---

## 1. Linux 版本是否存在、下载页 URL、包名

### [已验证] 存在官方 Linux 版

官方下载中心（**注意：`/download/` 是 404，正确路径是 `/resources/software/pds/`**）：

| 站点 | URL |
|---|---|
| 中文下载中心 | <https://www.pangomicro.com/resources/software/pds/> |
| 英文下载中心 | <https://www.pangomicro.com/en/resources/software/pds/> |
| 错误的旧猜测路径（404，已实测） | <http://www.pangomicro.com/download/> |
| PDS Lite（**仅 Windows**） | <https://www.pangomicro.com/resources/software/pdslite/> |
| 官方软件介绍页 | <https://pangomicro.com/en/product/pds> |

### [已验证] 包名不是 `Pango_Design_Suite_linux_*.tar.gz`

真实命名规范为 `PDS_<年份>.<版本>-<SP>-ads-<OS><版本>-x64.tar.gz`。
**不存在**任何名为 `Pango_Design_Suite_linux_*.tar.gz` 的产物（我未能找到，见第 7 节）。

Linux 平台随版本变化：2022.2 及以前用 **RHEL6.6**，2022.2 起改用 **CentOS7.3**。

从官方分页 API 逐项枚举得到的 Linux 安装包清单（[已验证]）：<https://www.pangomicro.com/api/catinpage?catid=82>
（其余版本 catid：75=2019.4、77=2020.2、78=2020.3、79=2020.4、80=2021.1、82=2022.2；英文站 89=2024.2、61=2025.2）

| 版本 | Linux 包名 | 备注 |
|---|---|---|
| 2019.4 | `PDS_2019.4-patch16.1-ads-RHEL6.6-x64` | |
| 2020.2 | `PDS_2020.2-SP2-ads-RHEL6.6-x64` | |
| 2020.3 | `PDS_2020.3-SP2.2 / SP3.1 / SP4.1 / SP4.2 -ads-RHEL6.6-x64` | 4 个 SP |
| 2020.4 | `PDS_2020.4-SP1-ads-RHEL6.6-x64` | |
| 2021.1 | `PDS_2021.1-SP6.2 / SP6.5 / SP7.1 / SP7.3 / SP7.4 / SP7.6 -ads-RHEL6.6-x64` | 6 个 SP |
| 2022.2 | `PDS_2022.2-SP1.2 / SP4.2 / SP6.4-Patch1 / SP6.4-Patch2 / SP6.7 / SP6.7.1 -ads-CentOS7.3-x64` | 最新最全 |
| 2022.2 (EN) | `PDS_2022.2-SP7-EN-CentOS7.3-x64` | 英文站命名 |
| 2024.2 (EN) | `PDS_2024.2-SP2-EN-ads-CentOS7.3-x64`（2916.84M，2026-03-23） | 英文站 |
| 2025.2 (EN) | `PDS_2025.2-SP3-EN-ads-CentOS7.3-x64` | 英文站，最新 |

### [已验证] 可直接下载的直链（无需登录）

```
https://www.pangomicro.com/uploads/soft/PDS/PDS_2022.2-SP6.7.1-ads-OW/CentOS-64bit/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64.tar.gz
```
（实测 HTTP 206/200，2,530,495,014 字节，可直接拉取）

### [已验证] 官方下载默认走会员登录

下载按钮点击时调用 `POST /api/member/dow_key?id=<item id>`，再 `GET /api/member/dowload?key=...`
（见页面内联 JS，<https://www.pangomicro.com/resources/software/pds/>）。条目 id 例：23206 = `PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64`。

**[未找到]** 2024.2 / 2025.2 的 EN 直链。我按 `-OW/CentOS-64bit/`、`-OW/`、`PDS_EN/`、`pds/` 等多种路径组合探测
（含 `/uploads/soft/PDS/PDS_2025.2-SP3-EN-ads-OW/CentOS-64bit/PDS_2025.2-SP3-EN-ads-CentOS7.3-x64.tar.gz`
等 5 种变体）**全部返回 404**，其真实路径受登录保护，未能取得。

### 第三方镜像

- **[已验证]** 百度网盘（立创开发板/嘉立创提供的 PDS 资料包，含 License）：
  <https://pan.baidu.com/s/1elWdXQUFeYt4pV3GOEEKKg?pwd=LJPI>
  出处：<https://openkits-wiki.easyeda.com/zh-hans/fpga-ljpi-z1/software/pds.html>
- **[已验证]** Arch Linux AUR 打包脚本直接引用官方直链：
  <https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=pango-design-suite-bin>
- **[未找到]** 未发现 Google Drive 官方/半官方镜像。第三方网盘分享（如 <http://bbs.sdbeta.com/read-htm-tid-580757-fpage-98.html>）
  未能量化验证其内容与版本。

---

## 2. 安装树里的器件编程器：二进制名、位置、CLI

### [已验证] 没有 `pango_programmer` / `pg_programmer` / `pgm` / `PangoProgrammer`

我解包了官方 Linux 包并列出 `bin/` 全量内容。**不存在**上述任何名字。
紫光同创的编程器是一组以 **`cdt_`** 为前缀的程序（cdt = Configuration/Debug Tool）：

```
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/pds              92,349,216   PDS 主程序(GUI/Tcl)
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/pds_shell        76,865,952   PDS 命令行 shell
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/cdt_ins          73,775,808   Fabric Inserter(在线调试插桩)
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/cdt_cfg           9,968,576   ★器件配置/编程器(Fabric Configuration)
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/cdt_cfg_shell     9,968,544   ★编程器 Tcl 终端模式
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/cdt_dbg           9,687,168   Fabric Debugger(ILA/在线调试)
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/cdt_js            7,092,968   ★JTAG Server(持有 USB Cable)
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/ip_compiler      71,114,784
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/ip_generate      69,742,496
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin/de|pce|ppp|ppc|ta|pne   综合/布局布线等
```

- 位置：**`<PDS 安装目录>/bin/`**（不是 `programmer/` 或 `tools/`）。
- **[已验证]** Windows 版对应 `cdt_cfg.exe` / `cdt_cfg_shell.exe` / `cdt_dbg.exe` / `cdt_js.exe`，
  且官方文档明确 Configuration **有 Windows 版和 Linux 版**：
  「Execute under the console of Configuration software (including Windows version and Linux version)」
  <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>（第 4.4.5 节）
- **[已验证]** 官方文档给出的 Windows 安装路径示例：`...\PDS_2021.1-SP2-branch-pro-win64-sun73876\bin\cdt_cfg.exe`（同上，图 4-75）

### [已验证] 架构：GUI/CLI ←TCP/IP→ cdt_js ←USB→ Cable

`cdt_js` 是常驻的 JTAG Server，**由它独占持有 USB Cable**；`cdt_cfg` 通过 TCP 连它。
默认 `127.0.0.1:65420`（PDS 2022.2），PDS 2025.2 默认改为 **65425**。
出处：<https://github.com/Renkos1/pango-mcp/blob/master/docs/hardware-notes.md>、
<https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>（3.1 节）

### [已验证] CLI 与选项

**`cdt_js`（JTAG Server）**
- `cdt_js --port 65420`（多线缆时用不同端口，如 65420 / 65421）
- `cdt_js --help` 查看全部参数
- 出处：Fabric Configuration User Guide 3.3 节（<https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>）

**`cdt_cfg`（编程器，无头模式）** — 我从 Linux 二进制 `bin/cdt_cfg` 中直接 `strings` 提取到以下格式串（[已验证]）：
```
%1 -ip %2 -port %3                      →  cdt_cfg -ip <IP> -port <端口>
%1 -file %2                             →  cdt_cfg -file <script.tcl>
%1 -file %2 -args { ... }               →  用 -args 依次替换 tcl 中的 %s 占位符
%1 -device_index %2 -file %3
%1 -file %2 -device_index %3
%1 -device_index %2 -mode 4 -file %3    →  -mode 选择读取属性种类
%1 -file %2  -clock_mode 1
```
官方文档给出的等价 Windows 命令行：
```
cdt_cfg.exe -ip 127.0.0.1 -port 65420 -file <tcl 脚本绝对路径>
cdt_cfg.exe -file test.tcl -args { D:/a.sbit }
```
出处：<https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>（4.3.22 / 4.4.5 节）

**`cdt_cfg_shell`**：编程器的 Tcl 终端模式（Windows 文档写作 `cdt_cfg_shell.exe`）。

### [已验证] 编程用的 Tcl 命令（`cfg_*`）

从 Linux `bin/cdt_cfg` 二进制中提取到的 **完整 `cfg_*` 命令集合**（约 85 条）：

```
配置/连接  cfg_connect  cfg_disconnect  cfg_close  cfg_scan_chain
          cfg_set_cable_property  cfg_set_device_property  cfg_set_options
          cfg_set_tcl_break  cfg_set_delay_time  cfg_help  cfg_load_dir  cfg_shell
器件/位流  cfg_add_device  cfg_remove_device  cfg_remove_devices  cfg_remove_all_devices
          cfg_assign_file  cfg_program  cfg_verify  cfg_readback  cfg_reset_fpga
          cfg_read_device_property  cfg_read_register  cfg_done_en  cfg_init_en
          cfg_fpga_voltage_sbit  cfg_modify_sbit  cfg_design  cfg_operate_ctl
密钥/eFuse cfg_program_key_file  cfg_program_nkb_file  cfg_readback_nkb
          cfg_program_user_efuse  cfg_efuse_lock  cfg_check_input_dna
直连 SPI Flash (cable→flash)
          cfg_flash_scan_device  cfg_flash_assign_file  cfg_flash_erase  cfg_flash_program
          cfg_flash_verify  cfg_flash_readback  cfg_flash_read_register
          cfg_flash_write_register  cfg_flash_remove_device  cfg_flash_special_operate
经 FPGA 桥 SPI Flash (JTAG→SPI)
          cfg_jtag_flash_scan_device  cfg_jtag_flash_assign_file  cfg_jtag_flash_erase
          cfg_jtag_flash_program  cfg_jtag_flash_verify  cfg_jtag_flash_readback
SVF/PEF   cfg_execute_svf  cfg_one_step_create_svf  cfg_create_chain_svf
          cfg_gen_chain_file  cfg_gen_jtag_vec  cfg_gen_sfc  cfg_gen_backup_sfc
          cfg_gen_remote_backup_sfc  cfg_gen_multi_file  cfg_gen_pef_link  cfg_pef_to_svf
调试      cfg_debug_operate  cfg_slave_debug_operate  cfg_slave_reset_fpga
          cfg_slave_serial_program  cfg_slave_spi_operate_eflash  cfg_load_excite
          cfg_jtag_en_n  cfg_rstn_en_n  cfg_msd_en  cfg_mspi_en
```

最小可用脚本（社区整理，[已验证] 该文档内容与二进制命令名一致）：
```tcl
cfg_set_tcl_break -flag true
cfg_connect -ip 127.0.0.1 -port 65420
cfg_scan_chain
cfg_assign_file -file design.sbit -device_index 0
cfg_program -device_index 0        ;# 成功时打印 "The done bit is 1"
cfg_disconnect
cfg_close
```
出处：<https://github.com/Renkos1/pango-mcp/blob/master/skills/pds-flow/reference/cdt-tcl-commands.md>
（官方语法参考：Fabric Configuration User Guide 第 4.4~4.5 节，archive.org 同上）

### 关于 `*.sh`

- **[已验证]** 包根目录只有 **`install.sh`** 一个 shell 脚本（外加 `99-zpangodevices-udev.rules`、`license.txt`）。
  **不存在** `programmer.sh` / `pds_programmer.sh`（我未找到）。
- **[已验证]** `pds` 支持 `-file <tcl> -work_dir <dir> -project_name <name> -run <step>` 命令行模式，
  并可在 GUI 中「Generate batch program(.sh) for Linux」自动生成 Linux 批处理脚本。
  出处：<https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>（第 5 章 Command line run）

---

## 3. `99-zpangodevices-udev.rules` 的**完整原文**与 VID:PID

### [已验证] 文件确实存在于官方 Linux 包中

```
./PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/99-zpangodevices-udev.rules   1746 bytes
```
（AUR 打包脚本也引用同一路径并对它做 `sed`：<https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=pango-design-suite-bin>）

### [已验证] 逐字原文

```udev
# This udev rules file is used to support pango usb device under CentOS 7.2 1511  
# to prevent using root privilege to start JTAG Server
# First put the usbserial and ftdi_sio module into system module blacklist file, and then reboot your system.
# Then put this file to /etc/udev/rules.d and then run:
# 'sudo udevadm control --reload' to take effect.
# All the following matching infos are collected through 'udevadm info --query=all --name=/dev/bus/usb/001/00x'
# (x is the number the usb device mapped to the Linux dev file system)
# This file has been tested under CentOS 7.2(1511) and Ubuntu 14.04 LTS. Other System may has different configurations.

# The following udev rules only support Pango USB Cable which has EEPROM
#ACTION=="add", ENV{DEVTYPE}=="usb_device", ENV{ID_MODEL}=="Pango_*", ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010", GROUP="users", MODE="0666"

# The following udev rules support all Pango USB Cable using FTDI FT2232H 
# Only vendor id and model id are needed to match
ACTION=="add", ENV{DEVTYPE}=="usb_device", ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010", GROUP="users", MODE="0666"

# Under RedHat 5.8 Use the following udev rules
# rehat 5.8 kernel: 2.6.18 doesn't have udevadm, 'udevinfo -q all -n /dev/bus/usb/001/00x' lists no useful infos to match
# so in this rule, only use KERNEL and idVendor/idProduct infos to match the device. 
# It seems that idVendor and idProduct do not take effect! 
# after adding the following rule,  use 'udev_start' to take effect.
#ACTION=="add", KERNEL=="*FT2232*", ATTRS{idVendor}=="0x0403", ATTRS{idProduct}=="0x6010", GROUP="users", MODE="0666"

# For Pango Parallel Cable 
ENV{SUBSYSTEM}=="ppdev", ENV{DEVNAME}=="/dev/parport*", GROUP="users", MODE="0666"
```

原始副本已落盘：`pds-linux-programmer-research/99-zpangodevices-udev.rules`

### VID:PID 一览（[已验证]）

| 用途 | 匹配方式 | VID | PID |
|---|---|---|---|
| **Pango USB Cable（FTDI FT2232H）— 唯一生效的 USB 规则** | `ENV{ID_VENDOR_ID}` / `ENV{ID_MODEL_ID}` | **`0403`** | **`6010`** |
| 带 EEPROM 的 Pango USB Cable（**已被注释掉**） | `ENV{ID_MODEL}=="Pango_*"` + 同上 | `0403` | `6010` |
| RHEL5.8 兼容写法（**已被注释掉**） | `ATTRS{idVendor}`/`ATTRS{idProduct}` | `0x0403` | `0x6010` |
| Pango 并口电缆（Parallel Cable） | `SUBSYSTEM=="ppdev"`, `DEVNAME=="/dev/parport*"` | — | — |

**即：`0403:6010` = FTDI FT2232H 的标准默认 PID。紫光同创并未使用自定义 PID。**
**[未找到]** 没有任何 Pango 专有 VID/PID；`ID_MODEL=="Pango_*"` 只出现在注释里。

### [已验证] 检索该文件内容的负面结果（第 3 问的搜索引擎部分）

| 入口 | 结果 |
|---|---|
| `https://github.com/search?q=99-zpangodevices-udev.rules&type=code` | 代码搜索需登录，无法取得结果 |
| `https://grep.app/search?q=zpangodevices`、`?q=zPango`、`?q=pangodevices` | 被 **Vercel Security Checkpoint** 拦截（返回 JS 挑战页，非结果页） |
| `https://sourcegraph.com/.api/search/stream?q=zpangodevices` | **matchCount: 0**（无匹配仓库） |
| `https://searchcode.com/?q=99-zpangodevices-udev.rules` | 无有效结果（站点已改版，API 返回 404） |
| `https://html.duckduckgo.com/html/?q=%2299-zpangodevices-udev.rules%22` | **"No results found"** |
| `https://www.bing.com/search?q=%2299-zpangodevices-udev.rules%22` | 无相关结果 |
| `https://gitcode.com/search?q=zpangodevices` | 无结果 |
| `http://www.linux-usb.org/usb.ids`（全库 25,705 行） | **无任何 Pango 条目**（`grep -i pango` 无命中） |
| 变体名 `99-pangodevices-udev.rules`、`zpango`、`z-pango` | **未找到** 任何存在该变体的证据 |

**结论：该文件在公开互联网上没有任何已索引的副本；唯一权威来源就是官方安装包本身。**
（本报告通过实际下载官方包解决了这一点。）

---

## 4. Linux 下编程是否需要 root？

**分两阶段，答案不同。**

### (a) 安装阶段：**[已验证] 必须 root**

官方 `install.sh` 第一段逻辑：
```bash
if [ $UID -ne 0 ]; then
    echo -e "\033[31mERROR: Change your privilege to user ROOT! \033[0m"
    echo -e "INFO: RUN \033[33m[su root;./this_script.sh]\033[0m or \033[33m[sudo ./this_scirpt.sh]\033[0m"
    exit 1
```
root 阶段要做的三件特权事（[已验证]，均来自 `install.sh` 原文）：
1. 把 `driver/libftd2xx.*` 拷到 `/usr/local/lib`，`chmod 0755 libftd2xx.so.1.3.6`，
   并建软链 `/usr/local/lib/libftd2xx.so → libftd2xx.so.1.3.6`；
2. 把 `99-zpangodevices-udev.rules` 拷到 **`/etc/udev/rules.d/`**，然后 `udevadm control --reload`；
3. 把内核模块 **`usbserial` 与 `ftdi_sio` 加入黑名单**
   （写入 `/etc/modprobe.d/blacklist.conf` 或 `/lib/modprobe.d/dist-blacklist.conf` 或
   `/etc/modprobe.d/50-blacklist.conf`），随后 `rmmod usbserial` / `rmmod ftdi_sio`。

> 第 3 点是关键：**必须屏蔽内核自带的 `ftdi_sio`**，否则它会抢走 FT2232H，
> 专有 D2XX 驱动就无法使用该设备。

卸载（官方 Linux 安装手册）：`rm -f /usr/local/lib/libftd2xx*`
（来源：包内 `Pango_Design_Suite_Linux_Install_Guide.pdf`，
安装手册第 10 页「如果需要安装 USB Cable Driver…」）

### (b) 运行阶段：**[已验证] 不需要 root —— 正是 udev 规则的目的**

udev 文件首行注释即写明：
> `# ... to prevent using root privilege to start JTAG Server`

生效规则给予：
```udev
ACTION=="add", ENV{DEVTYPE}=="usb_device", ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010", GROUP="users", MODE="0666"
```

| 机制 | 是否使用 |
|---|---|
| `MODE="0666"` | ✅ **是**（世界可读写） |
| `GROUP="users"` | ✅ **是**（CentOS/RHEL 默认用户组） |
| `GROUP="plugdev"` | ❌ 否（这是 Debian/Ubuntu 习惯，紫光未用） |
| `TAG+="uaccess"` | ❌ **否**（未使用 systemd-logind 的 uaccess 机制） |

**[已验证]** Arch AUR 打包者必须把 `users` 替换为 Arch 上存在的组，佐证原文件里确实是 `GROUP="users"`：
`sed -i 's|users|uucp|g' ".../99-zpangodevices-udev.rules"`
（<https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=pango-design-suite-bin>）
且 AUR 的 `.install` 在装完后必须重载 udev：
```bash
udevadm control --reload ; udevadm trigger
```
（<https://aur.archlinux.org/cgit/aur.git/plain/pango-design-suite-bin.install?h=pango-design-suite-bin>）

**[推断 INFERRED]** 在 Ubuntu/Debian 上 `users` 组虽然存在但通常没有实际登录用户，
因此 `GROUP="users"` 对该组外用户不起作用，真正起作用的是 `MODE="0666"`（对所有用户开放）。
**实践中非 root 可用**，但这也意味着该规则把编程器设备的访问权限开放给了本机所有用户。

**[已验证]** `install.sh` 还会 `chmod -R 777 ${base_path}/bin`（安装目录里的 bin 世界可写）——安全上值得注意。

---

## 5. Pango USB Cable 的 VID:PID

### **[已验证] 结论：`0403:6010`（FTDI FT2232H，FTDI 默认 PID，非自定义）**

证据链（三条独立来源互相印证）：

1. **udev 规则原文**（官方包内文件，最强证据）：
   `ENV{ID_VENDOR_ID}=="0403", ENV{ID_MODEL_ID}=="6010"`，注释明确写
   *"The following udev rules support all Pango USB Cable using FTDI FT2232H"*。
   并口电缆另走 `SUBSYSTEM=="ppdev"` / `/dev/parport*`。
2. **驱动是 FTDI D2XX**：包内 `driver/` 目录只有 `libftd2xx.a`、`libftd2xx.so.1.3.6`、`libftd2xx.txt`；
   `libftd2xx.txt` 内容为 `ELF 64-bit LSB shared object, x86-64 ... BuildID[sha1]=f92fa2193f22cff96a50985c41da1e234344b0fc`。
   `install.sh` 把它们装到 `/usr/local/lib` 并屏蔽 `ftdi_sio`。
   社区实测也确认：`cdt_cfg -file` 打开 cable 时日志显示 **"D2XX DLL"**，选中 **"USB Cable II"**，
   读到 IDCODE `0x00603899`
   （<https://github.com/Renkos1/pango-mcp/blob/master/docs/ILA-FINDINGS.md>）。
3. **第三方独立实现**：`pango-mcp` 的裸机 JTAG 层文件头注释写道
   *"The cable is a 2-channel FT2232 that the FTDI D2XX driver (`ftd2xx.dll`, already installed for PDS) exposes directly"*，
   且 JTAG 引脚映射为 FT2232 MPSSE 低字节：`AD0=TCK, AD1=TDI, AD2=TDO, AD3=TMS`
   （<https://github.com/Renkos1/pango-mcp/blob/master/src/toolchains/pango-pds/jtag/mpsse_jtag.py>）。

### 硬件说明（[已验证]，官方《Pango USB Cable II 说明书》摘要）

- 高性能 FPGA 配置/调试编程器，配合官方 **Configuration** 与 **Debugger** 软件使用；
- 支持 USB2.0 High Speed(480Mb/s) 与 Full Speed(12Mb/s)，标准 USB 转 Mini USB 线；
- 目标侧 2.0mm 间距 2×7 排线，支持 IEEE 1149.1 JTAG 与 IEEE 1532，最高 15MHz；
- 目标电压 +1.5VDC ~ +5.0VDC；支持 24bit/32bit SPI Flash 烧写；
- 另有 **Pango USB Cable I** 与 **Pango Parallel Cable I/II**（并口）。
  出处：<https://bbs.16rd.com/thread-596121-1-1.html> /
  <https://m.elecfans.com/article/1898176.html>

### **[未找到] 明确说明**

- **未找到**任何 Pango 自定义的 VID 或 PID。该电缆用的是 FTDI 的 VID `0x0403` 与 FT2232H 出厂 PID `0x6010`。
- **未找到** `PGMCable` 这个驱动名。驱动名是 **FTDI D2XX**（`libftd2xx` / `ftd2xx.dll`）。
  程序内部把线缆显示为 **"USB Cable II"**（含序列号，如 `USB Cable II/4b475955`）。
- **未找到**任何公开的 `lsusb` 输出截图/日志直接显示 Pango 设备的 VID:PID；
  上述结论来自官方 udev 规则原文，而非博客里的 `lsusb` 粘贴。
- **未找到** USB-IF / `usb.ids` 中的 Pango 厂商条目（`http://www.linux-usb.org/usb.ids` 无 Pango）。

**[推断 INFERRED]** 因为使用标准 `0403:6010`，同一台机器上其它 FT2232H 设备（其他厂商调试器）
会与 Pango 线缆**无法靠 VID:PID 区分**。`pango-mcp` 正是因此**不按 VID/PID 过滤**，
而是用 `FT_Open(index)` 按索引打开，其测试说明也写明
*"with no VID/PID filter, so an unrelated FT2232/FT232 on [the same machine ...]"*
（<https://github.com/Renkos1/pango-mcp/blob/master/test/README.md>）。
若你的机器上有多根 FT2232H，建议只插一根，或用 `--cable-index` 类参数区分。

---

## 6. 第三方开源工具 / openFPGALoader 支持情况

### [已验证] openFPGALoader **不支持** Pango Micro

| 检查项 | 结果 |
|---|---|
| README 支持厂商列表 | Xilinx, Altera/Intel, Lattice, Gowin, Efinix, **Anlogic**, Cologne Chip —— **无 Pango**（<https://raw.githubusercontent.com/trabucayre/openFPGALoader/master/README.md>） |
| 仓库文件树（353 个文件） | 有 `src/anlogic.cpp` / `anlogicCable.cpp` / `doc/vendors/anlogic.rst`；**没有任何 pango 相关文件**（<https://api.github.com/repos/trabucayre/openFPGALoader/git/trees/master?recursive=1>） |
| 线缆兼容列表 | `pango` 出现 **0** 次；`anlogic` 出现 4 次（<https://trabucayre.github.io/openFPGALoader/compatibility/cable.html>） |
| FPGA 兼容列表 | `pango` 出现 **0** 次；`anlogic` 出现 3 次（<https://trabucayre.github.io/openFPGALoader/compatibility/fpga.html>） |
| 厂商文档目录 | 仅 `anlogic/colognechip/efinix/gowin/intel/lattice/xilinx.rst`，**无 pango.rst**（<https://api.github.com/repos/trabucayre/openFPGALoader/contents/doc/vendors>） |
| Issues/PR 提及 pango | GitHub 搜索 `repo:trabucayre/openFPGALoader pango` → **total_count: 0** |

> 注：Pango 与 Anlogic 是**不同厂商**，openFPGALoader 对 Anlogic 的支持**不能**用于 Pango。
> 若要给 openFPGALoader 加 Pango 支持，需要自行实现 `.sbit` 位流解析与 Pango JTAG 序列（目前无人做）。

### [已验证] 唯一找到的第三方 Pango 编程相关开源项目：`pango-mcp`

<https://github.com/Renkos1/pango-mcp>（README：<https://raw.githubusercontent.com/Renkos1/pango-mcp/master/README.md>）

- 定位：MCP stdio server，让 AI agent 驱动 PDS 全流程（仿真→综合→布局布线→位流→JTAG 扫描→配置→ILA 抓波）。
- 两条配置路径：
  1. **走官方 `cdt_js`**（跨平台）；
  2. **裸机 FT2232 MPSSE**，绕开 `cdt_js`/GUI/运行期 license（`src/toolchains/pango-pds/jtag/mpsse_jtag.py`）。
- **重要限制**：裸机 JTAG 路径 **仅 Windows**，因为它通过 `ctypes.WinDLL` 加载 `ftd2xx.dll`：
  > "The bare-metal JTAG path (`fpga_jtag_*`, `fpga_ila_*`) is **Windows-only** (it loads `ftd2xx.dll` through `ctypes.WinDLL`)."
  因此它**不是** Linux 下的 libusb 开源编程器。
- 它同时证实了 `cdt_js` 会独占 FTDI 设备（"cdt_js holds the FTDI device open"），
  以及 PDS 2025.2 的默认端口为 65425。
- 相关文件：
  <https://github.com/Renkos1/pango-mcp/blob/master/docs/hardware-notes.md>、
  <https://github.com/Renkos1/pango-mcp/blob/master/skills/pds-flow/reference/cdt-tcl-commands.md>、
  <https://github.com/Renkos1/pango-mcp/blob/master/docs/ILA-FINDINGS.md>

### **[未找到] 其它形态的第三方工具（明确负面结果）**

- **未找到**任何基于 **libusb / libftdi / pyftdi** 的开源 Pango 编程器。
- **未找到**任何独立的 Pango `.sbit` 位流解析/生成开源实现（没有类似 `ice40`/`gowin` 生态的逆向工程工具）。
- **未找到**任何 Rust/Python/Go 编写的 Pango 下载器。
- **未找到** Gitee 上的 Pango 下载器项目（`https://search.gitee.com/?q=zpangodevices` 无结果）。
- GitHub 上 `紫光同创` 相关仓库（34 个，<https://api.github.com/search/repositories?q=%E7%B4%AB%E5%85%89%E5%90%8C%E5%88%9B>）
  **全部是比赛/例程工程，没有一个是编程器工具**。
- **未找到** `openFPGALoader` 的 Pango fork（搜到的 fork 只是同名镜像）。

---

## 7. 汇总：未能证实 / 负面结果清单

| # | 事项 | 结论 |
|---|---|---|
| 1 | 包名 `Pango_Design_Suite_linux_*.tar.gz` | **[未找到]** 不存在此命名；实际为 `PDS_<ver>-ads-<OS>-x64.tar.gz` |
| 2 | `http://www.pangomicro.com/download/` | **[已验证]** HTTP 404；正确路径 `/resources/software/pds/` |
| 3 | 二进制 `pango_programmer`/`pg_programmer`/`programmer`/`pgm`/`PangoProgrammer` | **[未找到]** 全部不存在；实际是 `cdt_cfg`/`cdt_cfg_shell`/`cdt_js`/`cdt_dbg`/`cdt_ins` |
| 4 | `programmer/`、`tools/` 目录 | **[未找到]** 程序都在 `<PDS>/bin/` |
| 5 | `programmer.sh`、`pds_programmer.sh` | **[未找到]** 包根目录只有 `install.sh` |
| 6 | udev 变体名 `99-pangodevices-udev.rules`、`zpango`、`z-pango` | **[未找到]**；只有 `99-zpangodevices-udev.rules` |
| 7 | udev 规则使用 `plugdev` 或 `TAG+="uaccess"` | **[已验证]** 都没有；用 `GROUP="users"` + `MODE="0666"` |
| 8 | Pango 自定义 USB VID/PID | **[未找到]**；用 FTDI 标准 `0403:6010` |
| 9 | 驱动名 `PGMCable` | **[未找到]**；驱动是 FTDI D2XX（`libftd2xx`） |
| 10 | 公开的 `lsusb` 输出佐证 | **[未找到]** |
| 11 | `usb.ids` 中的 Pango 厂商条目 | **[未找到]** |
| 12 | openFPGALoader 支持 Pango | **[已验证]** 不支持（0 处提及） |
| 13 | 基于 libusb 的开源 Pango 编程器 | **[未找到]** |
| 14 | 2024.2/2025.2 的免登录直链 | **[未找到]**（受会员登录保护） |
| 15 | Google Drive 官方镜像 | **[未找到]** |
| 16 | 网络上已索引的 udev 文件副本 | **[未找到]**（DuckDuckGo/Bing/Sourcegraph 均无结果）；本报告通过解包官方包获得原文 |

---

## 8. 原始 URL 清单（便于复核）

**官方**
- <https://www.pangomicro.com/resources/software/pds/>
- <https://www.pangomicro.com/en/resources/software/pds/>
- <https://www.pangomicro.com/resources/software/pdslite/>
- <https://pangomicro.com/en/product/pds>
- <https://www.pangomicro.com/api/catinpage?catid=82> （CN 2022.2 列表）
- <https://www.pangomicro.com/en/api/catinpage?catid=89> / `61` / `82` （EN 2024.2 / 2025.2 / 2022.2）
- <https://www.pangomicro.com/uploads/soft/PDS/PDS_2022.2-SP6.7.1-ads-OW/CentOS-64bit/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64.tar.gz>
- <http://www.pangomicro.com/download/> （404）

**官方文档（archive.org 镜像，含 OCR 全文，可检索）**
- <https://archive.org/details/pango-micro>
- <https://archive.org/download/pango-micro/Fabric_Configuration_User_Guide_innek_djvu.txt>
- <https://archive.org/download/pango-micro/Pango_Design_Suite_User_Guide_innek_djvu.txt>
- <https://archive.org/download/pango-micro/Fabric_Debugger_User_Guide_innek_1.1_djvu.txt>
- <https://archive.org/download/pango-micro/Logos%20%E7%B3%BB%E5%88%97%20FPGA%20%E9%85%8D%E7%BD%AE%EF%BC%88configuration%EF%BC%89%E7%94%A8%E6%88%B7%E6%8C%87%E5%8D%97_djvu.txt>

**打包/发行**
- <https://aur.archlinux.org/packages/pango-design-suite-bin>
- <https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=pango-design-suite-bin>
- <https://aur.archlinux.org/cgit/aur.git/plain/.SRCINFO?h=pango-design-suite-bin>
- <https://aur.archlinux.org/cgit/aur.git/plain/pango-design-suite-bin.install?h=pango-design-suite-bin>
- <https://aur.archlinux.org/packages/pango-design-suite-wayland>
- <https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=pango-design-suite-wayland>

**第三方 / 社区**
- <https://github.com/Renkos1/pango-mcp>
- <https://raw.githubusercontent.com/Renkos1/pango-mcp/master/README.md>
- <https://github.com/Renkos1/pango-mcp/blob/master/docs/hardware-notes.md>
- <https://github.com/Renkos1/pango-mcp/blob/master/docs/ILA-FINDINGS.md>
- <https://github.com/Renkos1/pango-mcp/blob/master/skills/pds-flow/reference/cdt-tcl-commands.md>
- <https://github.com/Renkos1/pango-mcp/blob/master/src/toolchains/pango-pds/jtag/mpsse_jtag.py>
- <https://github.com/trabucayre/openFPGALoader>
- <https://trabucayre.github.io/openFPGALoader/compatibility/cable.html>
- <https://trabucayre.github.io/openFPGALoader/compatibility/fpga.html>
- <https://bbs.16rd.com/thread-596121-1-1.html> （Pango USB Cable II 说明书）
- <https://m.elecfans.com/article/1898176.html> （同上，镜像）
- <https://openkits-wiki.easyeda.com/zh-hans/fpga-ljpi-z1/software/pds.html> （含百度网盘链接）
- <https://pan.baidu.com/s/1elWdXQUFeYt4pV3GOEEKKg?pwd=LJPI>
- <http://www.linux-usb.org/usb.ids> （无 Pango 条目）

**检索失败的入口（负面结果）**
- <https://github.com/search?q=99-zpangodevices-udev.rules&type=code> （需登录）
- <https://grep.app/search?q=zpangodevices> / <https://grep.app/search?q=zPango> （被反爬拦截）
- <https://sourcegraph.com/search?q=zpangodevices> （0 匹配）
- <https://html.duckduckgo.com/html/?q=%2299-zpangodevices-udev.rules%22> （No results）
- <https://www.bing.com/search?q=%2299-zpangodevices-udev.rules%22> （无结果）
- <https://search.gitee.com/?q=zpangodevices> （无结果）

---

## 9. 对实际使用的结论（可直接执行）

1. **拿包**：直链下载 `PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64.tar.gz`（2.53GB，sha256 `d7e00ea…8b92`）。
   校验 SHA256 后再用。
2. **装驱动（一次性，需 root）**：`sudo ./install.sh` → 输入目标目录 → 提示
   `Install USB Cable Driver or not(y or n)` 时输入 `y`。
   它会装 `libftd2xx`、装 udev 规则、**屏蔽 `ftdi_sio`/`usbserial`**。
   装完**建议重启**（udev 文件注释明确要求先加黑名单再 reboot）。
3. **验证**：`lsusb | grep 0403:6010`；`ls /etc/udev/rules.d/99-zpangodevices-udev.rules`。
   用普通用户（非 root）即可运行编程器。
4. **编程**：
   ```bash
   cd <PDS>/bin
   ./cdt_js --port 65420 &         # 常驻 JTAG Server，独占 USB Cable
   ./cdt_cfg -file program.tcl     # 或 ./cdt_cfg_shell 进 Tcl 终端
   ```
   `program.tcl` 用第 2 节的 `cfg_*` 命令序列（`cfg_connect` → `cfg_scan_chain` →
   `cfg_assign_file` → `cfg_program`）。
5. **注意**：PDS 2025.2 默认端口是 **65425**，不是 65420；连错端口只会得到版本不匹配诊断。
6. **License**：PDS 需要 License 才能运行（`PANGO_LICENSE_FILE`），
   OEM（Synplify/ADS）另需 `SNPSLMD_LICENSE_FILE`；License 服务器在 `<PDS>/bin/PCL/bin/`（`lic_server`/`lic_tool`/`lic_manager`），
   并有 systemd 单元 `<PDS>/bin/PCL/pango.service`。
   来源：包内 `Pango_Design_Suite_Linux_Install_Guide.pdf` 第六章 / 包内文件列表。
