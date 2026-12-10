#!/bin/sh
# OpenRung Universal auto-detecting installer
set -eu
REPO="mengxianbo/openwrt-openrung"
API_URL="https://api.github.com/repos/$REPO/releases/latest"
WORK="/tmp/openrung-install"
PORT=44025
say(){ printf '%s\n' "[OpenRung] $*"; }
die(){ printf '%s\n' "[OpenRung] 错误：$*" >&2; exit 1; }
download(){
 url="$1"; out="$2"; rm -f "$out"
 if command -v curl >/dev/null 2>&1 && curl -fL --retry 3 --connect-timeout 15 -o "$out" "$url" >/dev/null 2>&1 && [ -s "$out" ]; then return 0; fi
 rm -f "$out"
 if command -v wget >/dev/null 2>&1 && wget -q -O "$out" "$url" >/dev/null 2>&1 && [ -s "$out" ]; then return 0; fi
 rm -f "$out"
 if command -v uclient-fetch >/dev/null 2>&1 && uclient-fetch -q -O "$out" "$url" >/dev/null 2>&1 && [ -s "$out" ]; then return 0; fi
 die "HTTPS 下载失败：$url；请检查网络、系统时间和 CA 证书。"
}
rv(){ awk -v key="$1" 'index($0,key"=")==1 {v=substr($0,length(key)+2);f=substr(v,1,1);if(f=="\""||f==sprintf("%c",39))v=substr(v,2);n=length(v);l=substr(v,n,1);if(l=="\""||l==sprintf("%c",39))v=substr(v,1,n-1);print v;exit}' /etc/openwrt_release 2>/dev/null; }
jv(){ key="$1"; file="$2"; if command -v jsonfilter >/dev/null 2>&1; then jsonfilter -i "$file" -e "@.$key" 2>/dev/null | head -n1; else sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$file" | head -n1; fi; }
hasarch(){ opkg print-architecture 2>/dev/null | awk -v a="$1" '$1=="arch"&&$2==a{ok=1}END{exit !ok}'; }
verify(){ f="$1"; awk -v f="$f" '{n=$2;sub(/^\*/,"",n);sub(/^\.\/,"",n);if(n==f){print;ok=1}}END{if(!ok)exit 1}' SHA256SUMS > selected.sha256 || die "SHA256SUMS 缺少 $f 的记录。"; sha256sum -c selected.sha256 || die "$f SHA256 校验失败，停止安装。"; }
[ "$(id -u)" = 0 ] || die "请使用 root 用户执行。"
[ -r /etc/openwrt_release ] || die "找不到 /etc/openwrt_release。"
command -v sha256sum >/dev/null 2>&1 || die "缺少 sha256sum，无法校验安装包。"
DISTRO="$(rv DISTRIB_ID)"; RELEASE="$(rv DISTRIB_RELEASE)"; TARGET="$(rv DISTRIB_TARGET)"; DIST_ARCH="$(rv DISTRIB_ARCH)"
MACHINE="$(uname -m 2>/dev/null || true)"
[ -n "$RELEASE" ] && [ -n "$MACHINE" ] || die "无法识别固件版本或 CPU 架构。"
if command -v apk >/dev/null 2>&1 && apk --print-arch >/dev/null 2>&1; then PM=apk; APK_ARCH="$(apk --print-arch 2>/dev/null | head -n1)"
elif command -v opkg >/dev/null 2>&1; then PM=opkg; APK_ARCH=""
else die "未检测到可用的 opkg 或 APKv3。"; fi
if [ "$PM" = apk ]; then
 [ "$RELEASE" = 25.12.6 ] || die "APKv3 当前仅构建于 OpenWrt 25.12.6；检测到 $RELEASE。"
 case "$APK_ARCH" in x86_64|amd64) CLIENT=openrung-client_x86_64.apk ;; *) die "APKv3 当前仅提供 x86_64，检测到 $APK_ARCH。" ;; esac
 LUCI=luci-app-openrung_all.apk; FORMAT=APKv3
else
 case "$MACHINE" in
  x86_64|amd64)
   case "$RELEASE" in 23.05*) : ;; 24.10.3|24.10.8) : ;; *) die "x86_64 IPK 自动安装仅支持已验收的 OpenWrt 23.05（实机）及 24.10.3；当前 $RELEASE。" ;; esac
   hasarch x86_64 || die "opkg 未声明 x86_64 ABI。"; CLIENT=openrung-client_x86_64.ipk ;;
  aarch64|arm64)
   [ "$RELEASE" = 24.10.3 ] || die "ARM64 IPK 当前仅适用于 OpenWrt 24.10.3。"
   hasarch aarch64_generic || die "设备未声明 aarch64_generic ABI。"; CLIENT=openrung-client_aarch64_generic.ipk ;;
  armv7l|armv7*)
   [ "$RELEASE" = 24.10.3 ] || die "ARMv7 IPK 当前仅适用于 OpenWrt 24.10.3。"
   hasarch arm_cortex-a15_neon-vfpv4 || die "设备未声明 arm_cortex-a15_neon-vfpv4 ABI。"; CLIENT=openrung-client_arm_cortex-a15_neon-vfpv4.ipk ;;
  armv5*)
   [ "$RELEASE" = 24.10.3 ] || die "ARMv5 IPK 当前仅适用于 OpenWrt 24.10.3。"
   hasarch arm_xscale || die "设备未声明 arm_xscale ABI。"; CLIENT=openrung-client_arm_xscale.ipk ;;
  *) die "暂不支持 CPU 架构 $MACHINE。" ;;
 esac
 LUCI=luci-app-openrung_all.ipk; FORMAT=IPK
fi
ARCH_INFO="$DIST_ARCH"; [ -n "$ARCH_INFO" ] || ARCH_INFO="$APK_ARCH"; [ -n "$ARCH_INFO" ] || ARCH_INFO=unknown
say "识别结果：系统=$DISTRO 版本=$RELEASE Target=$TARGET CPU=$MACHINE 包管理器=$PM 架构=$ARCH_INFO"
say "安装包：$CLIENT + $LUCI ($FORMAT)"
EXPECTED_TAG=""
if [ "$PM" = opkg ] && [ "$MACHINE" = "x86_64" ] && [ "$RELEASE" = "24.10.8" ]; then
 EXPECTED_TAG="openrung-openwrt-24.10.8-x86_64-v1.2.7+r1"
 API_URL="https://api.github.com/repos/$REPO/releases/tags/$EXPECTED_TAG"
fi
mkdir -p "$WORK"; cd "$WORK"; rm -f "$CLIENT" "$LUCI" SHA256SUMS selected.sha256 release.json
download "$API_URL" release.json
TAG="$(jv tag_name release.json)"; PRE="$(jv prerelease release.json)"; DRAFT="$(jv draft release.json)"
if [ -n "$EXPECTED_TAG" ]; then
 [ "$TAG" = "$EXPECTED_TAG" ] || die "24.10.8 x86_64 专版 Release 标签不匹配：$TAG"
else
 case "$TAG" in openrung-universal-v*) : ;; *) die "Latest Release 不是 Universal 通用版（检测到 $TAG），为避免误装专版而停止。" ;; esac
fi
[ "$PRE" = false ] && [ "$DRAFT" = false ] || die "Release 为预发布版、草稿或状态不明。"
case "$TAG" in */*|*..*) die "Release 标签格式不安全。" ;; esac
BASE="https://github.com/$REPO/releases/download/$TAG"
if [ -n "$EXPECTED_TAG" ]; then say "采用 OpenWrt 24.10.8 x86_64 正式专版：$TAG"; else say "采用最新正式通用版：$TAG"; fi
download "$BASE/SHA256SUMS" SHA256SUMS
download "$BASE/$CLIENT" "$CLIENT"; download "$BASE/$LUCI" "$LUCI"
verify "$CLIENT"; verify "$LUCI"
say "SHA256 校验通过，安装软件包。"
if [ "$PM" = opkg ]; then opkg install "./$CLIENT" "./$LUCI" || die "IPK 安装失败，请检查固件依赖和软件源。"
else apk add --allow-untrusted "./$CLIENT" "./$LUCI" || die "APKv3 安装失败，请检查固件依赖和软件源。"; fi
command -v uci >/dev/null 2>&1 || die "安装完成但缺少 uci，无法配置服务。"
uci set openrung.main.enabled='1'; uci set openrung.main.mode='proxy'; uci commit openrung
[ -x /etc/init.d/openrung ] || die "未找到 /etc/init.d/openrung。"
/etc/init.d/openrung enable; /etc/init.d/openrung restart; sleep 5
if command -v ss >/dev/null 2>&1; then LISTEN="$(ss -lnt 2>/dev/null | grep ":$PORT" || true)"
elif command -v netstat >/dev/null 2>&1; then LISTEN="$(netstat -lnt 2>/dev/null | grep ":$PORT" || true)"
else LISTEN=""; fi
[ -n "$LISTEN" ] || { say "安装和服务配置已完成，但未检测到端口 $PORT 监听；请查看 logread -e openrung。"; exit 2; }
say "安装完成，检测到本地代理端口 $PORT 正在监听。"; printf '%s\n' "$LISTEN"
say "SOCKS5：127.0.0.1:$PORT；本地监听不代表远端节点已连通，请进行实际网络测试。"
