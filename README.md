# OpenRung Universal 9.9.9.1

**当前默认安装版本：OpenRung Universal 9.9.9.1**  
**默认安装仓库：** `mengxianbo/openwrt-openrung`（`main` 分支）  
**正式 Release：** https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1

本仓库 `main/install.sh` 是默认在线安装入口，固定获取上述 9.9.9.1 正式 Release。旧版 `openrung-universal-v9.9.9` 保留，不会被安装器自动回退或覆盖。

## 一、一键安装 / 升级

在 OpenWrt 设备 SSH 中以 root 执行：

```sh
rm -f /tmp/openrung-install.sh && \
wget -O /tmp/openrung-install.sh \
https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && \
sh /tmp/openrung-install.sh
```

同一命令用于首次安装和升级。安装器会识别 CPU 架构与原生包管理器，下载 9.9.9.1 对应软件包及 SHA256 清单，校验通过后才安装；检测到不支持或不匹配的环境会停止。

## 二、已构建的软件包范围

| 设备架构 / OpenWrt 包 ABI | 包管理器 | 格式 | 当前构建状态 |
|---|---|---|---|
| x86_64 | opkg | IPK | 正式 Release 资产 |
| x86_64 | apk-tools v3 | APKv3 | 正式 Release 资产 |
| ARM64 / aarch64_generic | opkg | IPK | CI 构建成功 |
| ARMv7 / arm_cortex-a15_neon-vfpv4 | opkg | IPK | CI 构建成功 |
| ARMv5 / arm_xscale | opkg | IPK | CI 构建成功 |

**暂不支持：** ARMv6、大端 ARM、ARM APKv3、未知或不匹配的 opkg ABI、Debian、Ubuntu，以及未单独构建和验收的第三方固件发行版。不能仅凭 CPU 名称推断兼容；必须同时匹配 OpenWrt 包管理器和软件包 ABI。

## 三、验收状态（请勿混淆）

- x86_64 的 IPK/APKv3 资产来自已发布的 9.9.9 系列构建，并被 9.9.9.1 统一发布流程复用。
- ARM64、ARMv7、ARMv5 的 IPK 构建及安装器契约检查已通过 GitHub Actions。
- CI 构建成功不等于设备运行验收成功。ARM 各目标仍需真实设备安装、升级、卸载、重装和网络运行验收。
- 新安装器在用户设备上的完整验收也不能由软件包构建结果代替。未经独立验收的固件版本/设备组合不应宣传为已支持。

## 四、安装后检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

本地 SOCKS5 监听地址固定为 `127.0.0.1:44025`。端口监听只证明本地服务正在监听，不代表远端节点或实际代理请求可用；还需进行真实网络访问测试。

## 五、生产网络行为约束

- SOCKS5 固定为 `127.0.0.1:44025`。
- SO_MARK 固定为 `0x4f52`；设置失败必须 fail-closed。
- OpenRung 自身连接绕过 PassWall，防止代理回环。
- 保留 IPv4/IPv6 及既有 DNS 处理行为。
- 不擅自修改用户网关、DHCP、防火墙、NAT、默认路由或代理隔离逻辑。
- 本次默认安装仓库切换不包含 UI 改版；UI 改版仍在独立分支开发。

## 六、下载与校验

[打开 9.9.9.1 正式 Release](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1)

安装器按目标自动选择对应清单：
- x86_64 IPK：`IPK-SHA256SUMS-x86_64`
- x86_64 APKv3：`APK-SHA256SUMS-x86_64`
- ARM：对应 ABI 的 `SHA256SUMS-<package-arch>`

校验失败、下载失败或包管理器报告 ABI/依赖不匹配时必须停止，不要强制绕过校验或架构检查。

## English

The default installation source is this repository's `main/install.sh`, pinned to the **OpenRung Universal 9.9.9.1** release. Run the same one-line installer on supported OpenWrt targets:

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && sh /tmp/openrung-install.sh
```

The installer selects the matching package by CPU architecture, native package manager and OpenWrt package ABI, then verifies SHA-256 before installation. Built targets are x86_64 (IPK/APKv3), ARM64, ARMv7 and ARMv5 (IPK only). ARM runtime acceptance is still pending; CI build success must not be interpreted as device-level acceptance. Debian and Ubuntu are not supported.

License: GPL-3.0-or-later.
