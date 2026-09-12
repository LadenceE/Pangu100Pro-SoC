#!/usr/bin/env bash
# 统一的环境设置。所有工具都在工程内 .tools/（用户态解包，无需 sudo，不入库）。
#
#   source scripts/env.sh
#
# 设置后可直接用 riscv64-unknown-elf-gcc / iverilog / verilator / verible-verilog-lint。

PROJ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PROJ_ROOT

TOOLS="$PROJ_ROOT/.tools"
export PATH="$TOOLS/riscv/usr/bin:$TOOLS/sim/usr/bin:$TOOLS/verible/bin:$TOOLS/pyenv/bin:$PATH"

# pip 缓存放进工程内，避免污染 ~/.cache（见 docs/TOOLCHAIN.md）
export PIP_CACHE_DIR="$TOOLS/.pipcache"
export PYTHONDONTWRITEBYTECODE=1

# ---- 目标 ISA ----
# 竞赛指定 riscv32-unknown-elf-gcc；本机为 riscv64-unknown-elf-gcc，
# 用 -march=rv32i_* 产出 32 位代码，口径等价（见 docs/TOOLCHAIN.md §2）。
export RISCV_PREFIX=riscv64-unknown-elf-
export RISCV_ARCH=rv32i_zicsr_zifencei
export RISCV_ABI=ilp32

# ---- 目标器件（紫光同创 Logos-2）----
export PDS_DEVICE=PG2L100H-6IFBG676

# 便捷别名
alias rv-gcc='${RISCV_PREFIX}gcc'
alias rv-objdump='${RISCV_PREFIX}objdump'
alias rv-objcopy='${RISCV_PREFIX}objcopy'

echo "Pangu100Pro-SoC 环境已加载"
echo "  PROJ_ROOT  = $PROJ_ROOT"
echo "  RISCV_ARCH = $RISCV_ARCH ($RISCV_ABI)"
echo "  PDS_DEVICE = $PDS_DEVICE"
