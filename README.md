# OpenRung Universal

OpenRung 是面向 OpenWrt 的客户端与 LuCI 管理插件。仓库同时包含客户端打包、LuCI 页面、架构构建脚本、统一安装器、兼容性测试和发布工作流。

> **当前代码版本：9.9.9.2（已合并到 main）**  
> 合并提交：`661a7cb08b62f8a354970325b797dba013da2c16`  
> 9.9.9.1 的正式标签和 Release 资产保持不变。**9.9.9.2 的正式 Release/标签及可供一键安装的发布资产尚需单独创建**；在 9.9.9.2 Release 资产实际出现前，请勿把下方 9.9.9.2 发布地址当作已经可下载的文件。

## 目录与文件说明

| 路径 | 用途 |
|---|---|
| `install.sh` | 统一在线安装器：检查 OpenWrt 身份、CPU 架构和包管理器，选择匹配包并校验 SHA256 后安装。注意：当前仓库中的脚本仍固定指向 9.9.9.1，9.9.9.2 正式发布前必须同步升级其版本标签和资产文件名。 |
| `INSTALL-GUIDE.md` | 安装器使用说明及兼容架构简表；当前文档仍有 9.9.9.1 旧版本信息。 |
| `COMPATIBILITY-MANIFEST.json` | 机器可读的架构、包管理器、ABI、运行行为和验收状态清单；当前文件仍记录 9.9.9.1，发布 9.9.9.2 时应同步更新。 |
| `package/openrung-client/Makefile` | OpenRung 客户端 OpenWrt 软件包定义、版本号、依赖及安装布局。 |
| `package/openrung-client/openrung.config` | 默认 UCI 配置：服务开关、运行模式、独立 DNS 和 Broker 域名。 |
| `package/openrung-client/openrung.init` | procd 服务管理脚本：启动客户端、固定代理端口、PassWall 防回环守护及 IPv6 策略守护。 |
| `package/openrung-client/openrung-client-wrapper` | 客户端启动包装脚本。 |
| `package/openrung-client/openrung-passwall-guard` | 维护 OpenRung 流量绕过 PassWall 的防回环规则。 |
| `package/openrung-client/openrung-ipv6-policy` | 管理 OpenRung 标记流量所需的 IPv6 策略路由。 |
| `package/openrung-client/files/openrung-identity-reset` | 手动重启服务时执行身份轮换、备份、注册等待及失败回滚。 |
| `package/luci-app-openrung/Makefile` | LuCI 管理插件的软件包定义及安装文件清单。 |
| `package/luci-app-openrung/controller.lua` | LuCI 菜单入口和控制器。 |
| `package/luci-app-openrung/openrung.lua` | LuCI 服务配置、状态展示和操作逻辑。 |
| `package/luci-app-openrung/luasrc/view/cbi/openrung_broker_domain.htm` | Broker 域名编辑相关视图。 |
| `scripts/build_universal_arm_sdk_999.sh` | 使用指定 OpenWrt SDK 构建 ARM 原生 IPK，并核对包架构、版本及包内文件。 |
| `scripts/build_universal_arm_sdk.sh` | ARM SDK 构建辅助脚本（如被工作流调用）。 |
| `scripts/test_universal_installer_contract.sh` | 检查统一安装器与架构资产选择约定。 |
| `scripts/test_passwall_guard*.sh` | PassWall 防回环规则测试。 |
| `.github/workflows/build.yml` | x86_64 客户端编译、IPK/APKv3 打包、安装/升级验证及 Actions 构建产物上传。 |
| `.github/workflows/universal-9.9.9-arm.yml` | ARM64、ARMv7、ARMv5 交叉编译和原生 IPK 构建验证；当前是验证工作流，不会创建 Release 或上传正式 Release 资产。 |
| `LICENSE`、`COPYRIGHT.md`、`THIRD_PARTY_NOTICES.md`、`DISTRIBUTION-NOTICE-ADDENDUM.md` | 项目许可证、版权和第三方组件声明。 |

## 支持架构与包格式

9.9.9.2 的构建目标如下。实际安装必须同时满足设备 CPU、OpenWrt 包管理器及其声明的包架构；安装器不会因架构不匹配而强行安装。

| CPU 架构 | OpenWrt 包管理器 | 软件包格式 | 包架构 |
|---|---|---|---|
| x86_64 / amd64 | opkg | IPK | x86_64 |
| x86_64 / amd64 | apk-tools v3 | APKv3 | x86_64 |
| ARM64 / aarch64 | opkg | IPK | aarch64_generic |
| ARMv7 | opkg | IPK | arm_cortex-a15_neon-vfpv4 |
| ARMv5 | opkg | IPK | arm_xscale |

以下不在当前支持范围：ARMv6、Big-endian ARM、ARM APKv3、未知或不匹配的 opkg ABI，以及未经独立 SDK/ABI/设备验收的 ImmortalWrt、iStoreOS、LEDE、KWRT 等第三方固件。

**CI 构建通过不等于所有实体设备均已完成运行时验收。** ARM 目标已完成对应构建验证，但仍需按具体设备和固件完成安装、网络及长期运行验收。

## 一键安装 / 升级命令

### 9.9.9.2 正式 Release 发布后使用

在 OpenWrt 设备上以 root 用户执行。下列命令会从固定版本标签下载安装器，避免使用会随分支变化的 `main` 文件：

```sh
rm -f /tmp/openrung-install.sh
wget -O /tmp/openrung-install.sh \
  https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/openrung-universal-v9.9.9.2/install.sh
sh /tmp/openrung-install.sh
```

如果设备没有 wget，可使用 curl：

```sh
curl -fL --retry 3 \
  https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/openrung-universal-v9.9.9.2/install.sh \
  -o /tmp/openrung-install.sh \
  && sh /tmp/openrung-install.sh
```

**重要：** 以上 9.9.9.2 命令只有在创建 `openrung-universal-v9.9.9.2` 标签、更新标签内的 `install.sh`，并上传所有架构的软件包及 SHA256 清单后才能使用。目前仓库中的 `install.sh` 仍指向 9.9.9.1，不能用它声称完成 9.9.9.2 安装。不要把 9.9.9.1 的安装器与 9.9.9.2 软件包混用。

### 当前仍可用的 9.9.9.1 安装命令

9.9.9.1 正式版保持原样，原标签和 Release 资产不变：

```sh
rm -f /tmp/openrung-install.sh
wget -O /tmp/openrung-install.sh \
  https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/openrung-universal-v9.9.9.1/install.sh
sh /tmp/openrung-install.sh
```

## 安装器会执行什么

正式版安装器的预期流程：

1. 检查 root 权限及 OpenWrt 系统身份；拒绝普通 Debian、Ubuntu 和未知发行版。
2. 识别 CPU 架构以及唯一的原生包管理器（opkg 或 apk）。
3. 校验包管理器声明的架构 ABI，选择对应客户端和 LuCI 软件包。
4. 下载对应 SHA256 清单和两个软件包。
5. 对下载文件执行 SHA256 校验；校验失败立即停止。
6. 刷新包索引并安装本地已校验的软件包。
7. 启用并重启 OpenRung 服务。
8. 最长等待 30 秒，检查固定代理监听地址 `127.0.0.1:44025)；超时则输出服务状态和相关日志。

## 手动安装软件包

仅在已经从同一个正式 Release 下载了**匹配架构、匹配包管理器**的客户端包和 LuCI 包，并完成官方 SHA256 校验后使用。不要混用不同版本或不同 ABI 的包。

opkg / IPK：

```sh
opkg update
opkg install ./openrung-client_<版本及架构>.ipk
opkg install ./luci-app-openrung_<版本及架构>.ipk
uci set openrung.main.enabled='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

apk-tools v3 / APKv3（仅 x86_64）：

```sh
apk update
apk add --allow-untrusted ./openrung-client_<版本及架构>.apk
apk add --allow-untrusted ./luci-app-openrung_<版本及架构>.apk
uci set openrung.main.enabled='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

手动安装前请先核对 Release 中的 SHA256 清单。上面的占位文件名必须替换成 Release 中与设备架构完全匹配的实际文件名。

## 安装后检查

```sh
# 查看已安装的软件包
opkg list-installed | grep -i openrung
# apk 系统使用：
# apk info | grep -i openrung

# 服务状态和日志
/etc/init.d/openrung status
logread -e openrung | tail -n 80

# 检查 HTTP / SOCKS5 混合代理监听
ss -lnt 2>/dev/null | grep '127.0.0.1:44025' \
  || netstat -lnt 2>/dev/null | grep '127.0.0.1:44025'
```

预期代理监听地址为 `127.0.0.1:44025`。HTTP CONNECT 和 SOCKS5 共用该本地 mixed 端口。端口监听只代表本地服务启动，不代表远端 Broker、节点或真实代理访问一定成功；仍需进行真实网络测试。

## 配置说明

默认 UCI 配置文件：`/etc/config/openrung`。

| 配置项 | 默认值 | 说明 |
|---|---|---|
| `enabled` | `1` | 是否启用客户端服务。 |
| `mode` | `proxy` | 当前使用代理模式。 |
| `dns_primary` | `1.1.1.1` | 客户端独立 DNS 主服务器。 |
| `dns_secondary` | `8.8.8.8` | 客户端独立 DNS 备用服务器。 |
| `broker_domain` | `broker.openrung.org` | Broker 域名；LuCI 中修改域名时按页面的系统验证流程操作。 |

编辑配置后可执行：

```sh
uci show openrung
uci commit openrung
/etc/init.d/openrung restart
```

不要通过修改系统默认网关、DHCP、DNS、NAT 或防火墙来解决 OpenRung 客户端问题。

## LuCI 与设备识别码

安装 LuCI 包后，在 OpenWrt 管理界面进入 OpenRung 页面。页面用于查看运行状态、管理服务和配置 Broker 域名。

设备识别码文件位于：

```
/root/.config/openrung/client-id
```

LuCI 页面会显示本设备识别码。按照当前实现，**通过 LuCI“重启服务”按钮执行的手动身份重置流程**会调用：

```
/usr/libexec/openrung-identity-reset
```

该流程会备份旧身份、停止服务、生成新身份并等待 Broker 注册；如果重置失败且存在旧身份，会尝试回滚。普通系统启动、自动重连和系统触发的服务重启不会主动轮换身份。不要把身份文件当作普通缓存随意删除。

## 升级、重装与卸载

- **升级：** 正式发布后重新执行对应版本的一键安装命令。安装器会按设备架构选择软件包。
- **保留配置：** 客户端包将 `/etc/config/openrung` 声明为配置文件。升级时如包管理器提示配置冲突，先保留现有配置并检查新配置文件，不要直接覆盖。
- **重装：** 先备份配置，再安装同版本或更新版本的匹配软件包。
- **卸载：** 先停止服务，再使用设备当前包管理器卸载客户端和 LuCI 包；卸载前备份 `/etc/config/openrung`。不要手动删除不确定归属的系统网络文件。

opkg 卸载示例：

```sh
/etc/init.d/openrung stop
opkg remove luci-app-openrung
opkg remove openrung-client
```

apk 卸载示例：

```sh
/etc/init.d/openrung stop
apk del luci-app-openrung
apk del openrung-client
```

## 生产行为约束

- HTTP / SOCKS5 mixed 代理固定监听：`127.0.0.1:44025`。
- Socket mark 使用 `0x4f52`；设置失败必须 fail closed。
- OpenRung 自身连接应避免被 PassWall 再次代理，防止代理回环。
- 不擅自修改用户网关、DHCP、默认路由、DNS、NAT 或防火墙配置。
- 保留现有 LuCI 生产页面布局、Broker 域名编辑及其验证流程。
- 不把实验性功能或未经验收的功能混入正式生产版本。

## CI 与发布验证

- x86_64 工作流负责 Linux amd64 客户端构建、IPK/APKv3 打包及 OpenWrt 24.10.8 x86_64 IPK 安装/升级验证。
- ARM 工作流分别构建 ARM64、ARMv7、ARMv5 原生 IPK，并验证包内文件、版本和架构。
- Go 依赖许可证审计独立执行。
- Actions 上传的构建产物是有保留期限的 CI artifacts，不等同于 GitHub 正式 Release 附件。
- 发布前必须确认所有架构正式包、对应 SHA256 清单、安装器版本常量及文档版本一致。

## 常见排查命令

```sh
# 进程与服务
/etc/init.d/openrung status
ps w | grep '[o]penrung'

# 日志
logread -e openrung | tail -n 100

# 监听端口
ss -lntp 2>/dev/null | grep ':44025'

# 配置
uci show openrung
```

若端口未监听，先查看服务日志和包管理器安装结果。不要先删除配置、清空身份目录或修改系统网络规则。

## 相关链接

- [GitHub 仓库](https://github.com/mengxianbo/openwrt-openrung)
- [正式 Releases](https://github.com/mengxianbo/openwrt-openrung/releases)
- [问题反馈](https://github.com/mengxianbo/openwrt-openrung/issues)
- [OpenRung 上游项目](https://github.com/openrung/openrung)

许可证：GPL-3.0-or-later。
