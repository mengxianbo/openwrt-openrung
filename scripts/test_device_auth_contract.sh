#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
INSTALL="$ROOT/install.sh"
AUTH="$ROOT/scripts/openrung-device-auth.sh"
WORKFLOW="$ROOT/.github/workflows/device-authorization.yml"

sh -n "$INSTALL"
sh -n "$AUTH"

grep -Fq 'DEVICE_ACCOUNT_ID = 180074037' "$WORKFLOW"
grep -Fq 'OWNER_ID = 36605259' "$WORKFLOW"
grep -Fq '10 * 60 * 1000' "$WORKFLOW"
grep -Fq 'crypto.verify(null' "$WORKFLOW"
grep -Fq 'device_public_key' "$WORKFLOW"
grep -Fq "device_fingerprint=' + fingerprint" "$WORKFLOW"
grep -Fq 'openssl pkeyutl -sign' "$AUTH"
grep -Fq 'find_receipt CONSUMED' "$AUTH"
grep -Fq 'find_receipt APPROVED' "$AUTH"
grep -Fq 'download_asset "$SUM" "$SUM"' "$INSTALL"
grep -Fq '设备授权失败，默认禁止安装' "$INSTALL"

AUTH_LINE="$(grep -n 'printf.*AUTH_HELPER' "$INSTALL" | head -n 1 | cut -d: -f1)"
DOWNLOAD_LINE="$(grep -n 'download_asset "$SUM"' "$INSTALL" | head -n 1 | cut -d: -f1)"
[ -n "$AUTH_LINE" ] && [ -n "$DOWNLOAD_LINE" ] && [ "$AUTH_LINE" -lt "$DOWNLOAD_LINE" ]

if grep -Eq 'raw\.githubusercontent\.com|releases/download/' "$INSTALL"; then
  echo "Installer must not use unauthenticated public/raw download URLs." >&2
  exit 1
fi

echo "OpenRung device authorization contract checks passed."
