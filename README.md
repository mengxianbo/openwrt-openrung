# OpenRung 通用版 1.2.6

OpenRung 是网络连接客户端及 LuCI 管理插件。本分支用于 **多架构通用版**，适配不同 OpenWrt 小版本和运行环境；原有专版正式发布保持独立。

> 本版本发布 Tag：`openrung-universal-v1.2.6`
>
> 原有专版 `openrung-openwrt-24.10.3-x86_64-v1.2.6+515` 保持独立。本 README 对应 Universal 通用版修复与发布分支。

## OpenWrt 24.10.8 x86_64 专版发布通道

本分支同时准备独立的 OpenWrt 24.10.8 x86_64 专版，包版本为 `1.2.7-r1`，目标 Release Tag 为 `openrung-openwrt-24.10.8-x86_64-v1.2.7+r1`。它使用 OpenWrt 官方 24.10.8 x86/64 SDK 编译，并在匹配的 24.10.8 rootfs 中验证安装；**只有全部架构构建、客户端测试和 24.10.8 安装验证通过后才会正式发布**。

此专版与 `openrung-universal-v1.2.6` 分开管理，不覆盖 Universal 1.2.6，也不把 x86_64 专版标记为 GitHub Latest。安装器检测到 OpenWrt 24.10.8 x86_64 时会选择上述专版 Tag；其他架构仍使用 Universal 通用版资源。

正式 Release 发布后，24.10.8 x86_64 设备可执行：

```sh
curl -fsSL https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/release/openwrt-24.10.8-broker-ip/install.sh | sh
```

## 支持与验收范围

| 平台/目标 | 状态 | 说明 |
|---|---|---|
| Kiddin OpenWrt 23.05 x86_64 | **实际设备验收通过** | 用户已确认客户端、LuCI 插件、页面及功能正常 |
| OpenWrt 24.10.3 x86_64 | CI 构建通过 | SDK 原生 IPK，客户端架构 x86_64，LuCI 架构 all |
| OpenWrt 24.10.8 x86_64 | 新专版目标 | 官方 24.10.8 SDK 编译；匹配 rootfs 安装验证通过后正式发布 |
| OpenWrt 25.12.6 x86_64 | CI 构建通过 | SDK 原生 APKv3，客户端架构 x86_64，LuCI 架构 noarch |
| Linux amd64 | CI 交叉编译通过 | 独立客户端二进制 |
| Linux ARMv5 / ARMv7 / ARM64 | CI 交叉编译通过 | 分别提供 ARMv5、ARMv7 32 位及 AArch64 客户端；无真实 ARM 设备验收 |
| OpenWrt 24.10.3 ARMv5 | CI 构建及包检查通过 | kirkwood/generic，arm_xscale IPK |
| OpenWrt 24.10.3 ARM64 | CI 构建及包检查通过 | armsr/armv8，aarch64_generic IPK |
| OpenWrt 24.10.3 ARMv7 | CI 构建及包检查通过 | armsr/armv7，arm_cortex-a15_neon-vfpv4 IPK |

适用部署场景包括 x86_64 主路由、旁路由、PVE LXC、虚拟机及实体机。具体固件是否兼容仍取决于其 OpenWrt 基础版本、包管理器及系统依赖。ARM IPK 仅适用于表中对应的包架构（arm_xscale、arm_cortex-a15_neon-vfpv4、aarch64_generic）；安装前请用 `opkg print-architecture` 核对，不能因为 CPU 同属 ARM 就跨架构安装。不要把 CI 构建验证理解为所有第三方固件都已逐一实机测试。

## 官方 Release 安装（推荐）

**正式稳定版安装目标：** `OpenRung Universal 1.2.6`

Release 地址：

- 下载页：<https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v1.2.6>
- 固定版本下载根地址：<https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-universal-v1.2.6>
- 校验文件：`SHA256SUMS`

以下命令直接从正式 Release 下载，不需要手动上传 IPK/APK。请先确认设备包管理器和架构，只执行与设备匹配的一组命令。**不要跨架构安装**。

### 1. OpenWrt / ImmortalWrt 等 opkg（IPK）

先查看设备架构：

```sh
opkg print-architecture
uname -m
```

#### x86_64（OpenWrt 24.10.3 IPK）

```sh
cd /tmp
BASE='https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-universal-v1.2.6'
wget -O SHA256SUMS "$BASE/SHA256SUMS"
wget -O openrung-client_x86_64.ipk "$BASE/openrung-client_x86_64.ipk"
wget -O luci-app-openrung_all.ipk "$BASE/luci-app-openrung_all.ipk"
grep -E '  (openrung-client_x86_64\.ipk|luci-app-openrung_all\.ipk)$' SHA256SUMS | sha256sum -c -
opkg install ./openrung-client_x86_64.ipk ./luci-app-openrung_all.ipk
```

#### ARMv5（仅匹配 arm_xscale）

适用于对应的 Kirkwood/generic 目标；先确认 `opkg print-architecture` 包含 `arm_xscale`。

```sh
cd /tmp
BASE='https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-universal-v1.2.6'
wget -O SHA256SUMS "$BASE/SHA256SUMS"
wget -O openrung-client_arm_xscale.ipk "$BASE/openrung-client_arm_xscale.ipk"
wget -O luci-app-openrung_all.ipk "$BASE/luci-app-openrung_all.ipk"
grep -E '  (openrung-client_arm_xscale\.ipk|luci-app-openrung_all\.ipk)$' SHA256SUMS | sha256sum -c -
opkg install ./openrung-client_arm_xscale.ipk ./luci-app-openrung_all.ipk
```

#### ARMv7（仅匹配 arm_cortex-a15_neon-vfpv4）

适用于对应的 armsr/armv7 目标；并非所有 32 位 ARMv7 设备都使用这个 ABI。

```sh
cd /tmp
BASE='https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-universal-v1.2.6'
wget -O SHA256SUMS "$BASE/SHA256SUMS"
wget -O openrung-client_arm_cortex-a15_neon-vfpv4.ipk "$BASE/openrung-client_arm_cortex-a15_neon-vfpv4.ipk"
wget -O luci-app-openrung_all.ipk "$BASE/luci-app-openrung_all.ipk"
grep -E '  (openrung-client_arm_cortex-a15_neon-vfpv4\.ipk|luci-app-openrung_all\.ipk)$' SHA256SUMS | sha256sum -c -
opkg install ./openrung-client_arm_cortex-a15_neon-vfpv4.ipk ./luci-app-openrung_all.ipk
```

#### ARM64 / AArch64（仅匹配 aarch64_generic）

适用于对应的 armsr/armv8 通用目标；先确认 `opkg print-architecture` 包含 `aarch64_generic`。

```sh
cd /tmp
BASE='https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-universal-v1.2.6'
wget -O SHA256SUMS "$BASE/SHA256SUMS"
wget -O openrung-client_aarch64_generic.ipk "$BASE/openrung-client_aarch64_generic.ipk"
wget -O luci-app-openrung_all.ipk "$BASE/luci-app-openrung_all.ipk"
grep -E '  (openrung-client_aarch64_generic\.ipk|luci-app-openrung_all\.ipk)$' SHA256SUMS | sha256sum -c -
opkg install ./openrung-client_aarch64_generic.ipk ./luci-app-openrung_all.ipk
```

### 2. OpenWrt 25.12 APKv3（当前提供 x86_64）

确认设备使用 apk，并查看架构：

```sh
apk --print-arch
```

仅对 x86_64 APKv3 设备执行：

```sh
cd /tmp
BASE='https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-universal-v1.2.6'
wget -O SHA256SUMS "$BASE/SHA256SUMS"
wget -O openrung-client_x86_64.apk "$BASE/openrung-client_x86_64.apk"
wget -O luci-app-openrung_all.apk "$BASE/luci-app-openrung_all.apk"
grep -E '  (openrung-client_x86_64\.apk|luci-app-openrung_all\.apk)$' SHA256SUMS | sha256sum -c -
apk add --allow-untrusted ./openrung-client_x86_64.apk ./luci-app-openrung_all.apk
```

### 3. 安装完成后的检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -80
```

刷新 LuCI 页面，在「服务」中打开 OpenRung。SOCKS5 监听地址固定为 `127.0.0.1:44025`。端口监听仅代表本地服务已启动，不代表远端代理节点可用；请再进行实际代理连通性测试。

### 4. 升级

使用与当前设备相同架构、相同包管理器的上述下载及校验命令，再执行对应的 `opkg install` 或 `apk add --allow-untrusted`。建议升级前备份配置：

```sh
cp -a /etc/config/openrung /etc/config/openrung.backup
```

### 5. 卸载

opkg / IPK：

```sh
/etc/init.d/openrung stop
/etc/init.d/openrung disable
opkg remove luci-app-openrung openrung-client
```

apk / APKv3：

```sh
/etc/init.d/openrung stop
/etc/init.d/openrung disable
apk del luci-app-openrung openrung-client
```

卸载后配置文件 `/etc/config/openrung` 是否保留由用户决定；确认不再需要时再手动删除。不要直接删除运行目录或网络配置来代替包管理器卸载。

## 安装后检查

```sh
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -80
```

SOCKS5 监听地址固定为 `127.0.0.1:44025`。端口监听只代表本地服务已监听，不代表远端节点一定可用；还应进行实际代理访问测试。

## 本次 IPv6 与 PassWall 修复

本次正式版基于官方 OpenRung Universal 1.2.6 生产逻辑，补齐 IPv6 UDP 双栈打洞、IPv6 PassWall 流量保护、DNS 上游套接字 SO_MARK 保护、IPv6 fwmark 策略路由维护与验证，并通过 Linux AMD64 实际 IPv4/IPv6 TCP/UDP/DNS 套接字标记回归测试及多架构构建检查。IPv6 默认路由尚未就绪时不阻断 IPv4 服务，IPv6 watcher 会持续重试。

## 网络与兼容性边界

- 保留原有 DNS 处理路径。
- VLESS TCP/UDP Socket 使用 `SO_MARK=0x4f52`；标记设置失败时按 Fail Closed 处理。
- SOCKS5 固定为 `127.0.0.1:44025`，不在 LuCI 中开放端口修改。
- 保留 PassWall 流量隔离保护；不擅自更改网关、DHCP、默认路由或现有策略路由。
- 不修改用户现有网络拓扑。
- 不混入实验 DNS、Logo 或 UI 布局变更；原插件功能及界面保持原有设计。

## 升级

下载新版本对应的客户端包和 LuCI 包，校验 SHA256 后使用对应包管理器原位安装。升级前建议备份配置：

```sh
cp -a /etc/config/openrung /etc/config/openrung.backup
```

安装包会保留 OpenWrt 配置文件 `/etc/config/openrung`。升级后检查服务状态及实际代理连接。

## 卸载

### opkg / IPK

```sh
/etc/init.d/openrung stop
/etc/init.d/openrung disable
opkg remove luci-app-openrung openrung-client
```

### apk / APKv3

```sh
/etc/init.d/openrung stop
/etc/init.d/openrung disable
apk del luci-app-openrung openrung-client
```

卸载后请检查是否仍需要保留 `/etc/config/openrung`；确认不再需要时再手动删除配置文件。

## 自动构建与发布

通用版自动发布集成在 [Universal architecture cross-compile validation](.github/workflows/test-universal-crosscompile.yml) 工作流中：

1. 在 Universal 发布分支维护代码；本次修复分支为 `fix/openrung-universal-1.2.6-ipv6-parity`。
2. 将客户端和 LuCI 包版本更新为相同版本。
3. 发布提交信息包含 `[release-universal]` 标记。
4. 工作流执行 Linux amd64、ARMv5、ARMv7、ARM64 交叉编译；并构建 OpenWrt 24.10.3 x86_64、ARMv5、ARMv7、ARM64 IPK，以及 OpenWrt 25.12.6 x86_64 APKv3。
5. 所有构建任务成功后，检查安装包元数据、包内 ELF 架构和必要文件，生成覆盖 Release 全部资产的 SHA256SUMS，并自动更新 Universal GitHub Release。
6. 如果目标 Universal Release 已存在，工作流只追加 ARM 资产并刷新校验清单；不会改动原有 x86_64 资产，也不会覆盖原专版 Release。

本次修复版继续使用 Universal 1.2.6 的正式 Tag `openrung-universal-v1.2.6`，更新该 Universal Release 的代码快照、安装包资产和 SHA256SUMS；不会修改原有专版 Tag/Release。安装和卸载命令以上方“官方 Release 安装（推荐）”及“卸载”章节为准。未来升级版本号时，必须同步更新工作流中的版本校验、发布标题和 Tag 规则。

## 许可证

GPL-3.0-or-later。第三方依赖、版权及分发说明以仓库内 LICENSE、COPYRIGHT 和 THIRD_PARTY_NOTICES 文件为准。
