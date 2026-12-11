# OpenRung Universal 5.6.5：OpenWrt 24.10.8 x86_64 安装说明

本说明对应已发布的 [OpenRung Universal 5.6.5 Release](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5)。

## 1. 默认安装仓库

- GitHub 仓库：`mengxianbo/openwrt-openrung`
- 默认分支：`main`
- 默认安装版本：`openrung-universal-v5.6.5`
- 默认安装入口：仓库根目录 `install.sh`
- Release 资产：客户端 IPK、LuCI IPK、`SHA256SUMS`

安装器固定使用 5.6.5 正式 Release，不会误取仓库中其他历史 Release。今后发布新版本时，需要同步更新安装器中的版本标签和资产文件名。

## 2. 适配条件

必须同时满足：

| 项目 | 要求 |
|---|---|
| 发行版 | 官方 OpenWrt |
| 固件版本 | 24.10.8 |
| CPU 架构 | x86_64 / amd64 |
| 包管理器 | opkg |
| 包格式 | IPK |
| opkg 架构 | 声明 x86_64 |
| 权限 | root |

主路由、旁路由、PVE LXC、x86_64 实体机只要满足上述条件，使用同一组 IPK。不支持 ARM、ARM64、ARMv7、OpenWrt 其他版本、APK、ImmortalWrt、iStoreOS、LEDE、KWRT、X-WRT。

安装前可执行：

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
command -v opkg
```

## 3. 一键安装与升级

SSH 登录设备，以 root 执行：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && sh /tmp/openrung-install.sh
```

安装器会：
1. 检查官方 OpenWrt 24.10.8、x86_64、opkg 和包架构。
2. 从 GitHub 查询指定的 `openrung-universal-v5.6.5` Release。
3. 下载两个准确版本的 IPK 和 `SHA256SUMS`。
4. 完整执行 SHA-256 校验。
5. 更新系统软件包索引并安装客户端与 LuCI 插件。
6. 启用并重启服务，检查本机 SOCKS5 监听。

若系统条件不符、下载失败或校验失败，安装器会停止。不要使用强制架构或强制依赖参数绕过检查。

## 4. Release 文件

- `openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk`
- `luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk`
- `SHA256SUMS`

正式下载页：https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5

## 5. 固定代理与网络行为

- SOCKS5：`127.0.0.1:44025`。
- SO_MARK：`0x4f52`（十进制 20306）。
- OpenRung 出站连接绕过 PassWall，防止代理回环。
- SO_MARK 设置失败时 fail-closed。
- 保留既有独立 DNS 处理逻辑。
- 不主动修改用户网关、DHCP、NAT、默认路由或系统网络拓扑。

## 6. 启动和验证

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

端口监听只代表本地 SOCKS5 服务监听成功，不代表远端节点一定可用；仍需进行实际代理访问测试。

## 7. 升级、卸载

升级：再次执行第 3 节一键安装命令。安装前建议备份配置：

```sh
[ -f /etc/config/openrung ] && cp -a /etc/config/openrung /root/openrung.config.backup
```

卸载：

```sh
[ -f /etc/config/openrung ] && cp -a /etc/config/openrung /root/openrung.config.backup
/etc/init.d/openrung stop
/etc/init.d/openrung disable
opkg remove luci-app-openrung openrung-client
```

卸载前不要清空整套防火墙规则；只保留或删除配置备份由管理员决定。

## 8. 验收边界

本次正式包由官方 OpenWrt 24.10.8 x86_64 SDK 构建，CI 检查客户端版本 `5.6.5-r1 / x86_64`、LuCI 版本 `5.6.5-r1 / all` 和 SHA-256。用户已确认此前 24.10.8 基线设备验收成功；这不等于所有主路由、旁路由、PVE LXC 和实体机组合都分别完成实机测试。
