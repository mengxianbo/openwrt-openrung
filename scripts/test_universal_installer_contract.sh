#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
sh -n "$ROOT/install.sh"
python3 -m json.tool "$ROOT/COMPATIBILITY-MANIFEST.json" >/dev/null
grep -Fq 'RELEASE_TAG="openrung-universal-v9.9.9"' "$ROOT/install.sh"
grep -Fq 'case "$ARCH" in x86_64|amd64' "$ROOT/install.sh"
grep -Fq 'command -v opkg' "$ROOT/install.sh"
grep -Fq 'command -v apk' "$ROOT/install.sh"
grep -Fq 'openwrt-opkg_x86_64.ipk' "$ROOT/install.sh"
grep -Fq 'openwrt-apkv3_x86_64.apk' "$ROOT/install.sh"
grep -Fq 'APK-SHA256SUMS-x86_64' "$ROOT/install.sh"
grep -Fq 'IPK-SHA256SUMS-x86_64' "$ROOT/install.sh"
grep -Fq 'APK_PACKAGE_VERSION="9.9.9-r1"' "$ROOT/install.sh"
grep -Fq 'IPK_PACKAGE_VERSION="9.9.9-r1"' "$ROOT/install.sh"
grep -Fq 'openrung-client_9.9.9-r1_openwrt-opkg_x86_64.ipk' "$ROOT/COMPATIBILITY-MANIFEST.json"
grep -Fq 'luci-app-openrung_9.9.9-r1_openwrt-opkg_all.ipk' "$ROOT/COMPATIBILITY-MANIFEST.json"
grep -Fq 'OPKG_ARCHES" | awk' "$ROOT/install.sh"
grep -Fq '127.0.0.1:$PORT' "$ROOT/install.sh"
grep -Fq 'No hard-coded OpenWrt release-version allowlist' "$ROOT/COMPATIBILITY-MANIFEST.json"
! grep -Eq '22\.03\.7\|23\.05\.5|25\.12\.6\)' "$ROOT/install.sh"
! grep -Eq 'releases/latest|openrung-openwrt-24.10.8-x86_64-' "$ROOT/install.sh"
echo "PASS: version-independent package capability detection contract"

