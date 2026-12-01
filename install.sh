#!/bin/sh
# OpenRung x86_64 / ARM64 / ARMv7 多架构统一正式版安装器
# 仅安装本 Release 已构建的 x86_64、ARM64 和 ARMv7 目标；不跨 ABI 猜测安装。
set -eu

REPO="mengxianbo/openwrt-openrung"
TAG=""
API_URL="https://api.github.com/repos/${REPO}/releases/latest"
BASE=""
WORK="/tmp/openrung-install"
PORT="44025"

say() { printf '%s\n' "[OpenRung] $*"; }
die() { printf '%s\n' "[OpenRung] 错误：$*" >&2; exit 1; }

# 兼容 OpenWrt BusyBox wget、uclient-fetch 和 curl，避免不同固件下载器差异。
download() {
  url="$1"
  output="$2"
  rm -f "$output"

  # 不以“命令存在”作为可用依据：部分 OpenWrt 的 uclient-fetch 没有 TLS。
  if command -v curl >/dev/null 2>&1; then
    if curl -fL --retry 2 --connect-timeout 15 -o "$output" "$url" >/dev/null 2>&1 && [ -s "$output" ]; then
      return 0
    fi
    rm -f "$output"
  fi

  if command -v wget >/dev/null 2>&1; then
    if wget -q -O "$output" "$url" >/dev/null 2>&1 && [ -s "$output" ]; then
      return 0
    fi
    rm -f "$output"
  fi

  if command -v uclient-fetch >/dev/null 2>&1; then
    if uclient-fetch -q -O "$output" "$url" >/dev/null 2>&1 && [ -s "$output" ]; then
      return 0
    fi
    rm -f "$output"
  fi

  die "所有下载工具均无法通过 HTTPS 下载：$url。请检查 TLS/CA 证书或网络。"
}
read_value() {
  # Parse exact keys with awk; avoid sed/shell quoting differences on vendor BusyBox.
  awk -v key="$1" '
    index($0, key "=") == 1 {
      value = substr($0, length(key) + 2)
      first = substr(value, 1, 1)
      if (first == "\"" || first == sprintf("%c", 39)) value = substr(value, 2)
      n = length(value)
      last = substr(value, n, 1)
      if (last == "\"" || last == sprintf("%c", 39)) value = substr(value, 1, n - 1)
      print value
      exit
    }
  ' /etc/openwrt_release 2>/dev/null
}
lower() {
  # BusyBox tr on some vendor firmware can corrupt character-class mappings
  # (e.g. OpenWrt -> OwenWrt). Use awk's POSIX tolower() instead.
  printf '%s\n' "$1" | awk '{ print tolower($0) }'
}

[ "$(id -u)" = "0" ] || die "请使用 root 用户执行。"
[ -r /etc/openwrt_release ] || die "找不到 /etc/openwrt_release；本安装器仅适用于 OpenWrt 系列固件。"
ID="$(read_value DISTRIB_ID)"
DESC="$(read_value DISTRIB_DESCRIPTION)"
RELEASE="$(read_value DISTRIB_RELEASE)"
CPU_ARCH="$(uname -m)"
if command -v apk >/dev/null 2>&1; then
  PM="apk"
elif command -v opkg >/dev/null 2>&1; then
  PM="opkg"
else
  die "未检测到 apk 或 opkg 包管理器。"
fi

# ARM supports APK on verified OpenWrt 25.12 armsr ABI targets and IPK on legacy opkg firmware.
case "$CPU_ARCH" in
  aarch64|arm64)
    if [ "$PM" = "apk" ]; then
      ARCH="$(apk --print-arch 2>/dev/null || true)"
      FW="arm64-apk"
      CHECKSUMS="ARM-APK-SHA256SUMS"
      EXPECT_PM="apk"
      case "$ARCH" in
        aarch64_generic)
          CLIENT="openrung-client-arm64-aarch64_generic.apk"
          LUCI="luci-app-openrung-arm64-aarch64_generic.apk" ;;
        *) die "当前 ARM64 APK ABI=$ARCH 尚无本项目正式构建包；不会错误安装其他 ABI。" ;;
      esac
    else
    OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
    FW="arm64"
    CHECKSUMS="ARM-SHA256SUMS"
    EXPECT_PM="opkg"
    case "$OPKG_ARCHES" in
      *aarch64_cortex-a76*) ARCH="aarch64_cortex-a76"; SUFFIX="aarch64-cortex-a76" ;;
      *aarch64_cortex-a72*) ARCH="aarch64_cortex-a72"; SUFFIX="aarch64-cortex-a72" ;;
      *aarch64_cortex-a53*) ARCH="aarch64_cortex-a53"; SUFFIX="aarch64-cortex-a53" ;;
      *aarch64_armv8-a*) ARCH="aarch64_armv8-a"; SUFFIX="aarch64-armv8-a" ;;
      *aarch64_generic*) ARCH="aarch64_generic"; SUFFIX="arm64" ;;
      *) die "opkg 未声明本项目已构建的 ARM64 软件包架构；拒绝安装。" ;;
    esac
    CLIENT="openrung-client-$SUFFIX.ipk"
    LUCI="luci-app-openrung-$SUFFIX.ipk"
    fi
    ;;
  armv7l|armv6l|armv5l|armv7|arm)
    if [ "$PM" = "apk" ]; then
      ARCH="$(apk --print-arch 2>/dev/null || true)"
      FW="arm32-apk"
      CHECKSUMS="ARM-APK-SHA256SUMS"
      EXPECT_PM="apk"
      case "$ARCH" in
        arm_cortex-a15_neon-vfpv4)
          CLIENT="openrung-client-arm32-arm_cortex-a15_neon-vfpv4.apk"
          LUCI="luci-app-openrung-arm32-arm_cortex-a15_neon-vfpv4.apk" ;;
        *) die "当前 ARM32 APK ABI=$ARCH 尚无本项目正式构建包；不会错误安装其他 ABI。" ;;
      esac
    else
    OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
    FW="arm32"
    CHECKSUMS="ARM-SHA256SUMS"
    EXPECT_PM="opkg"
    # Prefer the most specific ABI that the firmware explicitly advertises.
    if printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a15_neon-vfpv4([[:space:]]|$)'; then
      ARCH="arm_cortex-a15_neon-vfpv4"; SUFFIX="arm-cortex-a15"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a9_vfpv3-d16([[:space:]]|$)'; then
      ARCH="arm_cortex-a9_vfpv3-d16"; SUFFIX="arm-cortex-a9-vfpv3-d16"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a9_vfpv3([[:space:]]|$)'; then
      ARCH="arm_cortex-a9_vfpv3"; SUFFIX="arm-cortex-a9-vfpv3"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a9_neon([[:space:]]|$)'; then
      ARCH="arm_cortex-a9_neon"; SUFFIX="arm-cortex-a9-neon"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a9([[:space:]]|$)'; then
      ARCH="arm_cortex-a9"; SUFFIX="arm-cortex-a9"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a8_vfpv3([[:space:]]|$)'; then
      ARCH="arm_cortex-a8_vfpv3"; SUFFIX="arm-cortex-a8"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a7_neon-vfpv4([[:space:]]|$)'; then
      ARCH="arm_cortex-a7_neon-vfpv4"; SUFFIX="arm-cortex-a7-neon"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a7([[:space:]]|$)'; then
      ARCH="arm_cortex-a7"; SUFFIX="arm32"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a5_neon-vfpv4([[:space:]]|$)'; then
      ARCH="arm_cortex-a5_neon-vfpv4"; SUFFIX="arm-cortex-a5-neon"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_cortex-a5([[:space:]]|$)'; then
      ARCH="arm_cortex-a5"; SUFFIX="arm-cortex-a5"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_arm1176jzf-s_vfp([[:space:]]|$)'; then
      ARCH="arm_arm1176jzf-s_vfp"; SUFFIX="arm-arm1176"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_mpcore_vfp([[:space:]]|$)'; then
      ARCH="arm_mpcore_vfp"; SUFFIX="arm-mpcore"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_arm926ej-s([[:space:]]|$)'; then
      ARCH="arm_arm926ej-s"; SUFFIX="arm-arm926"
    elif printf '%s\n' "$OPKG_ARCHES" | grep -Eq '(^|[[:space:]])arm_xscale([[:space:]]|$)'; then
      ARCH="arm_xscale"; SUFFIX="arm-xscale"
    else
      die "opkg 未声明本项目已构建的 ARM32 软件包架构；拒绝安装。"
    fi
    CLIENT="openrung-client-$SUFFIX.ipk"
    LUCI="luci-app-openrung-$SUFFIX.ipk"
    fi
    ;;

  x86_64|amd64)
    [ -r /etc/openwrt_release ] || die "找不到 /etc/openwrt_release；本安装器仅适用于 OpenWrt 系列固件。"
    ;;
  *)
    die "暂不支持 CPU 架构：$CPU_ARCH。当前正式版包含 x86_64，以及本项目已构建的 ARM64/ARM32 小端 ABI。"
    ;;
esac

# ARM 包按实际 package ABI 选择；同时识别固件发行版用于日志和审计，
# 不把 CPU 架构相同误当成所有固件版本都兼容。
case "$CPU_ARCH" in
  aarch64|arm64|armv7l|armv7|armv6l|armv5l|arm)
    ARM_OS_ID="$(lower "$ID")"
    ARM_OS_DESC="$(lower "$DESC")"
    ARM_OS_RELEASE="$(lower "$RELEASE")"
    if [ -r /etc/os-release ]; then
      [ -n "$ARM_OS_ID" ] || ARM_OS_ID="$(lower "$(sed -n 's/^ID=//p' /etc/os-release | head -n 1 | tr -d '\\"')")"
      [ -n "$ARM_OS_DESC" ] || ARM_OS_DESC="$(lower "$(sed -n 's/^PRETTY_NAME=//p' /etc/os-release | head -n 1 | tr -d '\\"')")"
      [ -n "$ARM_OS_RELEASE" ] || ARM_OS_RELEASE="$(lower "$(sed -n 's/^VERSION_ID=//p' /etc/os-release | head -n 1 | tr -d '\\"')")"
    fi
    ARM_FW_TEXT="$ARM_OS_ID $ARM_OS_DESC"
    case "$ARM_FW_TEXT" in
      *istoreos*|*i-store-os*) ARM_FW_NAME="iStoreOS" ;;
      *immortalwrt*) ARM_FW_NAME="ImmortalWrt" ;;
      *lede*) ARM_FW_NAME="LEDE" ;;
      *kwrt*|*koolshare*) ARM_FW_NAME="KWRT" ;;
      *x-wrt*|*xwrt*) ARM_FW_NAME="X-WRT" ;;
      *openwrt*) ARM_FW_NAME="OpenWrt" ;;
      *) ARM_FW_NAME="OpenWrt-compatible derivative (unclassified)" ;;
    esac
    say "ARM 固件识别：$ARM_FW_NAME；ID=${ARM_OS_ID:-未知}；版本=${ARM_OS_RELEASE:-未知}；ABI=$ARCH；包管理器=$PM"
    ;;
esac

for cmd in sha256sum uci sed awk grep; do
  command -v "$cmd" >/dev/null 2>&1 || die "缺少命令：$cmd"
done

if [ "$CPU_ARCH" = "x86_64" ] || [ "$CPU_ARCH" = "amd64" ]; then
  # Universal x86_64 detection: combine OpenWrt release variables, os-release,
  # package manager and ABI. Never select a package solely from CPU architecture.
  # Confirm the package ABI using the active package manager, not CPU name alone.
  if [ "$PM" = "apk" ]; then
    ARCH="$(apk --print-arch 2>/dev/null || true)"
    [ "$ARCH" = "x86_64" ] || die "APK 报告的包架构为 ${ARCH:-未知}，不是已构建的 x86_64 ABI。"
    DIST_ARCH="$(read_value DISTRIB_ARCH)"
    [ -z "$DIST_ARCH" ] || [ "$DIST_ARCH" = "x86_64" ] || die "固件 DISTRIB_ARCH=$DIST_ARCH 与 APK ABI=$ARCH 不一致。"
  else
    OPKG_ARCHES="$(opkg print-architecture 2>/dev/null || true)"
    printf '%s\\n' "$OPKG_ARCHES" | awk '$1 == "arch" && $2 == "x86_64" {found=1} END {exit !found}' \
      || die "opkg 未明确声明 x86_64 软件包架构；拒绝仅凭 uname -m 安装。"
    ARCH="x86_64"
    DIST_ARCH="$(read_value DISTRIB_ARCH)"
    [ -z "$DIST_ARCH" ] || [ "$DIST_ARCH" = "x86_64" ] || die "固件 DISTRIB_ARCH=$DIST_ARCH 与 opkg ABI=$ARCH 不一致。"
  fi

  OS_ID="$(lower "$(read_value DISTRIB_ID)")"
  OS_DESC="$(lower "$(read_value DISTRIB_DESCRIPTION)")"
  OS_RELEASE="$(lower "$(read_value DISTRIB_RELEASE)")"
  # Some vendor builds omit one or more OpenWrt release keys. Fall back to
  # exact ID/VERSION_ID/PRETTY_NAME fields, never to ID_LIKE for distro identity.
  if [ -r /etc/os-release ]; then
    [ -n "$OS_ID" ] || OS_ID="$(lower "$(sed -n 's/^ID=//p' /etc/os-release | head -n 1 | tr -d '\\"')")"
    [ -n "$OS_DESC" ] || OS_DESC="$(lower "$(sed -n 's/^PRETTY_NAME=//p' /etc/os-release | head -n 1 | tr -d '\\"')")"
    [ -n "$OS_RELEASE" ] || OS_RELEASE="$(lower "$(sed -n 's/^VERSION_ID=//p' /etc/os-release | head -n 1 | tr -d '\\"')")"
  fi
  OS_TEXT="$(lower "$ID $DESC $RELEASE")"
  OS_EXTRA=""
  if [ -r /etc/os-release ]; then
    # ID_LIKE describes compatibility ancestry, not the installed distribution.
    OS_EXTRA="$(lower "$(sed -n -e 's/^ID=//p' -e 's/^PRETTY_NAME=//p' -e 's/^VERSION_ID=//p' /etc/os-release | tr -d '\\"')")"
  fi
  BOARD_TEXT=""
  if command -v ubus >/dev/null 2>&1; then
    BOARD_TEXT="$(lower "$(ubus call system board 2>/dev/null | tr '\n' ' ')")"
  fi
  DETECT_TEXT="$(lower "$OS_ID $OS_DESC $OS_RELEASE $OS_TEXT $OS_EXTRA $BOARD_TEXT")"
  # Firmware identity is detected only from the running system; no environment override is accepted.
  FW=""

  # Prefer the exact installed distribution ID. Do not let ID_LIKE or
  # generic compatibility text override an explicit OpenWrt identity.
  if [ -z "$FW" ]; then
    case "$OS_ID" in
      openwrt)
        case "$PM:$RELEASE" in
          apk:25.12.6*) FW="openwrt-25.12.6" ;;
          opkg:24.10.8*) FW="openwrt-24.10.8" ;;
          opkg:23.05.6*) FW="openwrt-23.05.6" ;;
          apk:25.12-SNAPSHOT*) FW="openwrt-25.12-snapshot" ;;
          apk:SNAPSHOT*)
            die "已识别为 OpenWrt SNAPSHOT，但版本标识不完整；请确认 DISTRIB_RELEASE 后再安装。" ;;
          *)
            die "已识别为官方 OpenWrt，但版本 $RELEASE / 包管理器 $PM 不在当前正式版已构建兼容范围内。" ;;
        esac
        ;;
      istoreos|i-store-os) FW="istoreos" ;;
      immortalwrt) FW="immortalwrt-25.12.2" ;;
      x-wrt|xwrt) FW="x-wrt" ;;
      kwrt|koolshare) FW="kwrt" ;;
      lede) FW="lede" ;;
      *)
        case "$DETECT_TEXT" in
          *istoreos*|*i-store-os*) FW="istoreos" ;;
          *immortalwrt*) FW="immortalwrt-25.12.2" ;;
          *x-wrt*|*xwrt*) FW="x-wrt" ;;
          *kwrt*|*koolshare*) FW="kwrt" ;;
          *lede*)
            [ "$PM" = "opkg" ] || die "系统描述含 LEDE 兼容标记，但实际包管理器为 $PM；拒绝将其识别为 LEDE IPK 固件。"
            FW="lede" ;;
        esac
        ;;
    esac
  fi

  # Kiddin' and other OpenWrt 23.05 derivatives may expose numeric DISTRIB_ID
  # and omit the word OpenWrt from DESCRIPTION. Preserve this verified path.
  if [ -z "$FW" ] && [ "$PM" = "opkg" ]; then
    case "$RELEASE" in
      23.05*) FW="lede" ;;
    esac
  fi

  [ -n "$FW" ] || die "无法安全识别 x86_64 固件：ID=${OS_ID:-空} RELEASE=${RELEASE:-空} VERSION_ID=${OS_RELEASE:-空} PM=$PM ARCH=$ARCH DESC=${OS_DESC:-空}；请提交以上输出，不会猜测安装包。"

  case "$FW" in
    openwrt-25.12-snapshot)
      CLIENT="openrung-client-openwrt-25.12-SNAPSHOT.apk"; LUCI="luci-app-openrung-openwrt-25.12-SNAPSHOT.apk"; EXPECT_PM="apk" ;;
    openwrt-25.12.6)
      CLIENT="openrung-client-openwrt-25.12.6.apk"; LUCI="luci-app-openrung-openwrt-25.12.6.apk"; EXPECT_PM="apk" ;;
    openwrt-24.10.8)
      CLIENT="openrung-client-openwrt-24.10.8.ipk"; LUCI="luci-app-openrung-openwrt-24.10.8.ipk"; EXPECT_PM="opkg" ;;
    openwrt-23.05.6)
      CLIENT="openrung-client-openwrt-23.05.6.ipk"; LUCI="luci-app-openrung-openwrt-23.05.6.ipk"; EXPECT_PM="opkg" ;;
    immortalwrt-25.12.2)
      CLIENT="openrung-client-immortalwrt-25.12.2.apk"; LUCI="luci-app-openrung-immortalwrt-25.12.2.apk"; EXPECT_PM="apk" ;;
    lede)
      CLIENT="openrung-client-lede.ipk"; LUCI="luci-app-openrung-lede.ipk"; EXPECT_PM="opkg" ;;
    istoreos)
      CLIENT="openrung-client-istoreos.apk"; LUCI="luci-app-openrung-istoreos.apk"; EXPECT_PM="apk" ;;
    kwrt)
      CLIENT="openrung-client-kwrt.apk"; LUCI="luci-app-openrung-kwrt.apk"; EXPECT_PM="apk" ;;
    x-wrt)
      CLIENT="openrung-client-x-wrt.apk"; LUCI="luci-app-openrung-x-wrt.apk"; EXPECT_PM="apk" ;;
    *) die "不支持的 x86_64 固件标识：$FW。" ;;
  esac

  [ "$PM" = "$EXPECT_PM" ] || die "固件识别结果 $FW 要求 $EXPECT_PM，但设备实际包管理器为 $PM。"
  CHECKSUMS="SHA256SUMS"
  say "x86_64 通用识别信息：ID=$OS_ID RELEASE=$RELEASE PM=$PM ABI=$ARCH"
fi

[ "$PM" = "$EXPECT_PM" ] || die "当前包管理器 $PM 与所选包要求的 $EXPECT_PM 不一致。"

# 自动获取 GitHub 最新稳定正式版，并再次验证 Release 元数据。
say "正在获取 GitHub 最新正式版"
download "$API_URL" /tmp/openrung-release-info.json || die "无法获取最新正式版信息；已停止安装。"
# 解析顶层字段，不依赖精简固件未必预装的 jsonfilter。
RELEASE_TAG="$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' /tmp/openrung-release-info.json | head -n 1)"
PRERELEASE="$(sed -n 's/.*"prerelease"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' /tmp/openrung-release-info.json | head -n 1)"
DRAFT="$(sed -n 's/.*"draft"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' /tmp/openrung-release-info.json | head -n 1)"
[ -n "$RELEASE_TAG" ] || die "GitHub 最新正式版响应缺少 tag_name；已停止安装。"
case "$RELEASE_TAG" in */*|*..*) die "GitHub 返回了不安全的 Release 标签：$RELEASE_TAG" ;; esac
[ "$PRERELEASE" = "false" ] || die "最新 Release 是预发布版或无法确认状态；已停止安装。"
[ "$DRAFT" = "false" ] || die "最新 Release 是草稿或无法确认状态；已停止安装。"
TAG="$RELEASE_TAG"
rm -f /tmp/openrung-release-info.json
BASE="https://github.com/${REPO}/releases/download/${TAG}"
say "已选择最新稳定正式版：$TAG"
say "识别固件：$FW"
say "系统版本：$RELEASE"
say "系统架构：$ARCH"
say "包管理器：$PM"
say "核心包：$CLIENT"
say "LuCI 包：$LUCI"

mkdir -p "$WORK"
cd "$WORK"
rm -f "$CLIENT" "$LUCI" SHA256SUMS ARM-SHA256SUMS ARM-APK-SHA256SUMS selected.sha256

fetch() {
  file="$1"
  say "下载：$file"
  download "$BASE/$file" "$file" || die "下载失败：$file。请检查网络、TLS 证书或正式版附件。"
}

fetch "$CHECKSUMS"
fetch "$CLIENT"
fetch "$LUCI"

# 从统一清单中只抽取当前两份安装包，避免因未下载其他固件包而误报校验失败。
awk -v a="$CLIENT" -v b="$LUCI" '
  {
    name = $2
    sub(/^\*/, "", name)
    sub(/^\.\//, "", name)
    if (name == a || name == b) {
      print
      found[name] = 1
    }
  }
  END {
    if (!found[a] || !found[b]) exit 2
  }
' "$CHECKSUMS" > selected.sha256 || die "SHA256SUMS 中缺少当前固件对应的校验记录。"

say "校验安装包 SHA256"
sha256sum -c selected.sha256 || die "SHA256 校验失败，已停止安装。"

say "开始安装"
if [ "$PM" = "apk" ]; then
  apk add --allow-untrusted "./$CLIENT" "./$LUCI" || die "APK 安装失败。请检查软件源、依赖和磁盘空间。"
else
  opkg install "./$CLIENT" || die "核心 IPK 安装失败。请先执行 opkg update，并检查依赖源。"
  opkg install "./$LUCI" || die "LuCI IPK 安装失败。请检查 luci-base 和核心包依赖。"
fi

[ -x /etc/init.d/openrung ] || die "安装后未找到 /etc/init.d/openrung；请勿认为安装成功。"

uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci set openrung.main.proxy_port="$PORT"
uci set openrung.main.passwall_guard='1'
uci commit openrung

/etc/init.d/openrung enable
/etc/init.d/openrung restart
sleep 5

say "检查服务状态"
/etc/init.d/openrung status || true
ubus call service list '{"name":"openrung"}' 2>/dev/null || true

if command -v ss >/dev/null 2>&1; then
  LISTEN="$(ss -lntp 2>/dev/null | grep ":$PORT" || true)"
elif command -v netstat >/dev/null 2>&1; then
  LISTEN="$(netstat -lntp 2>/dev/null | grep ":$PORT" || true)"
else
  LISTEN=""
fi

if [ -n "$LISTEN" ]; then
  say "安装完成：已检测到本地代理端口 $PORT 正在监听。"
  printf '%s\n' "$LISTEN"
else
  say "软件包已安装，但未检测到端口 $PORT 监听。不能判定为运行成功。"
  say "请执行：logread -e openrung | tail -80"
  exit 2
fi

say "请登录 LuCI，在 OpenRung 菜单查看配置。默认代理地址为 127.0.0.1:$PORT。"
say "注意：本地端口监听不等于远端节点连接成功，请再进行实际网络访问测试。"
