# OpenRung Universal 9.9.9（开发中）

## 基线

本通用版只以正式生产发布 **OpenRung OpenWrt 24.10.8 x86_64 1.2.7+766** 为功能基线：

- Release：`openrung-openwrt-24.10.8-x86_64-v1.2.7+766`
- Packaging commit：`24670e7f98d880b7e580b21d2c9f246e67b0213f`
- OpenRung upstream commit：`9240c6aa1224dc39f998dbcd45a8f7974b1973c1`

不合并实验性加密 DNS UI，不改 LuCI 布局，不加 Logo，不改变生产网络行为。

## 目标

- 单条命令在线安装，自动识别固件、版本、CPU 架构、包管理器和包架构。
- 当前开发范围：x86_64/amd64、官方 OpenWrt；22.03/23.05/24.10 使用 opkg/IPK，25.12.6 单独使用 apk-tools v3/APKv3。
- 每个 OpenWrt 版本使用匹配的官方 SDK 构建客户端和 LuCI 原生软件包（IPK 或 APKv3）。
- 目标版本矩阵：22.03.7、23.05.5、24.10.8。
- 25.12 APK/APKv3 不在本版范围；Debian、Ubuntu、generic Linux、ARM/ARM64/ARMv7 不在本版范围。
- ImmortalWrt、iStoreOS、LEDE、KWRT 等第三方固件需要各自 SDK 与真实 rootfs 验收，完成前不自动放行。

## 自动识别与安装安全

安装器必须同时验证：

1. 固件 ID 与精确版本。
2. CPU 架构为 x86_64/amd64。
3. 包管理器为 opkg，且未检测到 apk。
4. opkg 已声明 x86_64 包架构。
5. 选择与当前固件版本匹配的 IPK 和 SHA256 清单。
6. 校验两个 IPK 后再安装；任何未知或不匹配目标均停止，不猜测兼容性。

Universal Release 使用独立固定标签 `openrung-universal-v9.9.9`，不读取历史正式版 `releases/latest`。

## 不可变生产行为

- SOCKS5：固定 `127.0.0.1:44025`。
- IPv4/IPv6 双栈。
- SO_MARK：`0x4f52`；设置失败必须 fail closed。
- OpenRung 自身连接绕过 PassWall，避免代理回环。
- 不修改用户网关、DHCP、防火墙、NAT、默认路由或 DNS 行为。
- 保留原生产服务、配置、LuCI 页面与卸载清理逻辑。

## 发布门槛

本分支当前为开发状态，**没有可供一键安装的 Universal Release**。CI 的 SDK 编译和 IPK 元数据检查不代表系统兼容验收。

每个版本必须完成：
- 匹配 SDK 原生构建与 IPK/APKv3 格式、元数据检查；
- 对应版本必须分别在真实 OpenWrt x86_64 虚拟机和至少一台实体 x86_64 设备上完成安装、原位升级、卸载和重装；
- 实体机还必须验证冷启动/重启、物理网卡识别与链路稳定、真实 LAN/WAN 通信；两类环境都要验证 procd 服务启动、固定 SOCKS5 监听和实际代理访问；
- IPv4/IPv6、TCP/UDP SO_MARK、PassWall 隔离、DNS 与配置保留回归。

每个固件目标必须同时通过虚拟机和实体机验收；仅虚拟机通过不算正式支持。保留设备型号、CPU、网卡型号/驱动、固件镜像校验值、软件包校验值和完整测试日志作为证据。只有两类环境全部通过的固件版本才会进入在线安装器正式 allowlist 和正式 Release。
