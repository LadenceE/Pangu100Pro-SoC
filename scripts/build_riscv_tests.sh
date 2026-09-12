#!/usr/bin/env bash
# ============================================================
# 编译官方 riscv-tests 并转成 $readmemh 镜像
#
# 只构建 -p（物理模式，M-mode）变体：
#   rv32ui-p-*  RV32I 基础整数指令  -> docs/PLAN.md 阶段 1/2/3 验收
#   rv32mi-p-*  机器模式 CSR/异常   -> docs/PLAN.md 阶段 4 验收
#
# 跳过 -v（虚拟内存）变体：它们需要完整 newlib 与 S-mode MMU，
# 与本核（M-mode only、无 MMU）无关。
#
# 注意：riscv-tests 默认用 -march=rv32g（含 M/A/F/D），
# 这里覆盖为 rv32i_zicsr_zifencei，确保只测我们实现的指令。
# ============================================================
set -euo pipefail

PROJ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJ_ROOT"

SRC=".tools/src/riscv-tests"
OUT="build/riscv-tests"
ARCH="rv32i_zicsr_zifencei"
ABI="ilp32"
GCC_OPTS="-static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles -march=$ARCH -mabi=$ABI"

export PATH="$PROJ_ROOT/.tools/riscv/usr/bin:$PROJ_ROOT/.tools/sim/usr/bin:$PATH"

# ---------- 1. 源码就位 ----------
if [ ! -d "$SRC/.git" ]; then
    echo ">>> 克隆 riscv-tests ..."
    git clone --recursive --depth 1 \
        https://github.com/riscv-software-src/riscv-tests.git "$SRC"
fi

if [ ! -f "$SRC/env/p/link.ld" ]; then
    echo ">>> 拉取 env 子模块 ..."
    git -C "$SRC" submodule update --init --recursive
fi

# ---------- 2. 编译 -p 变体 ----------
cd "$SRC/isa"

UI_TARGETS=()
for f in rv32ui/*.S; do UI_TARGETS+=("rv32ui-p-$(basename "$f" .S)"); done
MI_TARGETS=()
for f in rv32mi/*.S; do MI_TARGETS+=("rv32mi-p-$(basename "$f" .S)"); done

echo ">>> 编译 rv32ui-p (${#UI_TARGETS[@]} 个) 与 rv32mi-p (${#MI_TARGETS[@]} 个) ..."
make XLEN=32 RISCV_PREFIX=riscv64-unknown-elf- \
     RISCV_GCC_OPTS="$GCC_OPTS" \
     "${UI_TARGETS[@]}" "${MI_TARGETS[@]}" > /dev/null

cd "$PROJ_ROOT"

# ---------- 3. 转 hex ----------
mkdir -p "$OUT"
count=0
for suite in rv32ui rv32mi; do
    for elf in "$SRC/isa/$suite"-p-*; do
        [ -f "$elf" ] || continue
        case "$elf" in *.dump) continue ;; esac
        name="$(basename "$elf")"
        python3 scripts/elf2hex.py "$elf" "$OUT/$name.hex" > /dev/null
        cp "$elf" "$OUT/$name.elf"
        count=$((count + 1))
    done
done

echo ">>> 完成：$count 个测试镜像 -> $OUT/"
echo "    运行方式（CPU 实现后）："
echo "      vvp build/sim/tb_xxx.vvp +HEX=$OUT/rv32ui-p-add.hex"
