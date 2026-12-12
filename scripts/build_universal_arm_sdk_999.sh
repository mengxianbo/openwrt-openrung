#!/usr/bin/env bash
set -euo pipefail

SDK_URL="$1"
SDK_SHA256="$2"
EXPECTED_ARCH="$3"
EXPECTED_ELF="$4"
CLIENT_BINARY="$5"
PACKAGE_VERSION="${OPENRUNG_PACKAGE_VERSION:-9.9.9-r1}"

test -s "$CLIENT_BINARY"
curl -fL --retry 3 --retry-all-errors "$SDK_URL" -o openwrt-arm-sdk.tar.zst
echo "$SDK_SHA256  openwrt-arm-sdk.tar.zst" | sha256sum -c -

tar --zstd -xf openwrt-arm-sdk.tar.zst
SDK_DIR="$(find "$PWD" -maxdepth 1 -type d -name 'openwrt-sdk-*' -print -quit)"
test -n "$SDK_DIR"

file "$CLIENT_BINARY" | grep -E "$EXPECTED_ELF"
mkdir -p "$SDK_DIR/dl"
install -m 0755 "$CLIENT_BINARY" "$SDK_DIR/dl/openrung-client.bin"
mkdir -p "$SDK_DIR/package/openrung-client" "$SDK_DIR/package/luci-app-openrung"
cp -a package/openrung-client/. "$SDK_DIR/package/openrung-client/"
cp -a package/luci-app-openrung/. "$SDK_DIR/package/luci-app-openrung/"
sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=9.9.9.1/" "$SDK_DIR/package/openrung-client/Makefile" "$SDK_DIR/package/luci-app-openrung/Makefile"

make -C "$SDK_DIR" defconfig
make -C "$SDK_DIR" package/openrung-client/compile package/luci-app-openrung/compile V=s

mapfile -t CLIENT_IPKS < <(find "$SDK_DIR/bin/packages" -type f -name 'openrung-client_*.ipk' -print)
mapfile -t LUCI_IPKS < <(find "$SDK_DIR/bin/packages" -type f -name 'luci-app-openrung_*.ipk' -print)
test "${#CLIENT_IPKS[@]}" -eq 1
test "${#LUCI_IPKS[@]}" -eq 1

CLIENT_IPK="${CLIENT_IPKS[0]}"
LUCI_IPK="${LUCI_IPKS[0]}"
CONTROL="$(mktemp)"
LUCI_CONTROL="$(mktemp)"
tar -xOzf "$CLIENT_IPK" ./control.tar.gz | tar -xzOf - ./control > "$CONTROL"
tar -xOzf "$LUCI_IPK" ./control.tar.gz | tar -xzOf - ./control > "$LUCI_CONTROL"
grep -Fx 'Package: openrung-client' "$CONTROL"
grep -Fx "Architecture: $EXPECTED_ARCH" "$CONTROL"
grep -Fx 'Package: luci-app-openrung' "$LUCI_CONTROL"
grep -Fx 'Architecture: all' "$LUCI_CONTROL"
grep -Fx "Version: $PACKAGE_VERSION" "$CONTROL"
grep -Fx "Version: $PACKAGE_VERSION" "$LUCI_CONTROL"

mkdir -p "$RUNNER_TEMP/openrung-arm-payload"
tar -xOzf "$CLIENT_IPK" ./data.tar.gz | tar -xzOf - ./usr/libexec/openrung-client.bin > "$RUNNER_TEMP/openrung-arm-payload/client.bin"
file "$RUNNER_TEMP/openrung-arm-payload/client.bin" | grep -E "$EXPECTED_ELF"
tar -xOzf "$CLIENT_IPK" ./data.tar.gz | tar -tzf - | grep -Fx './usr/bin/openrung-client'
tar -xOzf "$CLIENT_IPK" ./data.tar.gz | tar -tzf - | grep -Fx './etc/init.d/openrung'
tar -xOzf "$CLIENT_IPK" ./data.tar.gz | tar -tzf - | grep -Fx './usr/libexec/openrung-passwall-guard'
tar -xOzf "$CLIENT_IPK" ./data.tar.gz | tar -tzf - | grep -Fx './usr/libexec/openrung-ipv6-policy'
tar -xOzf "$LUCI_IPK" ./data.tar.gz | tar -tzf - | grep -Fx './usr/lib/lua/luci/controller/openrung.lua'
tar -xOzf "$LUCI_IPK" ./data.tar.gz | tar -tzf - | grep -Fx './usr/lib/lua/luci/model/cbi/openrung/main.lua'

# The circular 邪剑仙 logo is a mandatory part of every LuCI IPK payload.
LOGO_PATH='./www/luci-static/resources/openrung/xiejianxian-logo.svg'
tar -xOzf "$LUCI_IPK" ./data.tar.gz | tar -tzf - | grep -Fx "$LOGO_PATH"
mkdir -p "$RUNNER_TEMP/openrung-arm-payload"
tar -xOzf "$LUCI_IPK" ./data.tar.gz | tar -xzOf - "$LOGO_PATH" > "$RUNNER_TEMP/openrung-arm-payload/xiejianxian-logo.svg"
test -s "$RUNNER_TEMP/openrung-arm-payload/xiejianxian-logo.svg"
grep -Eiq '<svg([[:space:]>])' "$RUNNER_TEMP/openrung-arm-payload/xiejianxian-logo.svg"
grep -Fq '邪剑仙' "$RUNNER_TEMP/openrung-arm-payload/xiejianxian-logo.svg"

mkdir -p arm-package-output
cp "$CLIENT_IPK" "arm-package-output/openrung-client_${EXPECTED_ARCH}.ipk"
cp "$LUCI_IPK" "arm-package-output/luci-app-openrung_all_${EXPECTED_ARCH}.ipk"
(cd arm-package-output && sha256sum ./*.ipk > "SHA256SUMS-${EXPECTED_ARCH}")
