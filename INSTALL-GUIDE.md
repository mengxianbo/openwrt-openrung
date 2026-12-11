# OpenRung Universal 9.9.9 安装指南（开发阶段）

**当前尚未发布 Universal Release，不要执行安装命令。** 当前分支只提供 CI 构建产物和自动化检查；安装器固定读取 openrung-universal-v9.9.9 Release。该 Release 尚未创建，Actions Artifact 也不是正式安装源。

## 正式发布后的一键安装 / 升级命令

只有在 openrung-universal-v9.9.9 正式 Release 创建、IPK/APKv3 软件包及 SHA256 清单全部上传，并且目标环境通过虚拟机与实体机验收后，才使用：

```sh
rm -f /tmp/openrung-universal-install.sh && wget -O /tmp/openrung-universal-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/openrung-universal-v9.9.9/install.sh && sh /tmp/openrung-universal-install.sh
```

同一命令用于首次安装和升级。安装器会自动识别官方 OpenWrt x86/64、x86_64 CPU、opkg/IPK 或 APKv3，并核对包管理器架构、SHA256 和服务启动结果；不支持或无法确认时停止，不会猜测安装。

## 当前开发范围

- 官方 OpenWrt x86/64，CPU x86_64/amd64。
- opkg 系统使用原生 IPK；apk-tools v3 系统使用原生 APKv3；两种格式不可互换。
- 不设置固定 OpenWrt 小版本白名单，但每个新版本仍须通过 ABI、依赖及 VM/实体机运行验收。
- 不包括 Debian、Ubuntu、generic Linux、ARM/ARM64/ARMv7。
- ImmortalWrt、iStoreOS、LEDE、KWRT 等第三方固件暂不自动放行。

## 安装后检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -80
```

本地 127.0.0.1:44025 监听不代表远端节点已连通，还必须执行真实 SOCKS5 代理请求、IPv4/IPv6、TCP/UDP SO_MARK 和 PassWall 回环回归。
