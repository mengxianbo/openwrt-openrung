#!/bin/sh
# OpenRung Universal 9.9.9 installer: official x86_64 OpenWrt, IPK/APKv3.
set -eu

REPO="mengxianbo/openwrt-openrung"
RELEASE_TAG="openrung-universal-v9.9.9"
BASE="https://github.com/${REPO}/releases/download/${RELEASE_TAG}"
WORK="/tmp/openrung-universal-install"
PORT="44025"
APK_PACKAGE_VERSION="9.9.9-r1"
IPK_PACKAGE_VERSION="9.9.9-r1"

say() { printf '%s\n' "[OpenRung] $*"; }
die() { printf '%s\n' "[OpenRung] 错误：$*" >&2; exit 1; }

download() {
  url="$1"; output="$2"
  rm -f "$output"
  if command -v curl >/dev/null 2>&1 &&
     curl -fL --retry 3 --connect-timeout 15 -o "$output" "$url" >/dev/null 2>&1 &&
     [ -s "$output" ]; then return 0; fi
  rm -f "$output"
  if command -v wget >/dev/null 2>&1 &&
     wget -q -O "$output" "$url" >/dev/null 2>&1 &&
     [ -s "$output" ]; then return 0; fi
  rm -f "$output"
  if command -v uclient-fetch >/dev/null 2>&1 &&
     uclient-fetch -q -O "$output" "$url" >/dev/null 2>&1 &&
     [ -s "$output" ]; then return 0; fi
  die "HTTPS 下载失败：$url；请检查网络、系统时间和 CA 证书。"
}

read_value() {
  file="$1"; key="$2"
  [ -r "$file" ] || return 0
  awk -v key="$key" '
    index($0, key "=") == 1 {
      v = substr($0, length(key) + 2)
      first = substr(v, 1, 1)
      if (first == "\"" || first == sprintf("%c", 39)) {
        quote = first
        v = substr(v, 2)
        sub(quote "$", "", v)
      }
      print v
      exit
    }
  ' "$file"
}

[ "$(id -u)" = "0" ] || die "请使用 root 用户执行。"
[ -r /etc/openwrt_release ] || die "找不到 /etc/openwrt_release，当前系统不是可识别的 OpenWrt 固件。"

ID="$(read_value /etc/openwrt_release DISTRIB_ID)"
RELEASE="$(read_value /etc/openwrt_release DISTRIB_RELEASE)"
REVISION="$(read_value /etc/openwrt_release DISTRIB_REVISION)"
TARGET="$(read_value /etc/openwrt_release DISTRIB_TARGET)"
ARCH="$(uname -m 2>/dev/null || echo unknown)"

[ "$ID" = "OpenWrt" ] || die "当前仅开放官方 OpenWrt；检测到 DISTRIB_ID=${ID:-未知}。第三方固件需独立适配验收。"
[ "$TARGET" = "x86/64" ] || die "当前仅支持 x86/64 target；检测到 DISTRIB_TARGET=${TARGET:-未知}。"
case "$ARCH" in x86_64|amd64) ;; *) die "当前仅支持 x86_64/amd64 CPU；检测到 ${ARCH:-未知}。" ;; esac

# Detect package ecosystem by executable capability, not by release number.
# APK is accepted only through its native architecture-reporting interface; the build artifact is APKv3.
if command -v apk >/dev/null 2>&1; then
  PACKAGE_FORMAT="apk"
  PACKAGE_VERSION="$APK_PACKAGE_VERSION"
  command -v opkg >/dev/null 2>&1 && die "同时检测到 apk 和 opkg，包管理环境不明确，拒绝安装。"
  APK_ARCH="$(apk --print-arch 2>/dev/null || true)"
  case "$APK_ARCH" in x86_64|x86_64-openwrt-linux-musl) ;; *) die "APK 架构不受支持：${APK_ARCH:-未知}。" ;; esac
  ASSET_FAMILY="apkv3"
  CLIENT="openrung-client_${PACKAGE_VERSION}_openwrt-apkv3_x86_64.apk"
  LUCI="luci-app-openrung_${PACKAGE_VERSION}_openwrt-apkv3_all.apk"
  CHECKSUMS="APK-SHA256SUMS-x86_64"
elif command -v opkg >/dev/null 2>&1; then
  PACKAGE_FORMAT="ipk"
  PACKAGE_VERSION="$IPK_PACKAGE_VERSION"
  OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
  printf '%s\n' "$OPKG_ARCHES" | awk '$1=="arch" && ($2=="x86_64" || $2=="x86_64-openwrt-linux") {ok=1} END {exit !ok}' ||
    die "opkg 未声明受支持的 x86_64 包架构；当前包 ABI 无法确认。"
  ASSET_FAMILY="opkg"
  CLIENT="openrung-client_${PACKAGE_VERSION}_openwrt-opkg_x86_64.ipk"
  LUCI="luci-app-openrung_${PACKAGE_VERSION}_openwrt-opkg_all.ipk"
  CHECKSUMS="IPK-SHA256SUMS-x86_64"
else
  die "未检测到受支持的原生包管理器（opkg 或 apk-tools v3）。"
fi

command -v sha256sum >/dev/null 2>&1 || die "缺少 sha256sum，无法安全校验安装包。"

say "自动识别完成：${ID} ${RELEASE:-rolling} (${REVISION:-revision unknown}) / ${TARGET:-unknown} / ${ARCH} / ${PACKAGE_FORMAT}"
say "已匹配包管理器通用资产：${ASSET_FAMILY}（${PACKAGE_FORMAT}）"

mkdir -p "$WORK"
cd "$WORK"
rm -f "$CLIENT" "$LUCI" "$CHECKSUMS" selected.sha256
download "$BASE/$CHECKSUMS" "$CHECKSUMS"
download "$BASE/$CLIENT" "$CLIENT"
download "$BASE/$LUCI" "$LUCI"

awk -v a="$CLIENT" -v b="$LUCI" '
  { n=$2; sub(/^\*/, "", n); sub(/^\.\//, "", n); if(n==a || n==b){print; found[n]=1} }
  END { if(!found[a] || !found[b]) exit 2 }
' "$CHECKSUMS" > selected.sha256 || die "SHA256 清单缺少当前固件对应的客户端或 LuCI 包。"
sha256sum -c selected.sha256 || die "SHA256 校验失败，已停止安装。"

if [ "$PACKAGE_FORMAT" = "ipk" ]; then
  say "更新 opkg 软件索引"
  opkg update || die "opkg update 失败；请先修复系统软件源后重试。"
  say "安装 OpenRung 客户端和 LuCI IPK"
  opkg install "./$CLIENT" || die "openrung-client 安装失败。"
  opkg install "./$LUCI" || die "luci-app-openrung 安装失败。"
else
  say "更新 apk 软件索引"
  apk update || die "apk update 失败；请先修复系统软件源后重试。"
  say "安装 OpenRung 原生 APKv3 软件包"
  apk add --allow-untrusted "./$CLIENT" || die "openrung-client APK 安装失败。"
  apk add --allow-untrusted "./$LUCI" || die "luci-app-openrung APK 安装失败。"
fi
[ -x /etc/init.d/openrung ] || die "安装后未找到 /etc/init.d/openrung。"

uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
sleep 5

if command -v ss >/dev/null 2>&1; then
  LISTEN="$(ss -lnt 2>/dev/null | grep -F '127.0.0.1:'"$PORT" || true)"
elif command -v netstat >/dev/null 2>&1; then
  LISTEN="$(netstat -lnt 2>/dev/null | grep -E '127\\.0\\.0\\.1:'"$PORT"'([[:space:]]|$)' || true)"
else
  LISTEN=""
fi
[ -n "$LISTEN" ] || {
  say "软件包已安装，但未检测到 127.0.0.1:$PORT 监听；不能判定服务启动成功。"
  /etc/init.d/openrung status 2>/dev/null || true
  exit 2
}
say "安装完成：已检测到 SOCKS5 本地监听 127.0.0.1:$PORT。"
printf '%s\n' "$LISTEN"
say "注意：本地监听不等于远端节点已连通，请继续执行实际代理访问测试。"
