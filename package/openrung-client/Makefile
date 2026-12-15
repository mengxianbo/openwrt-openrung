include $(TOPDIR)/rules.mk

PKG_NAME:=openrung-client
PKG_VERSION:=9.9.9.5
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/openrung-client
  SECTION:=net
  CATEGORY:=Network
  TITLE:=OpenRung CLI client
  DEPENDS:=+jsonfilter
  URL:=https://github.com/openrung/openrung
  LICENSE:=GPL-3.0-or-later
endef

define Package/openrung-client/description
 OpenRung client for the selected OpenWrt SDK target with OpenWrt procd service integration.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./files/. $(PKG_BUILD_DIR)/
	@test -s "$(DL_DIR)/openrung-client.bin" || { \
		echo "Missing prebuilt Linux client: $(DL_DIR)/openrung-client.bin" >&2; \
		echo "Cross-compile the pinned OpenRung source for this SDK target and stage it in DL_DIR." >&2; \
		exit 1; \
	}
	$(INSTALL_BIN) $(DL_DIR)/openrung-client.bin $(PKG_BUILD_DIR)/openrung-client.bin
endef

define Build/Compile
endef

define Package/openrung-client/conffiles
/etc/config/openrung
endef

define Package/openrung-client/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
[ "$1" = "remove" ] || exit 0
[ -x /etc/init.d/openrung ] && /etc/init.d/openrung stop >/dev/null 2>&1 || true
[ -x /usr/libexec/openrung-passwall-guard ] && /usr/libexec/openrung-passwall-guard cleanup
exit 0
endef

define Package/openrung-client/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
changed=0
for option in proxy_port passwall_guard passwall_service log_file deployment_mode; do
  if uci -q get "openrung.main.$option" >/dev/null 2>&1; then
    uci -q delete "openrung.main.$option"
    changed=1
  fi
done
[ "$changed" -eq 0 ] || uci -q commit openrung
if [ -x /etc/init.d/openrung ]; then
  /etc/init.d/openrung enable
  if [ "$$(uci -q get openrung.main.enabled)" = "1" ]; then
    /etc/init.d/openrung restart
  fi
fi
exit 0
endef

define Package/openrung-client/install
	$(INSTALL_DIR) $(1)/usr/libexec $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung-client.bin $(1)/usr/libexec/openrung-client.bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung-client-wrapper $(1)/usr/bin/openrung-client
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d
	$(INSTALL_CONF) $(PKG_BUILD_DIR)/openrung.config $(1)/etc/config/openrung
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung.init $(1)/etc/init.d/openrung
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung-passwall-guard $(1)/usr/libexec/openrung-passwall-guard
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung-ipv6-policy $(1)/usr/libexec/openrung-ipv6-policy
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung-relays $(1)/usr/libexec/openrung-relays
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/openrung-identity-reset $(1)/usr/libexec/openrung-identity-reset
	$(INSTALL_DIR) $(1)/usr/share/openrung
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/DISTRIBUTION-NOTICE-ADDENDUM.md $(1)/usr/share/openrung/DISTRIBUTION-NOTICE-ADDENDUM.md
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/LICENSE $(1)/usr/share/openrung/LICENSE
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/THIRD_PARTY_NOTICES.md $(1)/usr/share/openrung/THIRD_PARTY_NOTICES.md
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/COPYRIGHT.md $(1)/usr/share/openrung/COPYRIGHT.md
endef

$(eval $(call BuildPackage,openrung-client))
