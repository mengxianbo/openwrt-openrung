#!/bin/sh
# OpenRung installer: OpenWrt 24.10.8 x86_64 / IPK only.
set -eu

REPO="mengxianbo/openwrt-openrung"
API_URL="https://api.github.com/repos/${REPO}/releases/latest"
WORK="/tmp/openrung-install"
PORT="44025"
CLIENT="openrung-client_x86_64.ipk"
LUCI="luci-app-openrung_all.ipk"
CHECKSUMS="IPK-SHA256SUMS"

say() { printf "%s\n" "[OpenRung] $*"; }
die() { printf "%s\n" "[OpenRung] 错误：$*" >&2; exit 1; }

download() {
  url="$1"; output="$2"; rm -f "$output"
  if command -v curl >/dev/null 2>&1; then
    if curl -fL --retry 3 --connect-timeout 15 -o "$output" "$url" >/dev/null 2>&1 && [ -s "$output" ]; then return 0; fi
    rm -f "$output"
  fi
  if command -v wget >/dev/null 2>&1; then
    if wget -q -O "$output" "$url" >/dev/null 2>&1 && [ -s "$output" ]; then return 0; fi
    rm -f "$output"
  fi
  if command -v uclient-fetch >/dev/null 2>&1; then
    if uclient-fetch -q -O "$output" "$url" >/dev/null 2>&1 && [ -s "$output" ]; then return 0; fi
    rm -f "$output"
  fi
  die "HTTPS 下载失败：$url；请检查网络、系统时间和 CA 证书。"
}

read_value() {
  awk -v key="$1" '
    index($0, key "=") == 1 {
      v = substr($0, length(key) + 2)
      first = substr(v, 1, 1)
      if (first == "\"" || first == sprintf("%c", 39)) v = substr(v, 2)
      n = length(v)
      last = substr(v, n, 1)
      if (last == "\"" || last == sprintf("%c", 39)) v = substr(v, 1, n - 1)
      print v
      exit
    }
  ' /etc/openwrt_release 2>/dev/null
}

[ "$(id -u)" = "0" ] || die "请使用 root 用户执行。"
[ -r /etc/openwrt_release ] || die "找不到 /etc/openwrt_release。"
ID="$(read_value DISTRIB_ID)"
RELEASE="$(read_value DISTRIB_RELEASE)"
ARCH="$(uname -m)"
[ "$ID" = "OpenWrt" ] || die "仅支持官方 OpenWrt；检测到 DISTRIB_ID=${ID:-空}。"
[ "$RELEASE" = "24.10.8" ] || die "仅支持 OpenWrt 24.10.8；当前版本为 ${RELEASE:-未知}。"
case "$ARCH" in x86_64|amd64) ;; *) die "仅支持 x86_64/amd64；当前架构为 $ARCH。" ;; esac
command -v opkg >/dev/null 2>&1 || die "未检测到 opkg；本项目只发布 IPK。"
! command -v apk >/dev/null 2>&1 || die "检测到 APK 包管理器；本项目只支持 OpenWrt 24.10.8 IPK。" 
command -v sha256sum >/dev/null 2>&1 || die "缺少 sha256sum。"
OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
printf "%s\n" "$OPKG_ARCHES" | awk '$1=="arch" && $2=="x86_64" {ok=1} END {exit !ok}' || die "opkg 未声明 x86_64 包架构。"
say "目标确认：OpenWrt 24.10.8 / x86_64 / opkg / IPK"

mkdir -p "$WORK"
cd "$WORK"
rm -f "$CLIENT" "$LUCI" "$CHECKSUMS" selected.sha256 /tmp/openrung-release-info.json
download "$API_URL" /tmp/openrung-release-info.json
RELEASE_TAG="$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' /tmp/openrung-release-info.json | head -n 1)"
PRERELEASE="$(sed -n 's/.*"prerelease"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' /tmp/openrung-release-info.json | head -n 1)"
DRAFT="$(sed -n 's/.*"draft"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' /tmp/openrung-release-info.json | head -n 1)"
case "$RELEASE_TAG" in openrung-openwrt-24.10.8-x86_64-*) ;; *) die "latest Release 不是 OpenWrt 24.10.8 x86_64 专用版本：${RELEASE_TAG:-未知}" ;; esac
[ "$PRERELEASE" = "false" ] || die "latest Release 是预发布版或状态不明。"
[ "$DRAFT" = "false" ] || die "latest Release 是草稿或状态不明。"
case "$RELEASE_TAG" in */*|*..*) die "Release 标签不安全。" ;; esac
rm -f /tmp/openrung-release-info.json
BASE="https://github.com/${REPO}/releases/download/${RELEASE_TAG}"
say "选择最新正式版：$RELEASE_TAG"

for file in "$CHECKSUMS" "$CLIENT" "$LUCI"; do
  say "下载：$file"
  download "$BASE/$file" "$file"
done
awk -v a="$CLIENT" -v b="$LUCI" '
  { n=$2; sub(/^\*/, "", n); sub(/^\.\//, "", n); if(n==a || n==b){print; found[n]=1} }
  END { if(!found[a] || !found[b]) exit 2 }
' "$CHECKSUMS" > selected.sha256 || die "IPK-SHA256SUMS 缺少客户端或 LuCI 包记录。"
sha256sum -c selected.sha256 || die "SHA256 校验失败，停止安装。"

say "开始安装两个 IPK"
# Some third-party/optional feeds may be unavailable. Require the core official
# indexes to refresh successfully, but do not abort solely because an optional
# feed (for example kenzo or small) is unavailable.
if opkg update >"$WORK/opkg-update.log" 2>&1; then
  cat "$WORK/opkg-update.log"
else
  cat "$WORK/opkg-update.log"
  for feed in core base luci packages; do
    grep -q "Updated list of available packages in /var/opkg-lists/openwrt_$feed" "$WORK/opkg-update.log" ||
      die "关键官方软件源 openwrt_$feed 更新失败；请检查网络和软件源配置。"
  done
  say "警告：部分非关键软件源更新失败，但核心官方软件源已更新，继续安装。"
fi
opkg install "./$CLIENT" || die "openrung-client 安装失败。"
opkg install "./$LUCI" || die "luci-app-openrung 安装失败。"
[ -x /etc/init.d/openrung ] || die "安装后未找到 /etc/init.d/openrung。"

uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
sleep 5

if command -v ss >/dev/null 2>&1; then
  LISTEN="$(ss -lntp 2>/dev/null | grep ":$PORT" || true)"
elif command -v netstat >/dev/null 2>&1; then
  LISTEN="$(netstat -lntp 2>/dev/null | grep ":$PORT" || true)"
else
  LISTEN=""
fi
[ -n "$LISTEN" ] || { say "软件包已安装，但未检测到 127.0.0.1:$PORT 监听；不能判定运行成功。"; exit 2; }
say "安装完成，检测到本地代理端口 $PORT 正在监听。"
printf "%s\n" "$LISTEN"
say "默认 SOCKS5：127.0.0.1:$PORT；本地监听不代表远端节点连接成功，请继续进行真实网络访问测试。"
