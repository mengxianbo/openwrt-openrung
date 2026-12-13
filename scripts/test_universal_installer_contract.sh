#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
sh -n "$ROOT/install.sh"
python3 -m json.tool "$ROOT/COMPATIBILITY-MANIFEST.json" >/dev/null
grep -Fq 'RELEASE_TAG="openrung-universal-v9.9.9.1"' "$ROOT/install.sh"
grep -Fq 'x86_64|amd64' "$ROOT/install.sh"
grep -Fq 'aarch64|arm64' "$ROOT/install.sh"
grep -Fq 'arm_cortex-a15_neon-vfpv4' "$ROOT/install.sh"
grep -Fq 'arm_xscale' "$ROOT/install.sh"
grep -Fq 'ARMv6' "$ROOT/install.sh"
grep -Fq 'APK-SHA256SUMS-x86_64' "$ROOT/install.sh"
grep -Fq 'IPK-SHA256SUMS-x86_64' "$ROOT/install.sh"
grep -Fq 'SHA256SUMS-${PKGARCH}' "$ROOT/install.sh"
grep -Fq 'sha256sum -c selected.sha256' "$ROOT/install.sh"
grep -Fq '127.0.0.1:44025' "$ROOT/install.sh"
grep -Fq 'armv5' "$ROOT/COMPATIBILITY-MANIFEST.json"
grep -Fq 'aarch64_generic' "$ROOT/COMPATIBILITY-MANIFEST.json"
echo "PASS: unified x86_64/ARM one-command installer contract"

# Exact x86_64 asset names published by Universal 9.9.9.1.
grep -Fq 'openrung-client_9.9.9.1-r1_openwrt-opkg_x86_64.ipk' "$ROOT/install.sh"
grep -Fq 'luci-app-openrung_9.9.9.1-r1_openwrt-opkg_all.ipk' "$ROOT/install.sh"
grep -Fq 'openrung-client_9.9.9.1-r1_openwrt-apkv3_x86_64.apk' "$ROOT/install.sh"
grep -Fq 'luci-app-openrung_9.9.9.1-r1_openwrt-apkv3_all.apk' "$ROOT/install.sh"
! grep -Fq '9.9.9-r1_openwrt-' "$ROOT/install.sh"
