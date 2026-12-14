#!/bin/sh
# OpenRung Universal 9.9.9.3 — one installer for OpenWrt x86_64 and ARM.
set -eu
REPO="mengxianbo/openwrt-openrung"
RELEASE_TAG="openrung-universal-v9.9.9.3"
BASE="https://github.com/${REPO}/releases/download/${RELEASE_TAG}"
WORK="/tmp/openrung-universal-install"
AUTH_HELPER="/tmp/openrung-device-auth.sh"
API="https://api.github.com/repos/${REPO}"
say(){ printf '%s\n' "[OpenRung] $*"; }
die(){ printf '%s\n' "[OpenRung] 错误：$*" >&2; exit 1; }
api_get(){
 url="$1"; out="$2"
 printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$TOKEN" |
  curl --config - -fsS --connect-timeout 15 --retry 2 "$url" -o "$out" ||
  die "GitHub API 请求失败：$url"
}
download_asset(){
 name="$1"; out="$2"
 [ -s "$WORK/release.json" ] || die "缺少已认证的 Release 元数据。"
 i=0; asset_id=""
 while [ "$i" -lt 100 ]; do
  asset_name="$(jsonfilter -i "$WORK/release.json" -e "@.assets[$i].name" 2>/dev/null || true)"
  [ -n "$asset_name" ] || break
  if [ "$asset_name" = "$name" ]; then
   asset_id="$(jsonfilter -i "$WORK/release.json" -e "@.assets[$i].id" 2>/dev/null || true)"
   break
  fi
  i=$((i + 1))
 done
 case "$asset_id" in ''|*[!0-9]*) die "正式 Release 缺少资产：$name";; esac
 headers="$WORK/$name.headers"
 code="$(printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/octet-stream"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$TOKEN" |
  curl --config - -sS --connect-timeout 15 -D "$headers" -o "$out" -w '%{http_code}' "$API/releases/assets/$asset_id")" ||
  die "无法请求私有 Release 资产：$name"
 case "$code" in
  200) [ -s "$out" ] || die "Release 资产为空：$name" ;;
  302|301|303)
   location="$(sed -n 's/^[Ll]ocation: //p' "$headers" | tr -d '\r' | tail -n 1)"
   [ -n "$location" ] || die "GitHub 未返回 Release 资产临时下载地址：$name"
   rm -f "$out"
   curl -fLsS --retry 2 --connect-timeout 15 "$location" -o "$out" ||
    die "Release 资产下载失败：$name"
   [ -s "$out" ] || die "Release 资产为空：$name"
   ;;
  *) die "私有 Release 资产请求失败（HTTP $code）：$name" ;;
 esac
 rm -f "$headers"
}

read_value(){
 f="$1"; k="$2"; [ -r "$f" ] || return 0
 awk -v key="$k" 'index($0,key"=")==1 {v=substr($0,length(key)+2); q=substr(v,1,1); if(q=="\""||q==sprintf("%c",39)){v=substr(v,2); sub(q"$","",v)} print v; exit}' "$f"
}
[ "$(id -u)" = 0 ] || die "请使用 root 用户执行。"
[ -r /etc/openwrt_release ] || die "当前系统不是可识别的 OpenWrt。"
ID="$(read_value /etc/openwrt_release DISTRIB_ID)"
if [ "$ID" != OpenWrt ]; then
 OS_ID="$(read_value /etc/os-release ID)"
 OS_TARGET="$(read_value /etc/os-release OPENWRT_BOARD)"
 OS_ARCH="$(read_value /etc/os-release OPENWRT_ARCH)"
 DIST_TARGET="$(read_value /etc/openwrt_release DISTRIB_TARGET)"
 DIST_ARCH="$(read_value /etc/openwrt_release DISTRIB_ARCH)"
 DIST_DESC="$(read_value /etc/openwrt_release DISTRIB_DESCRIPTION)"
 case "$ID" in
  1004)
   [ "$OS_ID" = openwrt ] &&
   [ -n "$DIST_DESC" ] &&
   case "$DIST_DESC" in OpenWrt*) true ;; *) false ;; esac &&
   [ -n "$DIST_TARGET" ] && [ "$DIST_TARGET" = "$OS_TARGET" ] &&
   [ -n "$DIST_ARCH" ] && [ "$DIST_ARCH" = "$OS_ARCH" ] ||
    die "定制系统标识 1004 未通过 OpenWrt 身份、目标平台和架构一致性检查。"
   say "已识别经核验的 OpenWrt 定制发行版：$DIST_DESC"
   ;;
  *) die "当前仅开放官方 OpenWrt 或经过核验的定制 OpenWrt；检测到 ${ID:-未知}。" ;;
 esac
fi
MACHINE="$(uname -m 2>/dev/null || echo unknown)"
[ -n "$(command -v sha256sum 2>/dev/null || true)" ] || die "缺少 sha256sum。"
if command -v apk >/dev/null 2>&1 && command -v opkg >/dev/null 2>&1; then die "同时检测到 apk 和 opkg，拒绝猜测包管理器。"
elif command -v apk >/dev/null 2>&1; then PM=apk
elif command -v opkg >/dev/null 2>&1; then PM=opkg
else die "未检测到 opkg 或 apk。"; fi

case "$MACHINE" in
 x86_64|amd64)
  [ "$PM" = apk ] || [ "$PM" = opkg ] || die "不支持的包管理器。"
  if [ "$PM" = apk ]; then
   APK_ARCH="$(apk --print-arch 2>/dev/null || true)"
   case "$APK_ARCH" in x86_64|x86_64-openwrt-linux-musl) ;; *) die "APK 架构不匹配：${APK_ARCH:-未知}";; esac
   CLIENT="openrung-client_9.9.9.3-r1_openwrt-apkv3_x86_64.apk"
   LUCI="luci-app-openrung_9.9.9.3-r1_openwrt-apkv3_all.apk"
   SUM="APK-SHA256SUMS-x86_64"
  else
   OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
   printf '%s\n' "$OPKG_ARCHES" | awk '$1=="arch" && ($2=="x86_64" || $2=="x86_64-openwrt-linux"){ok=1} END{exit !ok}' || die "opkg 未声明 x86_64 包架构。"
   CLIENT="openrung-client_9.9.9.3-r1_openwrt-opkg_x86_64.ipk"
   LUCI="luci-app-openrung_9.9.9.3-r1_openwrt-opkg_all.ipk"
   SUM="IPK-SHA256SUMS-x86_64"
  fi
 ;;
 aarch64|arm64|armv7l|armv7*|armv6l|armv5tel|armv5*)
  [ "$PM" = opkg ] || die "当前 ARM 仅发布原生 IPK；APK 系统暂不支持。"
  OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
  case "$MACHINE" in
   aarch64|arm64) PKGARCH=aarch64_generic ;;
   armv7l|armv7*) PKGARCH=arm_cortex-a15_neon-vfpv4 ;;
   armv5tel|armv5*) PKGARCH=arm_xscale ;;
   armv6l) die "ARMv6 尚未纳入已构建验证的正式支持范围。" ;;
  esac
  printf '%s\n' "$OPKG_ARCHES" | awk -v a="$PKGARCH" '$1=="arch" && $2==a {ok=1} END{exit !ok}' || die "opkg 未声明匹配的包架构 $PKGARCH；拒绝安装不匹配的 IPK。"
  CLIENT="openrung-client_${PKGARCH}.ipk"
  LUCI="luci-app-openrung_all_${PKGARCH}.ipk"
  SUM="SHA256SUMS-${PKGARCH}"
 ;;
 *) die "暂不支持 CPU 架构：$MACHINE";;
esac
[ -x "$AUTH_HELPER" ] || die "缺少授权客户端 $AUTH_HELPER；请使用最新版私有仓库安装命令。"
command -v curl >/dev/null 2>&1 || die "私有仓库安装需要 curl；不会使用可能暴露令牌的 wget/uclient-fetch。"
command -v jsonfilter >/dev/null 2>&1 || die "缺少 jsonfilter。"
command -v openssl >/dev/null 2>&1 || die "缺少 openssl（需支持 Ed25519）；请先安装 openssl-util 后重试。"
TOKEN="$(cat)"
[ -n "$TOKEN" ] || die "没有收到 GitHub 辅助账号令牌。"
say "设备识别：CPU=$MACHINE，包管理器=$PM，客户端=$CLIENT"
say "正在执行一次性设备绑定授权；授权通过前不会下载或安装 OpenRung 软件包。"
printf '%s' "$TOKEN" | sh "$AUTH_HELPER" || die "设备授权失败，默认禁止安装。"
mkdir -p "$WORK"; cd "$WORK"
api_get "$API/releases/tags/$RELEASE_TAG" "$WORK/release.json"
 rm -f "$CLIENT" "$LUCI" "$SUM" selected.sha256
download_asset "$SUM" "$SUM"
download_asset "$CLIENT" "$CLIENT"
download_asset "$LUCI" "$LUCI"
unset TOKEN
awk -v a="$CLIENT" -v b="$LUCI" '{n=$2; sub(/^\*/,"",n); sub(/^\.\//,"",n); if(n==a||n==b){print; found[n]=1}} END{if(!found[a]||!found[b])exit 2}' "$SUM" > selected.sha256 || die "SHA256 清单缺少当前设备对应软件包。"
sha256sum -c selected.sha256 || die "SHA256 校验失败，停止安装。"
if [ "$PM" = opkg ]; then
 opkg update || say "警告：opkg update 未完全成功；继续尝试安装本地已校验的软件包。"
 opkg --force-downgrade --force-reinstall install "./$CLIENT" || die "openrung-client 9.9.9.3 安装失败。"
 opkg --force-downgrade --force-reinstall install "./$LUCI" || die "luci-app-openrung 9.9.9.3 安装失败。"
else
 apk update || say "警告：apk update 未完全成功；继续尝试安装本地已校验的软件包。"
 apk add --allow-untrusted "./$CLIENT" || die "openrung-client 9.9.9.3 安装失败。"
 apk add --allow-untrusted "./$LUCI" || die "luci-app-openrung 9.9.9.3 安装失败。"
fi
if [ "$PM" = opkg ]; then
 CLIENT_VER="$(opkg status openrung-client 2>/dev/null | awk -F ": " "/^Version: /{print \$2; exit}")"
 LUCI_VER="$(opkg status luci-app-openrung 2>/dev/null | awk -F ": " "/^Version: /{print \$2; exit}")"
else
 CLIENT_VER="$(apk list -I 2>/dev/null | awk "/^openrung-client-/{sub(/^openrung-client-/,\"\"); sub(/ .*/,\"\"); print; exit}")"
 LUCI_VER="$(apk list -I 2>/dev/null | awk "/^luci-app-openrung-/{sub(/^luci-app-openrung-/,\"\"); sub(/ .*/,\"\"); print; exit}")"
fi
[ "$CLIENT_VER" = "9.9.9.3-r1" ] || die "客户端版本校验失败：检测到 ${CLIENT_VER:-未安装}，要求 9.9.9.3-r1。"
[ "$LUCI_VER" = "9.9.9.3-r1" ] || die "LuCI 插件版本校验失败：检测到 ${LUCI_VER:-未安装}，要求 9.9.9.3-r1。"
[ -x /etc/init.d/openrung ] || die "安装后未找到服务脚本。"
uci set openrung.main.enabled='1'; uci commit openrung
/etc/init.d/openrung enable; /etc/init.d/openrung restart
# Wait for the proxy listener; startup can take longer on slower devices.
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
[ -n "$LISTEN" ] || { /etc/init.d/openrung status 2>/dev/null || true; logread 2>/dev/null | grep -iE 'openrung|44025|error|failed' | tail -40 || true; die "软件包已安装，但等待 30 秒仍未检测到 127.0.0.1:44025 监听。"; }
say "安装完成：已检测到 SOCKS5 监听 127.0.0.1:44025。"
say "注意：本地监听不等于远端节点连通，仍需实际代理访问验收。"
