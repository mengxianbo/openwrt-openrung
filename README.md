# OpenRung（OpenWrt 24.10.3 x86_64）

OpenRung 是面向 OpenWrt 的网络连接客户端与 LuCI 管理界面。本仓库是独立项目，当前只维护一个正式目标：**官方 OpenWrt 24.10.3 r28872-daca7c049b、x86_64/amd64、opkg/IPK**。

## 一键安装

以 root 登录目标设备，直接执行这一条命令：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && sh /tmp/openrung-install.sh
```

每次执行都会先删除本机旧安装脚本，再从仓库 main 分支重新下载当前版本的安装脚本，避免重复执行之前缓存的旧脚本。安装器自动检测系统与架构，从 GitHub 获取最新正式 Release，下载客户端和 LuCI 两个 IPK，校验 SHA256 后安装并启动服务。无需手动下载 IPK、填写版本号或解压文件。

如果安装器报告可选软件源（例如 kenzo、small）更新失败，但核心官方源更新成功，会提示警告并继续；核心官方源更新失败时则停止安装。

## 唯一支持范围

| 项目 | 目标 |
|---|---|
| 固件 | OpenWrt 24.10.3 r28872-daca7c049b |
| LuCI | openwrt-24.10，25.250.61039~923f8d9 |
| CPU | x86_64 / amd64 |
| 包管理器 | opkg |
| 包格式 | IPK |
| 客户端包架构 | x86_64 |
| LuCI 包架构 | all（架构无关） |
| SOCKS5 | 固定 127.0.0.1:44025 |

主路由、旁路由、PVE LXC、x86_64 实体机共用同一组 IPK，不按部署角色拆包。ARM/ARM64/ARMv7、APK、其他 OpenWrt 版本以及 ImmortalWrt、iStoreOS、LEDE、KWRT、X-WRT 均不在当前支持范围。

## 固定网络边界

- SOCKS5 固定监听 `127.0.0.1:44025`，LuCI 不提供端口修改。VLESS TCP 与 UDP Socket 使用 `SO_MARK=0x4f52`（十进制 20306），与本机策略路由标记保持一致。
- DNS 服务器配置由服务环境变量传递给客户端。
- Linux VLESS TCP 与 UDP 打洞 Socket 必须实际设置 `SO_MARK=0x4f52`。
- `SO_MARK` 设置失败时拒绝未保护连接（Fail Closed）。
- 安装后仅在检测到 PassWall 时，由独立守护进程向 `inet passwall` 的 `PSW_OUTPUT_MANGLE` 和 `PSW_OUTPUT_NAT` 链添加 `meta mark 0x4f52 return`，防止 OpenRung 的 VLESS 连接被 PassWall 二次代理；守护进程会在 PassWall 重建链后自动补回。它不修改网关、DHCP、NAT 或策略路由，也不停止 PassWall。卸载 OpenRung 时只清理由 OpenRung 自己添加且带专属 comment 的规则；单独停止服务时保留该 bypass 规则，不影响其他流量。

## PassWall 兼容与自动恢复

检测到 PassWall 的 `inet passwall` 表和 OUTPUT 链时，OpenRung 会自动插入 `meta mark 0x4f52 return`。守护进程每秒检查一次，因此 PassWall 重启/防火墙重载清空并重建链后，通常在 1 秒内补回。未安装 PassWall 时不创建规则、不影响 OpenRung。该机制不改写 PassWall 文件，也不修改现有 `ip rule`/路由表；设备必须已有与 `fwmark 0x4f52` 对应的直连策略路由。

检查守护进程与规则：

```sh
ubus call service list '{"name":"openrung"}'
logread -e openrung-passwall-guard | tail -30
nft list chain inet passwall PSW_OUTPUT_MANGLE
nft list chain inet passwall PSW_OUTPUT_NAT
```

## 安装后检查

```sh
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -80
```

端口监听只证明本地服务已监听，不代表远端节点已经连通；还需要使用 SOCKS5 做实际网络访问测试。

## LuCI 手动重新连接与节点选择

LuCI「服务 → OpenRung」新增连接控制：

- **按当前选择重新连接**：重启 OpenRung 连接进程，保留当前节点筛选条件；本地 SOCKS5 仍固定为 `127.0.0.1:44025`。
- **自动选择并重新连接**：清除节点 ID、标签、国家/地区筛选，重新获取候选节点并按上游评分自动选择。
- **指定节点 ID**：填写上游 relay 的完整 ID，精确指定节点。
- **指定节点标签**：按上游 relay label 筛选。
- **指定国家/地区**：填写两位 ISO 国家代码，例如 `us`、`jp`、`sg`。三个筛选条件互斥。

指定筛选条件后，点击「按当前选择重新连接」生效。清空筛选条件后会恢复自动选线。自动重新选线不保证公网出口 IP 一定变化；是否得到不同出口 IP 取决于上游实际分配的 relay 和出口网络。当前上游 headless CLI 暴露的是 relay ID、label、country 筛选参数，没有提供可供 LuCI 调用的结构化实时节点目录接口，因此本版本采用 ID/标签/国家代码指定，不伪造节点下拉列表。

重连只重启 OpenRung 自身连接进程，不停止 PassWall、不修改 `SO_MARK=0x4f52`、策略路由、DNS 或固定 SOCKS5 监听地址。

## 升级

再次执行上面同一条一键安装命令。安装器自动选择最新正式 Release，校验后通过 opkg 原位升级，保留 `/etc/config/openrung`。

## 卸载

```sh
/etc/init.d/openrung stop
/etc/init.d/openrung disable
opkg remove luci-app-openrung openrung-client
```

默认保留 `/etc/config/openrung`。确认不再需要配置后再手动删除。

## 构建与验收

唯一构建入口：[`Build OpenRung OpenWrt IPK`](.github/workflows/build.yml)。CI 固定下载官方 24.10.3 x86/64 rootfs 并校验 SHA256，再执行 Go 测试、实际 TCP/UDP Socket 标记测试、IPK 校验、安装和原位升级测试。

CI 通过不等于已经在主路由、旁路由、PVE LXC 和实体机逐台完成真实网络验收。发布正式版本前应使用成功的构建 Run 手动执行 [`Publish OpenWrt 24.10.3 x86_64 IPK Release`](.github/workflows/publish-x86_64-release.yml)。

## 许可证

GPL-3.0-or-later。第三方依赖和版权信息见仓库内许可证与 NOTICE 文件。
