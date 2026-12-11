#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
sh -n "$ROOT/install.sh"
python3 -m json.tool "$ROOT/COMPATIBILITY-MANIFEST.json" >/dev/null
grep -Fq 'RELEASE_TAG="openrung-universal-v9.9.9"' "$ROOT/install.sh"
grep -Fq '22.03.7|23.05.5|24.10.8' "$ROOT/install.sh"
grep -Fq '25.12.6' "$ROOT/install.sh"
grep -Fq 'case "$ARCH" in x86_64|amd64' "$ROOT/install.sh"
grep -Fq 'command -v opkg' "$ROOT/install.sh"
grep -Fq 'command -v apk' "$ROOT/install.sh"
grep -Fq '25.12.6' "$ROOT/install.sh"
grep -Fq 'APK-SHA256SUMS-' "$ROOT/install.sh"
grep -Fq 'apkv3' "$ROOT/COMPATIBILITY-MANIFEST.json"
grep -Fq 'IPK-SHA256SUMS-' "$ROOT/install.sh"
grep -Fq '127.0.0.1:$PORT' "$ROOT/install.sh"
grep -Fq '"status": "development-not-released"' "$ROOT/COMPATIBILITY-MANIFEST.json"
! grep -Eq 'releases/latest|openrung-openwrt-24.10.8-x86_64-' "$ROOT/install.sh"
echo "PASS: universal installer contract and manifest syntax"
