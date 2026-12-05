# OpenRung for OpenWrt（x86_64 / ARM64 / ARMv7）

![Open Source](https://img.shields.io/badge/Open%20Source-Public%20Repository-blue?logo=github)
![Platform](https://img.shields.io/badge/Platform-OpenWrt%20x86__64%20%7C%20ARM64%20%7C%20ARMv7-blue)
![Build](https://img.shields.io/badge/Build-GitHub%20Actions-success)

面向 OpenWrt 系列固件的 OpenRung CLI + 中文 LuCI 管理包。项目提供 x86_64 七固件安装包，以及 ARM64、ARMv7 对应架构的软件包和自动识别安装逻辑。

> **默认安装版本：** [OpenRung 八固件统一正式版 v1.1.0（x86_64 + ARM64 + ARMv7）](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-x86_64-universal-v1.1.0)。此默认来源固定为该标签，不受其他 Release 发布时间影响。

> **许可证：** 本项目自编写的代码采用 **GNU GPL-3.0-or-later**。集成的 OpenRung 客户端及第三方组件仍遵守各自上游许可证与版权声明，详见 [LICENSE](./LICENSE) 和 [OpenRung 上游许可证](https://github.com/openrung/openrung/blob/main/LICENSE)。

## 一键安装（推荐）

适用于本项目已构建覆盖的 CPU 架构、包管理器和 OpenWrt 稳定分支。安装器按实际系统版本分支自动匹配，不再要求补丁版本号完全一致。请使用 root 用户通过 SSH 执行：

```sh
rm -f /tmp/openrung-install.sh
wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh
chmod 755 /tmp/openrung-install.sh
sh /tmp/openrung-install.sh
```

**正式版安装命令：** 上方命令下载仓库主分支安装脚本；脚本固定从「OpenRung 八固件统一正式版 v1.1.0」获取对应固件的软件包，不会因其他测试版或 x86_64 专项 Release 成为 latest 而改变默认安装来源。每次安装或升级前请重新下载，不要重复使用设备上的旧脚本。

**安装器工作方式：** 命令下载仓库 `main` 分支的安装脚本；脚本内部将 Release 标签固定为 `openrung-x86_64-universal-v1.1.0`，不会查询或跟随 GitHub `latest`。因此，更新安装脚本不等于更新软件包版本；默认安装包仍来自 v1.1.0 正式版。每次安装或升级前请重新下载脚本。

**自动识别与安全停止：** 安装器检测 CPU 架构、固件 ID/版本/描述、系统信息、实际包管理器（APK/OPKG）和软件包 ABI，再选择已构建的匹配包。下载核心包、LuCI 包及 SHA256 清单后，必须先校验通过才安装。固件无法确认、架构/ABI/包管理器不匹配、Release 资产缺失或 SHA256 校验失败时，安装器立即停止，不会猜测包、跨格式混装或强制安装。

**支持边界：** 当前覆盖本项目构建清单中的 x86_64 固件目标，以及明确列出的 ARM64、ARMv7 小端 ABI；不代表支持所有 OpenWrt 衍生固件、任意历史/未来版本或 MIPS、RISC-V 等未构建架构。实际设备仍须满足包格式和 ABI 要求。

**统一安装入口：** 安装器固定使用「OpenRung 八固件统一正式版 v1.1.0」，再依据设备 CPU 架构、固件 ID/版本/系统描述、ABI 和实际包管理器选择匹配的软件包。官方 OpenWrt x86_64 按稳定分支匹配：23.05.x 使用 23.05 分支 IPK，24.10.x（包括 24.10.3）使用 24.10 分支 IPK，25.12.x 使用 25.12 分支 APK。下载后执行 SHA256 校验；所选资产缺失、校验失败、ABI/包管理器不匹配时会停止，不会强行安装。

**兼容边界：** 补丁版本自动适配仅适用于已覆盖的同一稳定分支与相同包格式/ABI；不代表任意历史版本、未来主版本、SNAPSHOT 滚动构建或所有衍生固件都兼容。未知分支仍会安全停止。


> **完整操作说明：** 本 README 已包含一键安装、手动下载安装、SHA256 校验、APK/IPK 安装、初始化、状态检查、升级、卸载和故障排查命令。无需跳转其他文件即可完成操作。独立详细说明文件仅作为补充备份，内容应与本页保持一致。

## x86_64 固件包

| 固件目标 | 核心客户端 | LuCI 管理界面 |
|---|---|---|
| OpenWrt 23.05.6（IPK） | `openrung-client-openwrt-23.05.6.ipk` | `luci-app-openrung-openwrt-23.05.6.ipk` |
| OpenWrt 24.10.x（24.10.8 构建基线，IPK） | `openrung-client-openwrt-24.10.8.ipk` | `luci-app-openrung-openwrt-24.10.8.ipk` |
| OpenWrt 25.12.6（APK） | `openrung-client-openwrt-25.12.6.apk` | `luci-app-openrung-openwrt-25.12.6.apk` |
| ImmortalWrt 25.12.2（APK） | `openrung-client-immortalwrt-25.12.2.apk` | `luci-app-openrung-immortalwrt-25.12.2.apk` |
| LEDE x86_64（IPK） | `openrung-client-lede.ipk` | `luci-app-openrung-lede.ipk` |
| iStoreOS x86_64（APK） | `openrung-client-istoreos.apk` | `luci-app-openrung-istoreos.apk` |
| KWRT x86_64（APK） | `openrung-client-kwrt.apk` | `luci-app-openrung-kwrt.apk` |
| X-WRT x86_64（APK） | `openrung-client-x-wrt.apk` | `luci-app-openrung-x-wrt.apk` |

以上列出的是当前 Release 的 SDK 构建基线。安装器对官方 OpenWrt x86_64 按分支进行补丁版本匹配（24.10.3 等 24.10.x 使用 24.10.8 SDK 产物）；不会跨稳定分支或跨 IPK/APK 格式混装。

**兼容性清单：** 已同步机器可读的 [COMPATIBILITY-MANIFEST.json](./COMPATIBILITY-MANIFEST.json) 和[兼容性审计说明](./COMPATIBILITY-AUDIT.md)。本项目采用通用兼容性识别，不要求 Board Name / Model 精确命中白名单；仍会按 CPU 架构、软件包 ABI、包管理器、包格式及 Release 资产选择安装包，并执行 SHA256 校验。兼容清单按构建矩阵整理，不代表每个实体设备型号均已实机验证。

## ARM 架构支持

| 架构 | OpenWrt package arch | 包格式 | 说明 |
|---|---|---|---|
| ARM64 | `aarch64_generic`、`aarch64_armv8-a`、`aarch64_cortex-a53/a72/a76` | IPK；`aarch64_generic` 另有 APK | ARM64 / ARMv8 |
| ARMv7 | `arm_cortex-a5/a7/a8/a9/a15` 及清单列出的 VFP/NEON ABI | IPK；`arm_cortex-a15_neon-vfpv4` 另有 APK | Go `GOARM=7` |

ARM IPK 与 APK 分别使用 `ARM-SHA256SUMS`、`ARM-APK-SHA256SUMS`。安装器会检查 CPU 架构、包管理器和包 ABI；不匹配即停止。32 位 ARM 仅接受 `armv7l` / `armv7`，ARMv5/v6、未列出的 ARMv7 ABI，以及未列出的 ARM64 package arch 不在当前支持范围内。完整映射以 [兼容性清单](./COMPATIBILITY-MANIFEST.json) 为准。

## 手动下载、SHA256 校验与安装（进阶）

需要绕过自动安装器时，先按设备实际固件、CPU 架构、包管理器和 ABI 选择下方唯一匹配的一组命令。所有下载链接均固定指向 v1.1.0 Release；不要跨固件、架构或 APK/IPK 格式混装。校验命令必须显示两个软件包均为 `OK`，否则停止安装。

## 4. 手动下载、校验和安装命令

以下命令均在路由器 root SSH 会话执行。每组命令会下载对应的两个包和正确校验清单，先校验再安装。每次只执行与你的固件和架构对应的一组。


### 1. OpenWrt 25.12.6 x86_64（APK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-openwrt-25.12.6.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-openwrt-25.12.6.apk"
wget -O "luci-app-openrung-openwrt-25.12.6.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-openwrt-25.12.6.apk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-openwrt-25\.12\.6\.apk|luci-app-openrung-openwrt-25\.12\.6\.apk)$' "SHA256SUMS" | sha256sum -c -
apk add --allow-untrusted "./openrung-client-openwrt-25.12.6.apk" "./luci-app-openrung-openwrt-25.12.6.apk"
```

### 2. OpenWrt 24.10.x x86_64（含 24.10.3；使用 24.10.8 构建包，IPK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-openwrt-24.10.8.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-openwrt-24.10.8.ipk"
wget -O "luci-app-openrung-openwrt-24.10.8.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-openwrt-24.10.8.ipk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-openwrt-24\.10\.8\.ipk|luci-app-openrung-openwrt-24\.10\.8\.ipk)$' "SHA256SUMS" | sha256sum -c -
opkg update
opkg install "./openrung-client-openwrt-24.10.8.ipk"
opkg install "./luci-app-openrung-openwrt-24.10.8.ipk"
```

### 3. ImmortalWrt 25.12.2 x86_64（APK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-immortalwrt-25.12.2.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-immortalwrt-25.12.2.apk"
wget -O "luci-app-openrung-immortalwrt-25.12.2.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-immortalwrt-25.12.2.apk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-immortalwrt-25\.12\.2\.apk|luci-app-openrung-immortalwrt-25\.12\.2\.apk)$' "SHA256SUMS" | sha256sum -c -
apk add --allow-untrusted "./openrung-client-immortalwrt-25.12.2.apk" "./luci-app-openrung-immortalwrt-25.12.2.apk"
```

### 4. LEDE x86_64（IPK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-lede.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-lede.ipk"
wget -O "luci-app-openrung-lede.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-lede.ipk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-lede\.ipk|luci-app-openrung-lede\.ipk)$' "SHA256SUMS" | sha256sum -c -
opkg update
opkg install "./openrung-client-lede.ipk"
opkg install "./luci-app-openrung-lede.ipk"
```

### 5. iStoreOS x86_64（APK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-istoreos.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-istoreos.apk"
wget -O "luci-app-openrung-istoreos.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-istoreos.apk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-istoreos\.apk|luci-app-openrung-istoreos\.apk)$' "SHA256SUMS" | sha256sum -c -
apk add --allow-untrusted "./openrung-client-istoreos.apk" "./luci-app-openrung-istoreos.apk"
```

### 6. KWRT x86_64（APK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-kwrt.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-kwrt.apk"
wget -O "luci-app-openrung-kwrt.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-kwrt.apk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-kwrt\.apk|luci-app-openrung-kwrt\.apk)$' "SHA256SUMS" | sha256sum -c -
apk add --allow-untrusted "./openrung-client-kwrt.apk" "./luci-app-openrung-kwrt.apk"
```

### 7. X-WRT x86_64（APK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-x-wrt.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-x-wrt.apk"
wget -O "luci-app-openrung-x-wrt.apk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-x-wrt.apk"
wget -O "SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/SHA256SUMS"
grep -E '  (openrung-client-x-wrt\.apk|luci-app-openrung-x-wrt\.apk)$' "SHA256SUMS" | sha256sum -c -
apk add --allow-untrusted "./openrung-client-x-wrt.apk" "./luci-app-openrung-x-wrt.apk"
```

### 8. ARM64 aarch64_generic（IPK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-arm64.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-arm64.ipk"
wget -O "luci-app-openrung-arm64.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-arm64.ipk"
wget -O "ARM-SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/ARM-SHA256SUMS"
grep -E '  (openrung-client-arm64\.ipk|luci-app-openrung-arm64\.ipk)$' "ARM-SHA256SUMS" | sha256sum -c -
opkg update
opkg install "./openrung-client-arm64.ipk"
opkg install "./luci-app-openrung-arm64.ipk"
```

### 9. ARMv7 arm_cortex-a7（IPK）

```sh
mkdir -p /tmp/openrung-pkgs && cd /tmp/openrung-pkgs
wget -O "openrung-client-arm32.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/openrung-client-arm32.ipk"
wget -O "luci-app-openrung-arm32.ipk" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/luci-app-openrung-arm32.ipk"
wget -O "ARM-SHA256SUMS" "https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0/ARM-SHA256SUMS"
grep -E '  (openrung-client-arm32\.ipk|luci-app-openrung-arm32\.ipk)$' "ARM-SHA256SUMS" | sha256sum -c -
opkg update
opkg install "./openrung-client-arm32.ipk"
opkg install "./luci-app-openrung-arm32.ipk"
```

## 5. ARM APK 手动安装（OpenWrt 25.12）

自动安装器优先推荐第 3 节命令。需要手动安装时，先确认设备 ABI 和包管理器。以下命令分别适用于 OpenWrt 25.12.6 的 ARM64、ARMv7 APK 构建目标。

### 5.1 ARM64（aarch64_generic）

```sh
set -e
mkdir -p /tmp/openrung-pkgs
cd /tmp/openrung-pkgs
BASE="https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0"
wget -O openrung-client-arm64-aarch64_generic.apk "$BASE/openrung-client-arm64-aarch64_generic.apk"
wget -O luci-app-openrung-arm64-aarch64_generic.apk "$BASE/luci-app-openrung-arm64-aarch64_generic.apk"
wget -O ARM-APK-SHA256SUMS "$BASE/ARM-APK-SHA256SUMS"
grep -E '  (openrung-client-arm64-aarch64_generic\.apk|luci-app-openrung-arm64-aarch64_generic\.apk)$' ARM-APK-SHA256SUMS | sha256sum -c -
apk add --allow-untrusted ./openrung-client-arm64-aarch64_generic.apk ./luci-app-openrung-arm64-aarch64_generic.apk
```

### 5.2 ARMv7（arm_cortex-a15_neon-vfpv4）

```sh
set -e
mkdir -p /tmp/openrung-pkgs
cd /tmp/openrung-pkgs
BASE="https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.1.0"
wget -O openrung-client-arm32-arm_cortex-a15_neon-vfpv4.apk "$BASE/openrung-client-arm32-arm_cortex-a15_neon-vfpv4.apk"
wget -O luci-app-openrung-arm32-arm_cortex-a15_neon-vfpv4.apk "$BASE/luci-app-openrung-arm32-arm_cortex-a15_neon-vfpv4.apk"
wget -O ARM-APK-SHA256SUMS "$BASE/ARM-APK-SHA256SUMS"
grep -E '  (openrung-client-arm32-arm_cortex-a15_neon-vfpv4\.apk|luci-app-openrung-arm32-arm_cortex-a15_neon-vfpv4\.apk)$' ARM-APK-SHA256SUMS | sha256sum -c -
apk add --allow-untrusted ./openrung-client-arm32-arm_cortex-a15_neon-vfpv4.apk ./luci-app-openrung-arm32-arm_cortex-a15_neon-vfpv4.apk
```

### 5.3 手动安装后的统一初始化

自动安装器会自动执行初始化；只有手动安装才需要执行：

```sh
uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci set openrung.main.passwall_guard='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
sleep 5
```

默认 SOCKS5 监听固定为 `127.0.0.1:44025`。LuCI 不提供端口修改入口；不要设置 `openrung.main.proxy_port`。安装、升级、卸载流程不会停止 PassWall，也不会修改 PassWall 规则、防火墙、NAT 或策略路由。

## 安装后初始化与检查

安装完成后，可按需初始化并启动服务：

```sh
uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci set openrung.main.passwall_guard='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

检查服务和本地监听：

```sh
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp 2>/dev/null | grep ':44025' || netstat -lntp 2>/dev/null | grep ':44025'
logread -e openrung | tail -50
```

- LuCI 页面菜单名称为 **OpenRung**，提供中文配置界面。
- 默认本地代理监听地址为 `127.0.0.1:44025`，仅绑定回环地址，不向 LAN 暴露无认证代理。
- 本地监听端口固定为 `44025`，LuCI 不提供修改入口。
- 节点筛选支持国家代码、Relay ID、Relay Label；全部留空时由官方引擎自动选择。
- 进程运行或本地端口监听只证明本地服务已启动，不能单独证明远端节点已连接；还需进行实际网络访问测试。

## 升级方法

升级前先备份配置，再重新执行本页顶部的一键安装命令。安装器仍固定使用 v1.1.0 Release，并按当前设备重新识别匹配包；升级只重启 OpenRung，不暂停或重启 PassWall，也不修改 PassWall 规则、防火墙、NAT 或策略路由。

```sh
[ ! -f /etc/config/openrung ] || cp -p /etc/config/openrung "/root/openrung.config.backup.$(date +%Y%m%d-%H%M%S)"
rm -f /tmp/openrung-install.sh
wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh
chmod 755 /tmp/openrung-install.sh
sh /tmp/openrung-install.sh
```

## 故障排查

GitHub 下载失败时，先检查 DNS、HTTPS、CA 证书和系统时间：

```sh
date
nslookup github.com
wget -S -O /tmp/openrung-readme-test https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/README.md
```

包管理器索引或依赖解析失败时，根据设备实际包管理器执行其中一条：

```sh
opkg update
# 或者（OpenWrt 25.12 / APK 固件）
apk update
```

服务未启动或端口未监听时收集以下信息：

```sh
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp 2>/dev/null || netstat -lntp 2>/dev/null
logread -e openrung | tail -100
uname -m
cat /etc/openwrt_release
cat /etc/os-release 2>/dev/null
command -v apk || true
command -v opkg || true
opkg print-architecture 2>/dev/null || true
apk --print-arch 2>/dev/null || true
```

**安全处理：** SHA256 校验失败、Release 资产缺失、固件识别不明确、架构/ABI/包管理器不匹配时必须停止。不要跳过校验，不要使用 `--force-architecture` 或 `--force-depends`，也不要跨 APK/IPK 或跨架构混装。

## 一键卸载（APK / IPK 自动识别）

适用于本项目已安装的 x86_64、ARM64、ARMv7 版本。请以 root 用户通过 SSH 登录路由器，完整复制下面整段命令执行。脚本会自动识别 `apk` 或 `opkg`，先备份配置，再停止服务、取消开机启动，卸载 LuCI 和核心包，并检查残留。默认保留配置和备份。

```sh
cat > /tmp/openrung-uninstall.sh <<'OPENRUNG_UNINSTALL'
#!/bin/sh
set -u

say() { printf '%s\n' "[OpenRung 卸载] $*"; }
fail() { say "错误：$*"; exit 1; }

[ "$(id -u)" = "0" ] || fail "请使用 root 用户执行。"

# 先备份配置；默认不删除 /etc/config/openrung。
BACKUP="/root/openrung.config.backup.$(date +%Y%m%d-%H%M%S 2>/dev/null || echo manual)"
if [ -f /etc/config/openrung ]; then
  cp -p /etc/config/openrung "$BACKUP" || fail "配置备份失败，已停止卸载。"
  say "配置已备份到：$BACKUP"
else
  say "未发现 /etc/config/openrung，跳过配置备份。"
fi

# 停止服务并取消开机启动。
if [ -x /etc/init.d/openrung ]; then
  /etc/init.d/openrung stop || say "服务停止命令返回非零，继续检查卸载。"
  /etc/init.d/openrung disable || say "取消开机启动返回非零，继续检查卸载。"
else
  say "未发现 /etc/init.d/openrung。"
fi

# 自动识别包管理器。
if command -v apk >/dev/null 2>&1; then
  PM="apk"
elif command -v opkg >/dev/null 2>&1; then
  PM="opkg"
else
  fail "未检测到 apk 或 opkg，无法安全判断软件包状态。"
fi
say "检测到包管理器：$PM"

remove_pkg() {
  pkg="$1"
  if [ "$PM" = "apk" ]; then
    if apk info -e "$pkg" >/dev/null 2>&1; then
      say "正在卸载：$pkg"
      apk del "$pkg" || fail "卸载 $pkg 失败；请检查包管理器错误。"
    else
      say "未安装，跳过：$pkg"
    fi
  else
    if opkg list-installed 2>/dev/null | awk -v p="$pkg" '$1 == p { found=1 } END { exit !found }'; then
      say "正在卸载：$pkg"
      opkg remove "$pkg" || fail "卸载 $pkg 失败；请检查包管理器错误。"
    else
      say "未安装，跳过：$pkg"
    fi
  fi
}

# 先卸载 LuCI，再卸载客户端核心。
remove_pkg "luci-app-openrung"
remove_pkg "openrung-client"

# 清理本项目安装器临时文件，不碰用户配置及其他软件。
rm -rf /tmp/openrung-install /tmp/openrung-pkgs
rm -f /tmp/openrung-install.sh /tmp/openrung-uninstall.sh

say "卸载命令执行完毕，正在检查残留状态。"
if [ "$PM" = "apk" ]; then
  apk info 2>/dev/null | grep -i openrung || true
else
  opkg list-installed 2>/dev/null | grep -i openrung || true
fi
[ ! -x /etc/init.d/openrung ] || say "提示：服务脚本仍存在，请检查是否有其他软件包提供该文件。"
[ ! -f /etc/config/openrung ] || say "配置文件仍保留：/etc/config/openrung（默认保护行为）。"
say "完成。若要彻底删除配置，请先确认已保存所需设置，再单独执行下方可选清理命令。"
OPENRUNG_UNINSTALL

chmod 755 /tmp/openrung-uninstall.sh
sh /tmp/openrung-uninstall.sh
```

**卸载后检查：**

```sh
echo "===== OpenRung 软件包 ====="
if command -v apk >/dev/null 2>&1; then
  apk info 2>/dev/null | grep -i openrung || echo "未发现 OpenRung APK 包"
elif command -v opkg >/dev/null 2>&1; then
  opkg list-installed 2>/dev/null | grep -i openrung || echo "未发现 OpenRung IPK 包"
fi
echo "===== 服务脚本 ====="
[ -e /etc/init.d/openrung ] && ls -l /etc/init.d/openrung || echo "服务脚本不存在"
echo "===== 配置文件 ====="
[ -e /etc/config/openrung ] && ls -l /etc/config/openrung || echo "配置文件不存在"
echo "===== 进程 ====="
pgrep -af openrung 2>/dev/null || echo "未发现 OpenRung 进程"
```

**可选：彻底删除配置和备份（不可恢复）**。只有确定不再需要旧配置时才执行：

```sh
rm -f /etc/config/openrung
rm -f /root/openrung.config.backup*
```

默认卸载不会执行以上清理，也不会删除其他软件或系统依赖。若只想手动卸载，APK 使用 `apk del luci-app-openrung openrung-client`；IPK 使用 `opkg remove luci-app-openrung openrung-client`。详细说明见[《八固件统一版安装使用说明》第 9 节](./七固件安装使用说明.md#9-统一停止禁用与卸载apk--ipk-自动识别)。

## 项目实现与安全说明

- `openrung-client`：从 OpenRung 上游源码构建的 Linux 客户端。
- `luci-app-openrung`：中文 LuCI 管理界面。
- 使用 procd 管理后台服务并配置开机启动和进程异常重启。
- 默认使用无 TUN 的本地代理模式。
- LuCI 状态检查实际 TCP 监听地址/端口，并区分进程状态与监听状态。
- OpenRung 上游 TCP、DNS、UDP/QUIC 套接字使用 Linux `SO_MARK=0xff` 标记，供 PassWall / PassWall 2 的本机代理绕过规则识别，避免 OpenRung 上游连接再次进入 PassWall 形成代理回环。
- 所有 x86_64、ARM64、ARMv7、IPK、APK 构建入口统一应用同一份 Linux socket 保护补丁，并在构建前执行 TCP、DNS、UDP socket 保护测试，避免不同架构包出现功能不一致。
- 升级时自动清理旧版 `proxy_port`、`passwall_guard`、`passwall_service` 和未使用的 `log_file` 配置；固定监听端口为 `127.0.0.1:44025`。升级只重启 OpenRung，不停止或重启 PassWall。
- OpenRung 节点检查不再停止或重启 PassWall；PassWall 可持续运行并使用 OpenRung 的本地 SOCKS5 节点。
- 每次构建记录打包仓库与上游源码的精确 commit，并随包提供 `SOURCE-INFO.txt`、许可证及第三方声明文件。

## 运行验收清单

1. LuCI 状态栏显示实际监听地址和端口。
2. `ubus call service list '{"name":"openrung"}'` 显示服务实例正在运行。
3. `ss -lntp` 或 `netstat -lntp` 显示配置端口正在监听。
4. 本地代理固定监听 `127.0.0.1:44025`，LuCI 不提供修改入口。
5. 重启路由器后服务能够自动启动。
6. 使用本地代理完成实际网络访问，确认远端连接可用。

**构建验证不等于所有实体设备安装验证。** 设备最终是否可用，还取决于固件差异、依赖、网络环境和实际运行测试。

## 相关链接

- [固定的八固件统一正式版 v1.1.0下载](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-x86_64-universal-v1.1.0)
- [八固件统一版完整安装与卸载说明](./七固件安装使用说明.md)
- [GitHub Actions 构建记录](https://github.com/mengxianbo/openwrt-openrung/actions)
- [问题反馈](https://github.com/mengxianbo/openwrt-openrung/issues)

---

<div align="center">

**⚡ OPENWRT × OPENRUNG — BUILT FOR THE COMMUNITY**

[⭐ Star this project](https://github.com/mengxianbo/openwrt-openrung) · [View Repository](https://github.com/mengxianbo/openwrt-openrung)

</div>



## PassWall 手动配置与网络部署模式

OpenRung 作为本地 SOCKS5 代理提供端，供 PassWall / PassWall 2 作为上游节点使用。请在 PassWall 或 PassWall 2 的节点管理页面手动新增 SOCKS5 节点：

| 参数 | 值 |
|---|---|
| 类型 | SOCKS5 |
| 地址 | `127.0.0.1` |
| 端口 | `44025` |
| 用户名 / 密码 | 默认留空；若你自行启用了认证则填写对应凭据 |

OpenRung 的 SOCKS5 监听固定为 `127.0.0.1:44025`，仅供同一台 OpenWrt 上的 PassWall 使用，不向 LAN 暴露。OpenRung 自己连接远端 Relay 的流量通过 `SO_MARK=0xff` 走本机代理绕过路径，防止 PassWall 再次接管 OpenRung 的上游连接；PassWall 保持运行，国内直连、国外代理等分流仍由 PassWall 原有规则决定。

LuCI 的“网络部署模式”提供自动识别、主路由、旁路由三种选项，并在服务启动时记录 LAN 地址、WAN 协议和默认路由，状态文件为 `/var/run/openrung-network.status`。

**代理回环保护说明：** 客户端在 Linux 上为 TCP、DNS 和 UDP/QUIC 套接字设置 `SO_MARK=0xff`。PassWall / PassWall 2 的本机代理绕过规则应保留对该标记的放行处理。该机制不创建 PassWall 节点、不修改分流规则，也不暂停 PassWall。若设备另有 mwan3 等程序改写 socket mark，仍需在设备上实测确认标记没有被覆盖。

**安全边界：** 由于 44025 仅监听本机回环地址，主路由/旁路由选项不会擅自添加 TPROXY、REDIRECT、NAT、防火墙放行规则，也不会修改 WAN/LAN 默认网关或其他服务的路由。这里的自动识别属于网络诊断，不是完整的拓扑自动配置。服务日志可用 `logread -e openrung` 查看。

## 正式版发布与验收

正式版发布工作流为 `.github/workflows/publish-unified-release.yml`，只在 GitHub Actions 手动触发。它会检查同一 main 提交的 x86_64 SDK、ARM IPK、ARM APK 三组构建均成功，再组装资产、核对兼容清单、重新生成并验证三份 SHA256 清单，最后创建独立的 Draft Release。默认新标签为 `openrung-x86_64-universal-v1.2.0`，可在触发时指定其他未使用的版本标签。

**该工作流只创建草稿，不会自动发布，也不会覆盖已有正式版。** 完成实际 OpenWrt/iStoreOS 设备的安装、升级、卸载验证并审核草稿资产后，再由维护者在 GitHub Releases 页面点击 Publish release。CI 构建通过不等于实体设备实测通过。


## OpenWrt 原生 DNS 接入 OpenRung（可选）

默认关闭，不影响现有 dnsmasq、MosDNS、PassWall 或其他 DNS 服务。启用后只接管 OpenWrt 默认 dnsmasq 的外部上游查询：

- dnsmasq 继续负责 DHCP、本地域名和 LAN DNS 入口（53 端口）。
- OpenRung 新增仅绑定回环地址的 DNS 入口：`127.0.0.1:44027`（UDP/TCP）。
- DNS 转发器把查询封装为 DNS-over-TCP，并通过现有 SOCKS5 `127.0.0.1:44025` 转发到配置的主/备用 DNS。
- 不占用、不改变 `44025` 代理端口和 `44026` 内部节点端口；不接管 PassWall 自己的 DNS 实例，不修改防火墙、NAT、策略路由。
- 为避免 OpenRung 启动时“先解析节点/控制面域名、却要求 DNS 先经过尚未连接的 OpenRung”形成引导循环，服务会等到代理端口和 DNS 监听均就绪后才切换 dnsmasq。首次连接成功前仍使用原 DNS 配置。
- OpenRung 启动、断线或重连时会先恢复原 dnsmasq 上游，避免客户端在寻找节点时依赖自身代理 DNS；节点连接成功后再重新接管。直接查询 44027 时若 SOCKS5 不可用会返回 SERVFAIL，不会直连回退。停止/禁用服务时同样恢复启用前保存的 dnsmasq `server` 与 `noresolv` 设置。

### 启用

在 LuCI 的 **OpenRung → 接管 OpenWrt 原生 DNS** 勾选并保存/应用。也可通过 SSH：

```sh
uci set openrung.main.system_dns='1'
uci commit openrung
/etc/init.d/openrung restart
```

### 检查

```sh
echo "===== OpenRung DNS UDP/TCP 监听 ====="
ss -lnup 2>/dev/null | grep ':44027'
ss -lntp 2>/dev/null | grep ':44027'

echo "===== dnsmasq 上游 ====="
uci show dhcp.@dnsmasq[0] | grep -E 'noresolv|server'

echo "===== DNS 查询 ====="
nslookup www.baidu.com 127.0.0.1
nslookup www.google.com 127.0.0.1

echo "===== OpenRung 日志 ====="
logread -e openrung | tail -60
```

dnsmasq 的外部上游应显示 `127.0.0.1#44027`。本地域名仍由 dnsmasq 本地回答。实际查询成功还要求 OpenRung 已连接可用节点。

### 关闭并恢复

```sh
uci set openrung.main.system_dns='0'
uci commit openrung
/etc/init.d/openrung restart
```

停止服务也会先恢复原 dnsmasq 上游。若需要手动确认恢复结果：

```sh
uci show dhcp.@dnsmasq[0] | grep -E 'noresolv|server'
```

