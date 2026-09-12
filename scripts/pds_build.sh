#!/usr/bin/env bash
# ============================================================
# PDS 批处理封装（在 WSL 内直接跑综合 / 布局布线 / 时序 / 码流）
#
# 背景：PDS 的 Linux 包官方只标称支持 CentOS 7.3，但实测其 CLI
# （pds_shell / cdt_cfg_shell）在 Ubuntu 26.04 + glibc 2.43 上
# 零缺失库直接可跑 —— glibc 是向后兼容的。GUI 工具需要 X（WSLg）。
# 详见 docs/TOOLCHAIN.md §3。
#
# 用法:
#   scripts/pds_build.sh <stage> [project.pds]
#
#   stage 取值（PDS 的 -run 目标名）:
#     compile          编译（前端展开，最快的语法/端口检查）
#     synthesize       ADS 综合
#     dev_map          器件映射（出资源占用，不必跑完 P&R）
#     pnr              布局布线
#     report_timing    时序报告
#     gen_bit_stream   生成码流 (.sbit)
#     report_power     功耗报告
#     gen_netlist      导出网表
#
# 重要：pds_shell 即使某个阶段报错也返回 0，
#       因此本脚本强制 grep 日志中的 "E:" 并以此判定成败。
# ============================================================
set -uo pipefail

PROJ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJ_ROOT"

PDS_BIN="$PROJ_ROOT/.tools/pds/PDS_2022.2-SP6.7.1-ads-CentOS7.3-x64/bin"
PDS_SHELL="$PDS_BIN/pds_shell"
PROJECT="${2:-constr/design.pds}"
STAGE="${1:-}"

if [ -z "$STAGE" ]; then
    sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
fi

# ---------- 前置检查 ----------
if [ ! -x "$PDS_SHELL" ]; then
    echo "ERROR: 找不到 pds_shell：$PDS_SHELL" >&2
    echo "       PDS 未解包。见 docs/TOOLCHAIN.md §3。" >&2
    exit 1
fi

if [ ! -f "$PROJECT" ]; then
    echo "ERROR: 找不到工程文件 $PROJECT" >&2
    echo "       可先运行： python3 scripts/gen_pds_project.py" >&2
    exit 1
fi

# License 是硬门槛：没有它连 compile 都过不去
if [ -z "${PANGO_LICENSE_FILE:-}" ]; then
    echo "ERROR: 环境变量 PANGO_LICENSE_FILE 未设置，PDS 无法启动。" >&2
    echo "" >&2
    echo "  PDS 需要 License（单机版绑 MAC / 或指向 license server）。" >&2
    echo "  申请方式见 docs/TOOLCHAIN.md §5.1。" >&2
    echo "  拿到后设置，例如：" >&2
    echo "      export PANGO_LICENSE_FILE=/path/to/pango_license.dat" >&2
    echo "      # 或服务器版：" >&2
    echo "      export PANGO_LICENSE_FILE=27000@license-server-host" >&2
    exit 2
fi

# ---------- 运行 ----------
LOG_DIR="$PROJ_ROOT/build/pds"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/${STAGE}.log"

echo ">>> PDS $STAGE"
echo "    工程 : $PROJECT"
echo "    日志 : $LOG"

# PDS 自带库路径，避免与系统 Qt / openssl 冲突
export LD_LIBRARY_PATH="$PDS_BIN/../lib:${LD_LIBRARY_PATH:-}"

"$PDS_SHELL" -project "$PROJECT" -run "$STAGE" 2>&1 | tee "$LOG"
rc="${PIPESTATUS[0]}"

# ---------- 判定 ----------
# pds_shell 出错也返回 0，必须查日志
errors="$(grep -c '^E:' "$LOG" 2>/dev/null || echo 0)"
warns="$(grep -c '^W:' "$LOG" 2>/dev/null || echo 0)"

echo ""
echo "----------------------------------------------"
echo "  阶段       : $STAGE"
echo "  退出码     : $rc  （注意：PDS 出错也返回 0，不可信）"
echo "  E: 错误数  : $errors"
echo "  W: 警告数  : $warns"

if [ "$errors" -gt 0 ]; then
    echo ""
    echo "  *** 失败，错误摘要 ***"
    grep '^E:' "$LOG" | head -20 | sed 's/^/    /'
    exit 1
fi

echo "  *** $STAGE 通过 ***"

# 各阶段的产物位置提示
case "$STAGE" in
    dev_map)  echo "  资源占用: place_route/*.prr 或 device_map/*_dmr.prt" ;;
    pnr)      echo "  时序摘要: place_route/*_timing_summary_after_hold_fix.txt" ;;
    gen_bit_stream) echo "  码流: generate_bitstream/*.sbit" ;;
esac
