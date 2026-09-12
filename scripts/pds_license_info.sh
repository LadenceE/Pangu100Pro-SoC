#!/usr/bin/env bash
# ============================================================
# 打印 PDS License 申请要填的信息
#
# 申请入口: https://www.pangomicro.com/resources/software/pds/#sq
#           （表单里选 NODE-LOCKED）
# 疑问邮箱: marketing@pangomicro.com
#
# ⚠️ NODE-LOCKED = 绑定网卡 MAC + hostname，提交前务必确认。
# ============================================================
set -uo pipefail

PROJ_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJ_ROOT"

DEF_IF="$(ip route show default 2>/dev/null | head -1 | sed -n 's/.*dev \([^ ]*\).*/\1/p')"

echo "============================================================"
echo " PDS License 申请信息（NODE-LOCKED）"
echo "============================================================"
echo ""
echo "  申请入口 : https://www.pangomicro.com/resources/software/pds/#sq"
echo "  疑问邮箱 : marketing@pangomicro.com"
echo ""
echo "  Hostname : $(hostname)"
echo ""

echo "  候选 MAC："
ip -o link show 2>/dev/null | awk -F': ' '{print $2}' | while read -r i; do
    m="$(cat "/sys/class/net/$i/address" 2>/dev/null || echo '')"
    [ -z "$m" ] && continue
    [ "$m" = "00:00:00:00:00:00" ] && continue
    if [ "$i" = "$DEF_IF" ]; then
        printf "    %-12s %s   <-- 建议填这个（默认路由所在接口）\n" "$i" "$m"
    else
        printf "    %-12s %s\n" "$i" "$m"
    fi
done

echo ""
echo "  默认路由 : ${DEF_IF:-（未找到）}"
echo ""

# 判断 WSL 网络模式：mirrored 模式下看到的就是宿主机真实网卡
WSLCONFIG=""
for f in /mnt/c/Users/*/.wslconfig; do
    [ -f "$f" ] && WSLCONFIG="$f" && break
done

echo "------------------------------------------------------------"
if [ -n "$WSLCONFIG" ] && grep -qi "networkingMode\s*=\s*mirrored" "$WSLCONFIG" 2>/dev/null; then
    echo "  ✅ 本机 WSL 是 networkingMode=mirrored"
    echo "     → 上面列出的是【宿主机真实网卡 MAC】，跨重启稳定；"
    echo "       Windows 侧 PDS 看到的是同一批 MAC。"
    echo "     → 填默认路由那个 MAC，**WSL 和 Windows 两个平台都能用**。"
else
    echo "  ⚠️ 未检测到 networkingMode=mirrored"
    echo "     → 默认 NAT 模式下 WSL 每次开机随机生成网卡 MAC，"
    echo "       License 会反复失效。"
    echo "     → 处理方式二选一："
    echo "        (a) 在 /mnt/c/Users/<你>/.wslconfig 的 [wsl2] 段加"
    echo "              networkingMode=mirrored"
    echo "            然后 wsl --shutdown 重启；"
    echo "        (b) 把 License 绑到 Windows 物理网卡，综合改在 Windows 侧做。"
fi
echo "------------------------------------------------------------"
echo ""
echo "  拿到 License 后："
echo "      export PANGO_LICENSE_FILE=/path/to/xxx.dat          # 单机版"
echo "      export PANGO_LICENSE_FILE=27000@license-server      # 服务器版"
echo "      make pds-env                                        # 验证"
echo ""
echo "  ⚠️ License 是【限期授权】，剩余 ≤30 天会提示到期，别在决赛前过期。"
echo "  ⚠️ PDS Lite 不支持 PG2L100H（只到 PGL50H），没有免费绕过路径。"
