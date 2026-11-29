#!/bin/sh
# OpenRung unified x86_64 installer: detects firmware family and APK/IPK.
set -eu

REPO="mengxianbo/openwrt-openrung"
TAG="openrung-x86_64-universal-v1.0.0"
BASE="https://github.com/${REPO}/releases/download/${TAG}"
WORK="/tmp/openrung-universal-install"
PORT="44025"

say(){ printf '%s\n' "[OpenRung] $*"; }
die(){ printf '%s\n' "[OpenRung] ERROR: $*" >&2; exit 1; }
readv(){ sed -n "s/^$1=//p" /etc/openwrt_release 2>/dev/null | head -n 1 | tr -d "'\""; }

[ "$(id -u)" = 0 ] || die "请使用 root 用户运行。"
[ -r /etc/openwrt_release ] || die "未检测到 OpenWrt 系统信息。"
TARGET="$(readv DISTRIB_TARGET)"
ARCH="$(readv DISTRIB_ARCH)"
ID="$(readv DISTRIB_ID)"
DESC="$(readv DISTRIB_DESCRIPTION)"
[ -n "$TARGET" ] || die "无法识别固件目标平台。"
[ "$TARGET" = "x86/64" ] || die "此正式版仅支持 x86_64（检测到：$TARGET）。"
case "$ARCH" in x86_64|x86-64|amd64) ;; *) die "CPU 架构不匹配：$ARCH";; esac

if command -v apk >/dev/null 2>&1; then PM=apk; EXT=apk
elif command -v opkg >/dev/null 2>&1; then PM=opkg; EXT=ipk
else die "未找到 apk 或 opkg 包管理器。"; fi

IDENT="$(printf '%s %s' "$ID" "$DESC" | tr '[:upper:]' '[:lower:]')"
case "$IDENT" in
  *immortalwrt*) FAMILY="immortalwrt-25.12.2" ;;
  *istoreos*) FAMILY="istoreos" ;;
  *lede*) FAMILY="lede" ;;
  *x-wrt*|*xwrt*) FAMILY="x-wrt" ;;
  *kwrt*) FAMILY="kwrt" ;;
  *openwrt*) if [ "$EXT" = apk ]; then FAMILY="openwrt-25.12.6"; else FAMILY="openwrt-24.10.8"; fi ;;
  *) if [ "$EXT" = apk ]; then FAMILY="openwrt-25.12.6"; else FAMILY="openwrt-24.10.8"; fi
     say "未识别发行版标识（$ID）；按 x86_64 + $PM 选择 OpenWrt 基线包，并由包管理器检查依赖。" ;;
esac

CLIENT="openrung-client-${FAMILY}.${EXT}"
LUCI="luci-app-openrung-${FAMILY}.${EXT}"
for c in wget sha256sum uci; do command -v "$c" >/dev/null 2>&1 || die "缺少命令：$c"; done

say "发行版：${ID:-未知} / ${DESC:-未知}"
say "平台：$TARGET；架构：$ARCH；包管理器：$PM"
say "自动选择构建：$FAMILY"
mkdir -p "$WORK"; cd "$WORK"
fetch(){ wget -q -O "$2" "$BASE/$1" || die "下载失败：$1"; [ -s "$2" ] || die "文件为空：$1"; }
fetch "$CLIENT" "$CLIENT"
fetch "$LUCI" "$LUCI"
fetch "$CLIENT.sha256" "$CLIENT.sha256"
fetch "$LUCI.sha256" "$LUCI.sha256"
sha256sum -c "$CLIENT.sha256" >/dev/null || die "核心包 SHA256 校验失败。"
sha256sum -c "$LUCI.sha256" >/dev/null || die "LuCI 包 SHA256 校验失败。"

say "开始安装软件包"
if [ "$PM" = apk ]; then
  apk add --allow-untrusted "./$CLIENT" "./$LUCI" || die "APK 安装失败：请检查依赖与固件 ABI。"
else
  opkg install "./$CLIENT" || die "核心 IPK 安装失败：请检查依赖与固件 ABI。"
  opkg install "./$LUCI" || die "LuCI IPK 安装失败：请检查依赖与固件 ABI。"
fi

[ -x /etc/init.d/openrung ] || die "安装后未找到 OpenRung 服务脚本。"
uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci set openrung.main.proxy_port="$PORT"
uci set openrung.main.passwall_guard='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
sleep 5
/etc/init.d/openrung status || true
if command -v ss >/dev/null 2>&1; then LISTEN="$(ss -lnt 2>/dev/null | grep ":$PORT" || true)"
elif command -v netstat >/dev/null 2>&1; then LISTEN="$(netstat -lnt 2>/dev/null | grep ":$PORT" || true)"
else LISTEN=""; fi
[ -n "$LISTEN" ] || die "软件包已安装，但 $PORT 尚未监听；请运行：logread -e openrung | tail -50"
say "安装完成，端口 $PORT 正在监听。"
printf '%s\n' "$LISTEN"
