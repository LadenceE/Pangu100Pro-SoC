# ============================================================
# Pangu100Pro-SoC 顶层构建
#
#   目标板卡 : 盘古100Pro+ (紫光同创 Logos-2 PG2L100H-6IFBG676)
#   环境说明 : docs/TOOLCHAIN.md
#   阶段计划 : docs/PLAN.md
#
# 所有工具位于工程内 .tools/（用户态解包，无需 sudo，不入库）。
# 综合/布局布线/码流由 Windows 侧 PDS 完成，不在本 Makefile 内。
# ============================================================

SHELL := /bin/bash
PROJ  := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))

# ---------------- 工具链 ----------------
TOOLS := $(PROJ)/.tools
export PATH := $(TOOLS)/riscv/usr/bin:$(TOOLS)/sim/usr/bin:$(TOOLS)/verible/bin:$(TOOLS)/pyenv/bin:$(PATH)
export PIP_CACHE_DIR := $(TOOLS)/.pipcache
export PYTHONDONTWRITEBYTECODE := 1

RISCV_PREFIX ?= riscv64-unknown-elf-
ARCH         ?= rv32i_zicsr_zifencei
ABI          ?= ilp32

CC      := $(RISCV_PREFIX)gcc
OBJCOPY := $(RISCV_PREFIX)objcopy
OBJDUMP := $(RISCV_PREFIX)objdump
SIZE    := $(RISCV_PREFIX)size

IVERILOG  := iverilog
VVP       := vvp
VERILATOR := verilator
VLINT     := verible-verilog-lint
VFORMAT   := verible-verilog-format

# ---------------- 目录 ----------------
BUILD     := $(PROJ)/build
SW_BUILD  := $(BUILD)/sw
SIM_BUILD := $(BUILD)/sim
RTL_DIRS  := rtl/core rtl/cache rtl/bus rtl/periph rtl/ai

RTL_SRC  := $(wildcard $(addsuffix /*.sv,$(RTL_DIRS)))
SIM_SRC  := $(wildcard sim/model/*.sv) $(wildcard sim/tb/*.sv)
# TB 编译时链接：存储模型 + 全部 RTL（不含其它 TB，避免重复声明）
SIM_COMMON := $(wildcard sim/model/*.sv) $(RTL_SRC)
SIM_TBS  := $(patsubst sim/tb/%.sv,$(SIM_BUILD)/%.vvp,$(wildcard sim/tb/*.sv))
SW_PROGS_C := $(notdir $(patsubst %/,%,$(dir $(wildcard sw/*/main.c))))
SW_PROGS_S := $(notdir $(patsubst %/,%,$(dir $(wildcard sw/*/main.S))))
SW_PROGS   := $(filter-out coremark,$(SW_PROGS_C) $(SW_PROGS_S))

# ---------------- 编译选项 ----------------
CFLAGS  := -march=$(ARCH) -mabi=$(ABI) -mcmodel=medany \
           -nostdlib -nostartfiles -ffreestanding -msmall-data-limit=0 \
           -Os -g -Wall -Wextra -fno-builtin -fno-common
LDFLAGS := -T $(PROJ)/sw/common/link.ld -Wl,--no-warn-rwx-segments
LDLIBS  :=

.PHONY: help toolcheck sw coremark sim sim-verbose lint fmt fmt-check riscv-tests riscv-test riscv-test-pipe riscv-test-single riscv-test-mi sizes \
        pds-env pds-license pds-project synth devmap pnr timing bit check check-full irq-test clean distclean
.DEFAULT_GOAL := help

# 不要把 .elf 当作可丢弃的中间文件（否则链式规则会删掉它）
.SECONDARY:
# elf2hex 的产物是工具生成的，不参与删除策略
.PRECIOUS: $(SW_BUILD)/%.elf

# ============================================================
help:
	@echo "Pangu100Pro-SoC —— 可用目标"
	@echo ""
	@echo "  环境"
	@echo "    toolcheck     检查全部工具链是否就绪（阶段0验收项）"
	@echo ""
	@echo "  软件"
	@echo "    sw            编译 sw/* 下的程序 -> elf / bin / hex / dump"
	@echo "    coremark      编译 CoreMark 基准测试 -> build/sw/coremark.{elf,bin,hex}"
	@echo "                  可覆盖： make coremark ITERATIONS=5000 CPU_HZ=100000000"
	@echo "    sizes         打印各程序段大小"
	@echo ""
	@echo "  仿真"
	@echo "    sim           编译并运行 sim/tb/* 全部 testbench"
	@echo "    sim-verbose   同 sim，但保留 VCD 波形"
	@echo ""
	@echo "  验证"
	@echo "    riscv-tests   编译官方 riscv-tests 并转 hex"
	@echo "    riscv-test        跑 rv32ui-p-*（流水线 + 单周期，各 42 个）"
	@echo "    riscv-test-pipe   只跑五级流水线"
	@echo "    riscv-test-single 只跑单周期基线"
	@echo "    riscv-test-mi     跑 rv32mi-p-*（阶段4判据）"
	@echo "    irq-test          跑自研中断/异常测试（sw/irq）"
	@echo ""
	@echo "  代码质量"
	@echo "    lint          对 rtl/ 跑 verible 语法检查"
	@echo "    fmt           用 verible 原地格式化 rtl/ 与 sim/"
	@echo "    fmt-check     检查格式但不改动（CI 用）"
	@echo ""
	@echo "  后端（紫光同创 PDS，在 WSL 内跑，需 License）"
	@echo "    pds-env       检查 PDS 与 License 是否就绪"
	@echo "    pds-license   打印 License 申请要填的 MAC / hostname"
	@echo "    pds-project   由 rtl/ + constr/*.fdc 生成 constr/design.pds"
	@echo "    synth         ADS 综合"
	@echo "    devmap        器件映射（出资源占用，不必跑完 P&R）"
	@echo "    pnr           布局布线"
	@echo "    timing        时序报告（看 WNS/TNS）"
	@echo "    bit           生成码流 .sbit"
	@echo ""
	@echo "  提交门禁"
	@echo "    check         toolcheck + lint + fmt-check + sim（快速）"
	@echo "    check-full    再加 irq-test 与 riscv-test 全量（约 2 分钟）"
	@echo ""
	@echo "  清理"
	@echo "    clean         删除 build/"
	@echo "    distclean     删除 build/ 与 .tools/src/ 编译中间物"
	@echo ""
	@echo "  首次使用： source scripts/env.sh"

# ============================================================
# 环境自检（阶段0验收）
# ============================================================
toolcheck:
	@echo "=============================================="
	@echo " 工具链自检"
	@echo "=============================================="
	@fail=0; \
	chk() { \
	  desc="$$1"; shift; \
	  if out=$$("$$@" 2>&1 | head -1); then \
	    printf "  [OK]   %-26s %s\n" "$$desc" "$$out"; \
	  else \
	    printf "  [FAIL] %-26s 未找到或不可用\n" "$$desc"; fail=1; \
	  fi; \
	}; \
	chk "riscv gcc"        $(CC) --version; \
	chk "riscv objcopy"    $(OBJCOPY) --version; \
	chk "riscv objdump"    $(OBJDUMP) --version; \
	chk "Icarus Verilog"   $(IVERILOG) -V; \
	chk "Verilator"        $(VERILATOR) --version; \
	chk "verible lint"     $(VLINT) --version; \
	chk "verible format"   $(VFORMAT) --version; \
	chk "python3"          python3 --version; \
	chk "make"             make --version; \
	echo "----------------------------------------------"; \
	if [ $$fail -eq 0 ]; then \
	  echo " *** 工具链自检 PASS ***"; \
	else \
	  echo " *** 工具链自检 FAIL ***"; exit 1; \
	fi
	@echo ""
	@echo "  目标 ISA   : $(ARCH) / $(ABI)"
	@echo "  目标器件   : PG2L100H-6IFBG676 (紫光同创 Logos-2)"
	@echo "  PDS 综合   : Windows 侧手工执行（见 docs/TOOLCHAIN.md）"

# ============================================================
# 软件构建
# ============================================================
sw: $(foreach p,$(SW_PROGS),$(SW_BUILD)/$(p).hex)

$(SW_BUILD)/%.elf: sw/%/main.c sw/common/start.S sw/common/link.ld | $(SW_BUILD)
	@echo "  CC      $@"
	@$(CC) $(CFLAGS) $(LDFLAGS) $(PROJ)/sw/common/start.S $< -o $@ $(LDLIBS)

# 纯汇编程序（如中断/异常测试需要精确控制 trap 流程）
$(SW_BUILD)/%.elf: sw/%/main.S sw/common/start.S sw/common/link.ld | $(SW_BUILD)
	@echo "  AS      $@"
	@$(CC) $(CFLAGS) $(LDFLAGS) $(PROJ)/sw/common/start.S $< -o $@ $(LDLIBS)

$(SW_BUILD)/%.bin: $(SW_BUILD)/%.elf
	@$(OBJCOPY) -O binary $< $@

$(SW_BUILD)/%.hex: $(SW_BUILD)/%.elf scripts/elf2hex.py | $(SW_BUILD)
	@$(OBJCOPY) -O binary $< $(SW_BUILD)/$*.bin
	@python3 scripts/elf2hex.py $< $@
	@$(OBJDUMP) -d $< > $(SW_BUILD)/$*.dump

$(SW_BUILD):
	@mkdir -p $@

sizes: sw
	@echo "  段大小（text/data/bss）"
	@for p in $(SW_PROGS); do \
	  printf "    %-12s " "$$p"; \
	  $(SIZE) $(SW_BUILD)/$$p.elf | tail -1; \
	done

# ============================================================
# CoreMark 基准测试
#
#   make coremark                        # 默认 2000 次迭代 / 50MHz
#   make coremark ITERATIONS=5000 CPU_HZ=100000000
#
# 为什么单独一条规则、而不是塞进 sw/*：
#   1. CoreMark 的"入口"是 core_main.c 里的 main()，没有 sw/<name>/main.c，
#      现有 sw 的隐式规则（$(SW_BUILD)/%.elf: sw/%/main.c ...）用不上；
#      SW_PROGS 里也用 $(filter-out coremark,...) 明确排除了 coremark 目录。
#   2. CoreMark 官方要求 performance run 用 -O2，而现有 CFLAGS 是 -Os，
#      两者口径不能混。
#
# *** CPU_HZ 必须等于 PDS 时序约束里 CPU 的实际主频 ***
# 它只影响"周期数 -> 秒"的换算，填错的话 CoreMark/MHz 会整体偏掉。
# ============================================================
CM_DIR   := $(PROJ)/sw/coremark
CM_PORT  := $(CM_DIR)/rv32i
CM_BUILD := $(SW_BUILD)/coremark

ITERATIONS ?= 2000
CPU_HZ     ?= 50000000

CM_SRCS := $(CM_DIR)/core_main.c $(CM_DIR)/core_list_join.c \
           $(CM_DIR)/core_matrix.c $(CM_DIR)/core_state.c $(CM_DIR)/core_util.c \
           $(CM_PORT)/core_portme.c $(CM_PORT)/ee_printf.c $(CM_PORT)/cvt.c
CM_OBJS := $(patsubst $(CM_DIR)/%.c,$(CM_BUILD)/%.o,$(CM_SRCS)) \
           $(CM_BUILD)/start.o

CM_OPT  := -O2 -g
# FLAGS_STR 会原样出现在 CoreMark 报告里，必须如实反映真实选项（官方计分规则）
CM_STR  := $(CM_OPT) -march=$(ARCH) -mabi=$(ABI) -DPERFORMANCE_RUN=1 \
           -DITERATIONS=$(ITERATIONS) -DCPU_HZ=$(CPU_HZ)
# 平台开关（不改性能口径），例如：
#   make coremark CM_XCFLAGS=-DCORE_PORTME_UART=0     # 输出到内存缓冲
#   make coremark CM_XCFLAGS=-DUART_TX_ADDR=0x10001000
# 注意：不要往这里塞优化选项，否则 FLAGS_STR 就与真实选项不符了。
CM_XCFLAGS ?=
CM_CFLAGS := -march=$(ARCH) -mabi=$(ABI) -mcmodel=medany \
             -nostdlib -nostartfiles -ffreestanding -msmall-data-limit=0 \
             $(CM_OPT) -Wall -Wextra -fno-builtin -fno-common \
             -I$(CM_DIR) -I$(CM_PORT) \
             -DPERFORMANCE_RUN=1 -DITERATIONS=$(ITERATIONS) -DCPU_HZ=$(CPU_HZ) \
             -DFLAGS_STR='"$(CM_STR)"' $(CM_XCFLAGS)

coremark: $(SW_BUILD)/coremark.hex
	@echo ""
	@$(SIZE) $(SW_BUILD)/coremark.elf

# 注意：LDLIBS 之外的 -lgcc 是必需的 —— -nostdlib 之后 gcc 不会自动带上
# libgcc，而 HAS_FLOAT=1 用到的 __divdf3/__floatundidf、以及 64 位整数
# 移位/除法例程都在里面。
$(SW_BUILD)/coremark.elf: $(CM_OBJS) $(PROJ)/sw/common/link.ld $(CM_BUILD)/.flags
	@echo "  LD      $@"
	@$(CC) $(CM_CFLAGS) $(LDFLAGS) $(CM_OBJS) -o $@ -lgcc

# 命令行变量（ITERATIONS / CPU_HZ / CM_XCFLAGS）变了必须重新编译：
# 否则 make 看到 .o 比 .c 新就什么都不做，静默沿用旧参数，
# 报出来的 CoreMark/MHz 会和 FLAGS_STR 里写的不一致 —— 那是最难查的一类错。
# 做法：把完整选项串落成一个文件，只有内容真的变了才更新它的 mtime。
$(CM_BUILD)/.flags: FORCE | $(CM_BUILD)
	@printf '%s\n' '$(CM_CFLAGS)' > $@.tmp; \
	if cmp -s $@.tmp $@; then rm -f $@.tmp; else mv $@.tmp $@; fi

FORCE:
.PHONY: FORCE

$(CM_BUILD)/%.o: $(CM_DIR)/%.c $(CM_BUILD)/.flags | $(CM_BUILD)
	@mkdir -p $(dir $@)
	@echo "  CC      $@"
	@$(CC) $(CM_CFLAGS) -c $< -o $@

$(CM_BUILD)/start.o: $(PROJ)/sw/common/start.S $(CM_BUILD)/.flags | $(CM_BUILD)
	@echo "  CC      $@"
	@$(CC) $(CM_CFLAGS) -c $< -o $@

$(CM_BUILD):
	@mkdir -p $@

# ============================================================
# 仿真
# ============================================================
# 每个 testbench 跑哪些镜像：
#   tb_flow_smoke  —— 存储器冒烟，对大小两个镜像各跑一遍
#                    （hello 小、coremark 大，能暴露不同的地址边界问题）
#   tb_rv32i_core  —— CPU 冒烟，只跑 hello。
#                     CoreMark 需要 UART 外设（阶段 7 才实现），
#                     现在跑它只会一路访问 0x10000000 越界陷入，跑不出结果。
#                     CPU 的真正判据是 `make riscv-test`（官方 riscv-tests）。
SMOKE_HEXES := $(SW_BUILD)/hello.hex $(SW_BUILD)/coremark.hex
CORE_HEXES  := $(SW_BUILD)/hello.hex

sim: $(SW_BUILD)/hello.hex $(SW_BUILD)/coremark.hex $(SIM_TBS)
	@fail=0; \
	for tb in $(SIM_TBS); do \
	  case "$$tb" in \
	    *tb_flow_smoke*) hexes="$(SMOKE_HEXES)" ;; \
	    *)               hexes="$(CORE_HEXES)" ;; \
	  esac; \
	  for hex in $$hexes; do \
	    echo ""; \
	    echo "### $$(basename $$tb) + $$(basename $$hex)"; \
	    $(VVP) $$tb +HEX=$$hex > /tmp/$$(basename $$tb).log 2>&1 || fail=1; \
	    grep -E '^ +(OK|FAIL)|RESULT|PASS|FAIL' /tmp/$$(basename $$tb).log | sed 's/^/  /'; \
	  done; \
	done; \
	echo ""; \
	if [ $$fail -eq 0 ]; then echo " *** 全部 testbench PASS ***"; \
	else echo " *** 存在 FAIL ***"; exit 1; fi

sim-verbose: $(SW_BUILD)/hello.hex $(SIM_TBS)
	@for tb in $(SIM_TBS); do \
	  $(VVP) $$tb +HEX=$(SW_BUILD)/hello.hex +VCD=build/sim/$$(basename $$tb .vvp).vcd; \
	done

# rv32i 核的 TB 有两个实现，用 -P 覆盖 TB 的 IMPL 参数分别编译。
# 显式规则优先于下面的通配规则。
SINGLE_VVP := $(SIM_BUILD)/tb_rv32i_core_single.vvp

$(SIM_BUILD)/tb_rv32i_core.vvp: sim/tb/tb_rv32i_core.sv $(SIM_COMMON) | $(SIM_BUILD)
	@echo "  IVERILOG $@  (五级流水线)"
	@$(IVERILOG) -g2012 -Wall -Wno-timescale -Ptb_rv32i_core.IMPL=1 -I rtl/core -o $@ $< $(SIM_COMMON)

$(SINGLE_VVP): sim/tb/tb_rv32i_core.sv $(SIM_COMMON) | $(SIM_BUILD)
	@echo "  IVERILOG $@  (单周期基线)"
	@$(IVERILOG) -g2012 -Wall -Wno-timescale -Ptb_rv32i_core.IMPL=0 -I rtl/core -o $@ $< $(SIM_COMMON)

$(SIM_BUILD)/%.vvp: sim/tb/%.sv $(SIM_COMMON) | $(SIM_BUILD)
	@echo "  IVERILOG $@"
	@$(IVERILOG) -g2012 -Wall -Wno-timescale -I rtl/core -o $@ $< $(SIM_COMMON)

$(SIM_BUILD):
	@mkdir -p $@

# ============================================================
# 官方 riscv-tests
#
# 两个实现各跑一遍：流水线是主实现，单周期是阶段 1 已验收的黄金参考。
# ============================================================
riscv-test: $(SIM_BUILD)/tb_rv32i_core.vvp $(SINGLE_VVP)
	@echo "### 五级流水线（主实现）"
	@SIM_VVP=$(SIM_BUILD)/tb_rv32i_core.vvp bash scripts/run_riscv_tests.sh rv32ui
	@echo ""
	@echo "### 单周期基线（阶段 1 黄金参考）"
	@SIM_VVP=$(SINGLE_VVP) bash scripts/run_riscv_tests.sh rv32ui

# 自研中断/异常测试（纯汇编，需 TB 提供中断源）
IRQ_AT ?= 100
irq-test: $(SW_BUILD)/irq.hex $(SIM_BUILD)/tb_rv32i_core.vvp
	@printf "  %-28s " "irq (中断/向量/mret)"; \
	 out=$$($(VVP) $(SIM_BUILD)/tb_rv32i_core.vvp +HEX=$(SW_BUILD)/irq.hex \
	       +TOHOST=$$(printf "%d" 0x$$($(PROJ)/.tools/riscv/usr/bin/riscv64-unknown-elf-nm $(SW_BUILD)/irq.elf | awk '$$3=="tohost"{print $$1}')) \
	       +IRQ_AT=$(IRQ_AT) 2>&1 | grep -E '^RESULT'); \
	 if echo "$$out" | grep -q PASS; then echo "$$out"; else echo "$$out"; exit 1; fi

riscv-test-pipe: $(SIM_BUILD)/tb_rv32i_core.vvp
	@SIM_VVP=$(SIM_BUILD)/tb_rv32i_core.vvp bash scripts/run_riscv_tests.sh rv32ui

riscv-test-single: $(SINGLE_VVP)
	@SIM_VVP=$(SINGLE_VVP) bash scripts/run_riscv_tests.sh rv32ui

# 阶段 4（异常/中断）的判据，当前预期有失败
riscv-test-mi: $(SIM_BUILD)/tb_rv32i_core.vvp
	@SIM_VVP=$(SIM_BUILD)/tb_rv32i_core.vvp bash scripts/run_riscv_tests.sh rv32mi

riscv-tests:
	@bash scripts/build_riscv_tests.sh

# ============================================================
# 代码质量（verible）
# ============================================================
lint:
	@if [ -z "$(RTL_SRC)$(SIM_SRC)" ]; then echo "  (无 RTL 源文件)"; exit 0; fi
	@$(VLINT) --rules_config=$(PROJ)/.rules.verible_lint $(RTL_SRC) $(SIM_SRC) && echo "  lint PASS"

fmt:
	@$(VFORMAT) --inplace $(RTL_SRC) $(SIM_SRC) 2>/dev/null || true
	@echo "  格式化完成"

fmt-check:
	@fail=0; \
	for f in $(RTL_SRC) $(SIM_SRC); do \
	  if ! $(VFORMAT) $$f 2>/dev/null | diff -q - $$f > /dev/null 2>&1; then \
	    echo "  需要格式化: $$f"; fail=1; \
	  fi; \
	done; \
	if [ $$fail -eq 0 ]; then echo "  格式检查 PASS"; \
	else echo "  运行 make fmt 修复"; exit 1; fi

# ============================================================
# PDS —— 综合 / 布局布线 / 码流（WSL 内运行，需 License）
#
# 实测 PDS 的 CLI（pds_shell）在 Ubuntu 26.04 上零缺失库直接可跑，
# 所以整条后端流程可以脚本化，不必依赖 Windows GUI。
# 详见 docs/TOOLCHAIN.md §3。
# ============================================================
PDS_ROOT  := $(TOOLS)/pds/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64
PDS_SHELL := $(PDS_ROOT)/bin/pds_shell
PDS_RUN   := bash scripts/pds_build.sh
PDS_PROJ  := constr/design.pds

pds-env:
	@echo "=============================================="
	@echo " PDS 环境自检"
	@echo "=============================================="
	@if [ ! -x "$(PDS_SHELL)" ]; then \
	  echo "  [FAIL] 未找到 pds_shell：$(PDS_SHELL)"; exit 1; \
	fi
	@echo "  [OK]   $$($(PDS_SHELL) -version 2>&1 | head -1)"
	@if [ -n "$$PANGO_LICENSE_FILE" ]; then \
	  echo "  [OK]   PANGO_LICENSE_FILE = $$PANGO_LICENSE_FILE"; \
	else \
	  echo "  [ !! ] PANGO_LICENSE_FILE 未设置"; \
	  echo "         -> 工程解析可跑，但综合会被 license 拦下"; \
	  echo "         -> 申请方式见 docs/TOOLCHAIN.md §5.1"; \
	fi
	@echo ""
	@echo "  提示：GUI 工具 (ta / pce / de / ip_compiler) 需要 X 显示，WSLg 下可用"

pds-license:
	@bash scripts/pds_license_info.sh

pds-project:
	@python3 scripts/gen_pds_project.py

synth:
	@$(PDS_RUN) synthesize $(PDS_PROJ)

devmap:
	@$(PDS_RUN) dev_map $(PDS_PROJ)

pnr:
	@$(PDS_RUN) pnr $(PDS_PROJ)

timing:
	@$(PDS_RUN) report_timing $(PDS_PROJ)

bit:
	@$(PDS_RUN) gen_bit_stream $(PDS_PROJ)

# ============================================================
# 提交门禁
# ============================================================
check: toolcheck lint fmt-check sim
	@echo ""
	@echo "============================================================"
	@echo " *** 提交门禁通过（未跑 riscv-test，用 make check-full 跑全量）***"
	@echo "============================================================"

check-full: check irq-test riscv-test
	@echo ""
	@echo "============================================================"
	@echo " *** 全量验证通过 ***"
	@echo "============================================================"

# ============================================================
# 清理
# ============================================================
clean:
	@rm -rf $(BUILD)
	@echo "  已删除 build/"

distclean: clean
	@rm -rf $(TOOLS)/src/riscv-tests/isa/rv32ui-p-* \
	         $(TOOLS)/src/riscv-tests/isa/rv32mi-p-* \
	         $(TOOLS)/src/riscv-tests/isa/*.dump
	@echo "  已删除 riscv-tests 编译中间物"
