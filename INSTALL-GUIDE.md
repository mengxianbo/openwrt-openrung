# OpenRung Universal 9.9.9.1 安装与升级指南

## 默认安装源

- GitHub 仓库：`mengxianbo/openwrt-openrung`
- 默认分支：`main`
- 默认安装脚本：https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh
- 固定正式版本：`openrung-universal-v9.9.9.1`
- 正式发布页：https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1

## 一键安装 / 升级

SSH 登录 OpenWrt，以 root 执行：

```sh
rm -f /tmp/openrung-install.sh && \
wget -O /tmp/openrung-install.sh \
https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && \
sh /tmp/openrung-install.sh
```

首次安装和后续升级均使用此命令。不要从 Actions 临时构建产物安装，也不要手动混用其他架构的软件包。

## 安装器自动识别

| 设备 | 包管理器 | 包格式 / ABI |
|---|---|---|
| x86_64 / amd64 | opkg | IPK / x86_64 |
| x86_64 / amd64 | apk-tools v3 | APKv3 / x86_64 |
| ARM64 | opkg | IPK / aarch64_generic |
| ARMv7 | opkg | IPK / arm_cortex-a15_neon-vfpv4 |
| ARMv5 | opkg | IPK / arm_xscale |

ARMv6、大端 ARM、ARM APKv3、未知 ABI、Debian、Ubuntu 均不在支持范围。检测到包管理器、架构或 ABI 不匹配时，安装器应停止，不会强制安装。

## 安装后检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

SOCKS5 固定监听 `127.0.0.1:44025`。本地监听不等于远端节点连通；还需实际代理请求验证。

## 生产行为约束

- SO_MARK 固定 `0x4f52`，设置失败 fail-closed。
- OpenRung 出站连接绕过 PassWall，防止代理回环。
- 保留 IPv4/IPv6 与现有 DNS 处理逻辑。
- 不擅自修改网关、DHCP、防火墙、NAT、默认路由或代理隔离。

## 当前验收边界

ARM64、ARMv7、ARMv5 的 CI 软件包构建及安装器契约检查通过，但设备级运行验收仍待完成。x86_64 的 IPK/APKv3 是 9.9.9.1 Release 中的正式资产；也不能把 CI 检查等同于每一种固件版本、实体机或虚拟化环境的完整验收。

旧版 9.9.9 Release 保留不动。此安装器固定使用 9.9.9.1，不会自动回退到旧版。
