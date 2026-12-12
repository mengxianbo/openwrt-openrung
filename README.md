# OpenRung

OpenRung OpenWrt 客户端与 LuCI 管理插件。

## 当前正式生产基线

**OpenRung OpenWrt 24.10.8 x86_64 1.2.7+766**

- [正式版 Release](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-openwrt-24.10.8-x86_64-v1.2.7%2B766)
- 生产基线提交：`24670e7f98d880b7e580b21d2c9f246e67b0213f)
- 原有正式安装方式和正式 Release 不因 Universal 开发分支而改变。

## OpenRung Universal 9.9.9

独立开发分支：`universal/9.9.9-clean-start`

目标是以 1.2.7+766 的生产逻辑制作 x86_64 OpenWrt 通用版，提供一条命令在线安装和自动识别。仅面向官方 OpenWrt x86/64、x86_64/amd64 设备；不集成虚拟机或 LXC 专用逻辑。安装器按 CPU 架构与原生包管理器自动选择 x86_64 IPK 或 APKv3 包族。新固件版本仍须通过 ABI/依赖检查及实体 x86_64 OpenWrt 设备验收。

- [Universal 9.9.9 开发说明](./UNIVERSAL-9.9.9-README.md)
- [自动识别安装器](./install.sh)
- [兼容矩阵](./COMPATIBILITY-MANIFEST.json)
- [SDK 构建矩阵](./.github/workflows/universal-sdk-matrix.yml)

**状态：开发中，尚未发布 Universal Release。** SDK 编译通过不等于真实固件兼容；每个正式支持目标必须在实体 x86_64 OpenWrt 设备完成安装、升级、卸载、重装、冷启动/重启、网卡、服务启动及网络回归测试。虚拟机和 LXC 不属于本次产品集成或支持范围。未验收目标不会被正式安装器放行。

## 不可变的生产行为

- SOCKS5 固定监听：`127.0.0.1:44025`。
- IPv4 / IPv6 双栈。
- SO_MARK 固定为 `0x4f52`，设置失败必须 fail closed。
- OpenRung 自身连接绕过 PassWall，避免代理回环。
- 不修改用户网关、DHCP、防火墙、NAT、默认路由和 DNS 行为。
- 不改 LuCI 页面布局，不增加 Logo，不合并实验性加密 DNS UI。

许可证：GPL-3.0-or-later。
