#!/usr/bin/env bash
# ============================================================
# 跑官方 riscv-tests，逐条判定 PASS/FAIL
#
# 用法:
#   scripts/run_riscv_tests.sh [rv32ui|rv32mi|all]
#
# 关键点：tohost 的地址**不是固定的 0x80001000**。
# riscv-tests 的 link.ld 写的是 `. = ALIGN(0x1000); .tohost : ...`，
# 只要 .text.init 超过 0x1000 字节，tohost 就会被推到下一个 4KB 边界
# （rv32ui-p-ld_st 的 .text.init = 0x103c，tohost 实际在 0x80002000）。
# 因此这里从 ELF 符号表读出真实地址，再用 +TOHOST= 传给 testbench。
# ============================================================
set -uo pipefail

PROJ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJ_ROOT"

export PATH="$PROJ_ROOT/.tools/riscv/usr/bin:$PROJ_ROOT/.tools/sim/usr/bin:$PATH"

SUITE="${1:-rv32ui}"
case "$SUITE" in
    all)    PATTERNS=("rv32ui" "rv32mi") ;;
    rv32ui) PATTERNS=("rv32ui") ;;
    rv32mi) PATTERNS=("rv32mi") ;;
    *)      echo "用法: $0 [rv32ui|rv32mi|all]" >&2; exit 1 ;;
esac

BIN="build/riscv-tests"
# 可用 SIM_VVP 覆盖，用于跑不同实现：
#   SIM_VVP=build/sim/tb_rv32i_core_single.vvp scripts/run_riscv_tests.sh
SIM="${SIM_VVP:-build/sim/tb_rv32i_core.vvp}"
LOGDIR="test/riscv-tests-logs"
TIMEOUT_S=300

# ---------- 前置检查 ----------
if [ ! -f "$SIM" ]; then
    echo "ERROR: 找不到 $SIM，请先 make sim-build" >&2
    exit 1
fi

mkdir -p "$LOGDIR"

# ---------- 先确保测试镜像已生成 ----------
need_build=0
for pat in "${PATTERNS[@]}"; do
    compgen -G "$BIN/$pat-p-*.hex" > /dev/null || need_build=1
done
if [ "$need_build" = "1" ]; then
    echo ">>> 测试镜像不存在，先运行 scripts/build_riscv_tests.sh"
    bash scripts/build_riscv_tests.sh
fi

pass=0
fail=0
failed=()

for pat in "${PATTERNS[@]}"; do
    for elf in "$BIN/$pat"-p-*.elf; do
        [ -f "$elf" ] || continue
        name="$(basename "$elf" .elf)"
        hex="$BIN/$name.hex"
        [ -f "$hex" ] || continue

        # 从符号表取 tohost 真实地址
        th_hex="$(nm "$elf" 2>/dev/null | awk '$3=="tohost"{print $1}')"
        if [ -z "$th_hex" ]; then
            echo "  SKIP  $name  (ELF 中无 tohost 符号)"
            continue
        fi
        th=$((16#$th_hex))

        out="$(timeout "$TIMEOUT_S" vvp "$SIM" +HEX="$hex" +TOHOST="$th" 2>&1)"
        line="$(echo "$out" | grep -E '^RESULT' | head -1)"

        if echo "$line" | grep -q "PASS"; then
            pass=$((pass + 1))
            printf "  \033[32mPASS\033[0m  %-24s %s\n" "$name" "$(echo "$line" | grep -oE '\([0-9]+ 周期\)')"
        else
            fail=$((fail + 1))
            failed+=("$name")
            printf "  \033[31mFAIL\033[0m  %-24s %s\n" "$name" "${line#RESULT $name : }"
            echo "$out" > "$LOGDIR/$name.log"
        fi
    done
done

echo ""
echo "============================================================"
echo "  仿真    : $SIM"
    echo "  套件    : ${PATTERNS[*]}"
echo "  PASS    : $pass"
echo "  FAIL    : $fail"
if [ "$fail" -gt 0 ]; then
    echo "  失败列表: ${failed[*]}"
    echo "  详细日志: $LOGDIR/<name>.log"
fi
echo "============================================================"

[ "$fail" -eq 0 ]
