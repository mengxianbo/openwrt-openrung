#!/bin/sh
# Static contract checks for SDK-native package architecture metadata.
# This does not claim that a package was built or installed on a target.
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
CLIENT="$ROOT/package/openrung-client/Makefile"
LUCI="$ROOT/package/luci-app-openrung/Makefile"

[ -s "$CLIENT" ] && [ -s "$LUCI" ]
grep -q '^PKG_VERSION:=1.2.6$' "$CLIENT"
grep -q '^PKG_RELEASE:=1$' "$CLIENT"
grep -q '^PKG_VERSION:=1.2.6$' "$LUCI"
grep -q '^PKG_RELEASE:=1
for asset in openrung-client-wrapper openrung-passwall-guard openrung-ipv6-policy openrung.config openrung.init LICENSE THIRD_PARTY_NOTICES.md COPYRIGHT.md DISTRIBUTION-NOTICE-ADDENDUM.md; do
    [ -s "$ROOT/package/openrung-client/files/$asset" ] || {
        echo "FAIL: missing SDK package payload file: $asset" >&2
        exit 1
    }
done

grep -q '$(DL_DIR)/openrung-client.bin' "$CLIENT"
grep -q '$(INSTALL_BIN) $(DL_DIR)/openrung-client.bin' "$CLIENT"
grep -q '$(eval $(call BuildPackage,openrung-client))' "$CLIENT"
grep -q 'PKGARCH:=all' "$LUCI"

# The client must inherit the selected SDK target architecture.
if grep -Eq '^[[:space:]]*PKGARCH[[:space:]]*[:?+]?=' "$CLIENT"; then
    echo "FAIL: client package overrides SDK target architecture" >&2
    exit 1
fi

# LuCI is intentionally architecture-independent; preserve its package identity.
grep -q 'Package/luci-app-openrung' "$LUCI"
grep -q 'DEPENDS:=+luci-base +openrung-client' "$LUCI"
echo "PASS: Universal packages stay at 1.2.6-r1; client inherits SDK architecture; LuCI remains Architecture: all"
 "$LUCI"
grep -Fq 'ubus -S call system board' "$CLIENT"

for asset in openrung-client-wrapper openrung-passwall-guard openrung-ipv6-policy openrung.config openrung.init LICENSE THIRD_PARTY_NOTICES.md COPYRIGHT.md DISTRIBUTION-NOTICE-ADDENDUM.md; do
    [ -s "$ROOT/package/openrung-client/files/$asset" ] || {
        echo "FAIL: missing SDK package payload file: $asset" >&2
        exit 1
    }
done

grep -q '$(DL_DIR)/openrung-client.bin' "$CLIENT"
grep -q '$(INSTALL_BIN) $(DL_DIR)/openrung-client.bin' "$CLIENT"
grep -q '$(eval $(call BuildPackage,openrung-client))' "$CLIENT"
grep -q 'PKGARCH:=all' "$LUCI"

# The client must inherit the selected SDK target architecture.
if grep -Eq '^[[:space:]]*PKGARCH[[:space:]]*[:?+]?=' "$CLIENT"; then
    echo "FAIL: client package overrides SDK target architecture" >&2
    exit 1
fi

# LuCI is intentionally architecture-independent; preserve its package identity.
grep -q 'Package/luci-app-openrung' "$LUCI"
grep -q 'DEPENDS:=+luci-base +openrung-client' "$LUCI"
echo "PASS: Universal packages stay at 1.2.6-r1; client inherits SDK architecture; LuCI remains Architecture: all"
