# OpenRung Universal 5.6.5

**当前默认安装版本：OpenRung Universal 5.6.5**，正式版已发布。

- **默认安装仓库：** `mengxianbo/openwrt-openrung`（`main` 分支）。
- **默认正式 Release：** [OpenRung Universal 5.6.5](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5)。
- **安装器：** [install.sh](./install.sh)，固定从上述 Release 下载对应 IPK 和 `SHA256SUMS`，校验通过后安装。
- **完整安装说明：** [OpenWrt 24.10.8 x86_64 安装使用说明](./OpenWrt-24.10.8-x86_64-安装使用说明.md)。
- **版本详细说明：** [OpenRung Universal 5.6.5 发布与安装说明](./OpenRung-Universal-5.6.5-发布与安装说明.md)。

## 一键安装 / 升级

在目标设备 SSH 中以 root 执行：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && sh /tmp/openrung-install.sh
```

该命令从本仓库 main 分支获取安装器。安装器严格检查官方 OpenWrt 24.10.8、x86_64、opkg/IPK 与 x86_64 包架构，然后从固定的 5.6.5 Release 下载两个包和校验文件。校验失败或系统不匹配时会停止，不会强制安装。

## 适配范围

- 官方 OpenWrt 24.10.8 x86_64 / amd64，opkg / IPK。
- 主路由、旁路由、PVE LXC、x86_64 实体机在满足上述系统和 ABI 条件时共用相同软件包。
- 不支持 ARM/ARM64/ARMv7、OpenWrt 其他版本、APK、ImmortalWrt、iStoreOS、LEDE、KWRT、X-WRT 等衍生系统。

## 固定生产参数

- SOCKS5：`127.0.0.1:44025`。
- SO_MARK：`0x4f52`（20306），保护失败时 fail-closed。
- 保留 PassWall 流量隔离及独立 DNS 处理。
- 不主动修改用户网关、DHCP、NAT 或默认路由。
- 生产源码基线：官方 OpenRung v1.2.6+515，提交 `9240c6aa1224dc39f998dbcd45a8f7974b1973c1`。

## 发布资产

- `openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk`
- `luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk`
- `SHA256SUMS`

许可证：GPL-3.0-or-later。
