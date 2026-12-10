#!/bin/sh
set -eu
SCRIPT="$(CDPATH= cd -- "$(dirname "$0")" && pwd)/detect_universal_target.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/root/etc" "$TMP/root/etc/apk" "$TMP/bin"
cat > "$TMP/root/etc/openwrt_release" <<'EOF'
DISTRIB_ID='OpenWrt'
DISTRIB_RELEASE='24.10.3'
DISTRIB_REVISION='r28872-test'
DISTRIB_TARGET='x86/64'
EOF
cat > "$TMP/bin/uname" <<'EOF'
#!/bin/sh
echo x86_64
EOF
cat > "$TMP/bin/opkg" <<'EOF'
#!/bin/sh
[ "$1" = print-architecture ] || exit 1
printf 'arch all 1\narch x86_64 10\n'
EOF
chmod +x "$TMP/bin/"*
OUT="$(OPENRUNG_ROOT="$TMP/root" PATH="$TMP/bin:/usr/bin:/bin" sh "$SCRIPT")"
printf '%s\n' "$OUT" | grep -q '^DISTRIB_ID=OpenWrt$'
printf '%s\n' "$OUT" | grep -q '^GOARCH=amd64$'
printf '%s\n' "$OUT" | grep -q '^PACKAGE_MANAGER=opkg$'
printf '%s\n' "$OUT" | grep -q '^OPKG_ARCHES=all,x86_64$'
# Both managers present must fail closed.
cat > "$TMP/bin/apk" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$TMP/bin/apk"
if OPENRUNG_ROOT="$TMP/root" PATH="$TMP/bin:/usr/bin:/bin" sh "$SCRIPT" >/dev/null 2>&1; then
    echo "FAIL: ambiguous package managers were accepted" >&2
    exit 1
fi
echo "PASS: target probe reports evidence and rejects ambiguous package managers"
