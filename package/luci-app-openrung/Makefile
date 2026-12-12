include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-openrung
PKG_VERSION:=1.2.7
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk


define Package/luci-app-openrung
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=OpenRung LuCI application
  DEPENDS:=+luci-base +openrung-client
  LICENSE:=GPL-3.0-or-later
  PKGARCH:=all
endef

define Package/luci-app-openrung/description
 Chinese LuCI configuration and status page for OpenRung.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./controller.lua ./openrung.lua $(PKG_BUILD_DIR)/
	mkdir -p $(PKG_BUILD_DIR)/openrung
	$(CP) ../../assets/xiejianxian-logo.svg $(PKG_BUILD_DIR)/openrung/xiejianxian-logo.svg
	$(CP) ./luasrc/view/cbi/openrung_broker_domain.htm $(PKG_BUILD_DIR)/openrung_broker_domain.htm
	$(CP) ../openrung-client/files/LICENSE $(PKG_BUILD_DIR)/LICENSE
endef

define Build/Compile
endef

define Package/luci-app-openrung/install
	$(INSTALL_DIR) $(1)/www/luci-static/resources/openrung
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/openrung/xiejianxian-logo.svg $(1)/www/luci-static/resources/openrung/xiejianxian-logo.svg
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/model/cbi/openrung
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/view/cbi
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/controller.lua $(1)/usr/lib/lua/luci/controller/openrung.lua
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/openrung.lua $(1)/usr/lib/lua/luci/model/cbi/openrung/main.lua
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/openrung_broker_domain.htm $(1)/usr/lib/lua/luci/view/cbi/openrung_broker_domain.htm
	$(INSTALL_DIR) $(1)/usr/share/licenses/luci-app-openrung
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/LICENSE $(1)/usr/share/licenses/luci-app-openrung/LICENSE
endef

$(eval $(call BuildPackage,luci-app-openrung))
