#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
INSTALL="$ROOT/install.sh"
AUTH="$ROOT/scripts/openrung-device-auth.sh"
WORKFLOW="$ROOT/.github/workflows/device-authorization.yml"
BOOTSTRAP="$ROOT/bootstrap/openrung-bootstrap.sh"

sh -n "$INSTALL"
sh -n "$AUTH"
sh -n "$BOOTSTRAP"

grep -Fq 'DEVICE_ACCOUNT_ID = 180074037' "$WORKFLOW"
grep -Fq 'REPOSITORY_ID="1466166265"' "$BOOTSTRAP"
grep -Fq 'USER_ID" = "180074037"' "$BOOTSTRAP"
grep -Fq 'data-urlencode = "repository_id=%s"' "$BOOTSTRAP"
grep -Fq '/login/device/code' "$BOOTSTRAP"
grep -Fq '/login/oauth/access_token' "$BOOTSTRAP"
grep -Fq 'contents/install.sh?ref=$REF' "$BOOTSTRAP"
grep -Fq 'rm -f "$AUTH_HELPER"' "$BOOTSTRAP"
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
grep -Fq 'rm -f "$AUTH_HELPER"' "$INSTALL"

AUTH_LINE="$(grep -n 'printf.*AUTH_HELPER' "$INSTALL" | head -n 1 | cut -d: -f1)"
DOWNLOAD_LINE="$(grep -n 'download_asset "$SUM"' "$INSTALL" | head -n 1 | cut -d: -f1)"
[ -n "$AUTH_LINE" ] && [ -n "$DOWNLOAD_LINE" ] && [ "$AUTH_LINE" -lt "$DOWNLOAD_LINE" ]

if grep -Eq 'raw\.githubusercontent\.com|releases/download/' "$INSTALL"; then
  echo "Installer must not use unauthenticated public/raw download URLs." >&2
  exit 1
fi

echo "OpenRung device authorization contract checks passed."
