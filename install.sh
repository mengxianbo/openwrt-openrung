#!/bin/sh
# OpenRung Universal 9.9.9.1 — distro-neutral architecture/package-manager detection.
# Supports the release assets for x86_64, ARM64, ARMv7 and ARMv5.
set -eu

REPO="mengxianbo/openwrt-openrung"
RELEASE_TAG="openrung-universal-v9.9.9.1"
BASE="https://github.com/${REPO}/releases/download/${RELEASE_TAG}"
WORK="/tmp/openrung-universal-install"

say(){ printf '%s\n' "[OpenRung] $*"; }
die(){ printf '%s\n' "[OpenRung] 错误：$*" >&2; exit 1; }

download(){
 url="$1"; out="$2"; rm -f "$out"
 if command -v curl >/dev/null 2>&1 && curl -fL --retry 3 --connect-timeout 15 -o "$out" "$url" >/dev/null 2>&1 && [ -s "$out" ]; then return 0; fi
 rm -f "$out"
 if command -v wget >/dev/null 2>&1 && wget -q -O "$out" "$url" >/dev/null 2>&1 && [ -s "$out" ]; then return 0; fi
 if command -v uclient-fetch >/dev/null 2>&1 && uclient-fetch -q -O "$out" "$url" >/dev/null 2>&1 && [ -s "$out" ]; then return 0; fi
 die "HTTPS 下载失败：$url"
}

[ "$(id -u)" = 0 ] || die "请使用 root 用户执行。"
[ -n "$(command -v sha256sum 2>/dev/null || true)" ] || die "缺少 sha256sum。"
[ -n "$(command -v uci 2>/dev/null || true)" ] || die "缺少 UCI；当前系统不具备此 OpenWrt 包的运行环境。"

# Select the package manager from its active package database when both tools
# happen to be installed (common on transitional/custom firmware images).
if command -v apk >/dev/null 2>&1 && command -v opkg >/dev/null 2>&1; then
 if [ -f /lib/apk/db/installed ]; then
  PM=apk
 elif [ -f /usr/lib/opkg/status ] || [ -f /var/lib/opkg/status ]; then
  PM=opkg
 else
  die "同时检测到 apk 和 opkg，但无法识别活动软件包数据库。"
 fi
elif command -v apk >/dev/null 2>&1; then
 PM=apk
elif command -v opkg >/dev/null 2>&1; then
 PM=opkg
else
 die "未检测到受支持的原生包管理器（apk/opkg）。"
fi

MACHINE="$(uname -m 2>/dev/null || echo unknown)"
CLIENT=""
LUCI=""
SUM=""
PKGARCH=""

case "$MACHINE" in
 x86_64|amd64)
  if [ "$PM" = apk ]; then
   APK_ARCH="$(apk --print-arch 2>/dev/null || true)"
   case "$APK_ARCH" in
    x86_64|x86_64-openwrt-linux) ;;
    *) die "CPU 为 x86_64，但 APK 包架构不匹配：${APK_ARCH:-未知}" ;;
   esac
   CLIENT="openrung-client_9.9.9.1-r1_openwrt-apkv3_x86_64.apk"
   LUCI="luci-app-openrung_9.9.9.1-r1_openwrt-apkv3_all.apk"
   SUM="APK-SHA256SUMS-x86_64"
  else
   OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
   printf '%s\n' "$OPKG_ARCHES" | awk '$1=="arch" && ($2=="x86_64" || $2=="x86_64-openwrt-linux"){ok=1} END{exit !ok}' || die "CPU 为 x86_64，但 opkg 未声明兼容的 x86_64 包架构。"
   CLIENT="openrung-client_9.9.9.1-r1_openwrt-opkg_x86_64.ipk"
   LUCI="luci-app-openrung_9.9.9.1-r1_openwrt-opkg_all.ipk"
   SUM="IPK-SHA256SUMS-x86_64"
  fi
  ;;
 aarch64|arm64)
  [ "$PM" = opkg ] || die "当前 Release 的 ARM64 软件包为 IPK；检测到 APK，暂无 ARM64 APK 资产。"
  PKGARCH="aarch64_generic"
  CLIENT="openrung-client_${PKGARCH}.ipk"
  LUCI="luci-app-openrung_all_${PKGARCH}.ipk"
  SUM="SHA256SUMS-${PKGARCH}"
  ;;
 armv7l|armv7*)
  [ "$PM" = opkg ] || die "当前 Release 的 ARMv7 软件包为 IPK；检测到 APK，暂无 ARMv7 APK 资产。"
  PKGARCH="arm_cortex-a15_neon-vfpv4"
  CLIENT="openrung-client_${PKGARCH}.ipk"
  LUCI="luci-app-openrung_all_${PKGARCH}.ipk"
  SUM="SHA256SUMS-${PKGARCH}"
  ;;
 armv5tel|armv5*)
  [ "$PM" = opkg ] || die "当前 Release 的 ARMv5 软件包为 IPK；检测到 APK，暂无 ARMv5 APK 资产。"
  PKGARCH="arm_xscale"
  CLIENT="openrung-client_${PKGARCH}.ipk"
  LUCI="luci-app-openrung_all_${PKGARCH}.ipk"
  SUM="SHA256SUMS-${PKGARCH}"
  ;;
 armv6l|armv6*)
  die "检测到 ARMv6；Universal 9.9.9.1 未提供 ARMv6 构建。"
  ;;
 *)
  die "暂不支持 CPU 架构：$MACHINE"
  ;;
esac

# Confirm the target package architecture is actually enabled on this device.
if [ "$PM" = opkg ] && [ -n "$PKGARCH" ]; then
 OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
 printf '%s\n' "$OPKG_ARCHES" | awk -v a="$PKGARCH" '$1=="arch" && $2==a{ok=1} END{exit !ok}' || die "opkg 未声明目标架构 $PKGARCH；不会安装不匹配的 IPK。"
fi

say "设备识别：CPU=$MACHINE，包管理器=$PM，软件包架构=${PKGARCH:-x86_64}，客户端=$CLIENT"
mkdir -p "$WORK"
cd "$WORK"
rm -f "$CLIENT" "$LUCI" "$SUM" selected.sha256

download "$BASE/$SUM" "$SUM"
download "$BASE/$CLIENT" "$CLIENT"
download "$BASE/$LUCI" "$LUCI"

awk -v a="$CLIENT" -v b="$LUCI" '
 {
  n=$2
  sub(/^\*/, "", n)
  sub(/^\.\//, "", n)
  if(n==a || n==b){print; found[n]=1}
 }
 END{if(!found[a] || !found[b])exit 2}
' "$SUM" > selected.sha256 || die "SHA256 清单缺少当前设备对应软件包。"
sha256sum -c selected.sha256 || die "SHA256 校验失败，停止安装。"

# Let the native package manager resolve dependencies and reject ABI conflicts.
if [ "$PM" = opkg ]; then
 opkg update || say "警告：opkg update 未完全成功；继续尝试安装本地已校验的软件包。"
 opkg install "./$CLIENT" || die "openrung-client 安装失败；请检查依赖、ABI 和软件源。"
 opkg install "./$LUCI" || die "luci-app-openrung 安装失败；请检查依赖和软件源。"
else
 apk update || say "警告：apk update 未完全成功；继续尝试安装本地已校验的软件包。"
 apk add --allow-untrusted "./$CLIENT" || die "openrung-client 安装失败；请检查依赖、ABI 和软件源。"
 apk add --allow-untrusted "./$LUCI" || die "luci-app-openrung 安装失败；请检查依赖和软件源。"
fi

[ -x /etc/init.d/openrung ] || die "安装后未找到服务脚本。"
uci set openrung.main.enabled='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart

# Wait for the fixed local SOCKS5 listener; do not change proxy/service logic.
LISTEN=""
WAIT=0
while [ "$WAIT" -lt 30 ]; do
 if command -v ss >/dev/null 2>&1; then
  LISTEN="$(ss -lnt 2>/dev/null | grep -F '127.0.0.1:44025' || true)"
 fi
 if [ -z "$LISTEN" ] && command -v netstat >/dev/null 2>&1; then
  LISTEN="$(netstat -lnt 2>/dev/null | grep -F '127.0.0.1:44025' || true)"
 fi
 [ -n "$LISTEN" ] && break
 sleep 1
 WAIT=$((WAIT + 1))
done

[ -n "$LISTEN" ] || {
 /etc/init.d/openrung status 2>/dev/null || true
 logread 2>/dev/null | grep -iE 'openrung|44025|error|failed' | tail -40 || true
 die "软件包已安装，但等待 30 秒仍未检测到 127.0.0.1:44025 监听。"
}

say "安装完成：已检测到 SOCKS5 监听 127.0.0.1:44025。"
say "注意：本地监听不等于远端节点连通，仍需实际代理访问验收。"
