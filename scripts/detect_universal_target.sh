#!/bin/sh
# Read-only OpenWrt-family target probe for the independent universal installer.
# This script reports evidence only; it never selects or installs a package.
set -eu

ROOT=${OPENRUNG_ROOT:-}
root_path() { if [ -n "$ROOT" ]; then printf '%s%s' "${ROOT%/}" "$1"; else printf '%s' "$1"; fi; }
read_kv() {
    file=$1 key=$2
    [ -r "$file" ] || return 0
    awk -v key="$key" '
        index($0, key "=") == 1 {
            value=substr($0, length(key)+2)
            if (substr(value,1,1) == "\"" || substr(value,1,1) == sprintf("%c",39)) {
                quote=substr(value,1,1); value=substr(value,2)
                sub(quote "$", "", value)
            }
            print value; exit
        }
    ' "$file"
}
emit() { printf '%s=%s\n' "$1" "$2"; }

REL="$(root_path /etc/openwrt_release)"
OSREL="$(root_path /etc/os-release)"
ID="$(read_kv "$REL" DISTRIB_ID)"
VERSION="$(read_kv "$REL" DISTRIB_RELEASE)"
REVISION="$(read_kv "$REL" DISTRIB_REVISION)"
TARGET="$(read_kv "$REL" DISTRIB_TARGET)"
if [ -z "$ID" ]; then ID="$(read_kv "$OSREL" ID)"; fi
if [ -z "$VERSION" ]; then VERSION="$(read_kv "$OSREL" VERSION_ID)"; fi
[ -n "$ID" ] || ID=unknown
[ -n "$VERSION" ] || VERSION=unknown
[ -n "$REVISION" ] || REVISION=unknown
[ -n "$TARGET" ] || TARGET=unknown

MACHINE="$(uname -m 2>/dev/null || printf unknown)"
case "$MACHINE" in
    x86_64|amd64) GOARCH=amd64 ;;
    aarch64|arm64) GOARCH=arm64 ;;
    armv7l|armv7*) GOARCH=arm; GOARM=7 ;;
    *) GOARCH=unknown; GOARM=unknown ;;
esac
: "${GOARM:=none}"

OPKG="$(command -v opkg 2>/dev/null || true)"
APK="$(command -v apk 2>/dev/null || true)"
if [ -n "$OPKG" ] && [ -n "$APK" ]; then
    MANAGER=ambiguous
elif [ -n "$OPKG" ]; then
    MANAGER=opkg
elif [ -n "$APK" ]; then
    MANAGER=apk
else
    MANAGER=none
fi

OPKG_ARCHES=none
if [ "$MANAGER" = opkg ]; then
    OPKG_ARCHES="$(opkg print-architecture 2>/dev/null | awk '$1=="arch" {printf "%s%s", sep, $2; sep=","}')"
    [ -n "$OPKG_ARCHES" ] || OPKG_ARCHES=unavailable
fi
APK_ARCHES=none
if [ "$MANAGER" = apk ]; then
    ARCH_FILE="$(root_path /etc/apk/arch)"
    if [ -r "$ARCH_FILE" ]; then
        APK_ARCHES="$(awk 'NF {printf "%s%s", sep, $1; sep=","}' "$ARCH_FILE")"
    fi
    if [ -z "$APK_ARCHES" ] && apk --print-arch >/dev/null 2>&1; then
        APK_ARCHES="$(apk --print-arch 2>/dev/null | tr '\n' ',')"
        APK_ARCHES=${APK_ARCHES%,}
    fi
    [ -n "$APK_ARCHES" ] || APK_ARCHES=unavailable
fi

emit DISTRIB_ID "$ID"
emit DISTRIB_VERSION "$VERSION"
emit DISTRIB_REVISION "$REVISION"
emit DISTRIB_TARGET "$TARGET"
emit UNAME_MACHINE "$MACHINE"
emit GOARCH "$GOARCH"
emit GOARM "$GOARM"
emit PACKAGE_MANAGER "$MANAGER"
emit OPKG_ARCHES "$OPKG_ARCHES"
emit APK_ARCHES "$APK_ARCHES"

[ "$MANAGER" != ambiguous ] || {
    printf '%s\n' "ERROR=both opkg and apk detected; refusing ambiguous target" >&2
    exit 2
}
[ "$MANAGER" != none ] || {
    printf '%s\n' "ERROR=no supported package manager detected" >&2
    exit 2
}
[ "$GOARCH" != unknown ] || {
    printf '%s\n' "ERROR=unsupported or unknown machine architecture" >&2
    exit 2
}
