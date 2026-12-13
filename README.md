# OpenRung

OpenRung OpenWrt 客户端与 LuCI 管理插件。

## 当前正式通用版本

**OpenRung Universal 9.9.9.1（正式 Release）**

- [Universal 9.9.9.1 正式 Release](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1)
- Release 标签：`openrung-universal-v9.9.9.1`
- 功能基线：OpenRung `1.2.7+766` 生产逻辑。
- 同一 Release 包含 x86_64、ARM64、ARMv7、ARMv5 的对应 IPK；x86_64 另外提供 APKv3。
- 不使用历史 `releases/latest` 自动猜测版本；安装器固定使用上述 Universal Release。

## 一键通用安装

在 OpenWrt 设备上使用 root 用户执行：

```sh
wget -O /tmp/openrung-install.sh \
  https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/0e34f645cd0bbc8e018ba6839b0e976301cfcb6f/install.sh \
  && sh /tmp/openrung-install.sh
```

也可以使用 curl：

```sh
curl -fsSL https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/0e34f645cd0bbc8e018ba6839b0e976301cfcb6f/install.sh \
  -o /tmp/openrung-install.sh && sh /tmp/openrung-install.sh
```

安装器会自动识别 CPU 架构、原生包管理器及包架构，从 Universal 9.9.9.1 Release 下载对应客户端和 LuCI 包，校验 SHA256 后再安装。不会把 IPK 与 APK 混装，也不会在未知或不匹配的架构上猜测安装。

### 支持的包组合

| 设备架构 | 包管理器 | 软件包格式 | 资产 |
|---|---|---|---|
| x86_64 / amd64 | opkg | IPK | 支持 |
| x86_64 / amd64 | apk-tools v3 | APKv3 | 支持 |
| ARM64 / aarch64 | opkg | IPK | 支持 |
| ARMv7 | opkg | IPK | 支持 |
| ARMv5 | opkg | IPK | 支持 |
| ARMv6、Big-endian ARM | — | — | 不支持 |
| ARM APKv3 | — | — | 暂不提供 |

安装器不按发行版名称或 DISTRIB_ID 拦截，可用于 OpenWrt 及其衍生/定制固件（例如 ImmortalWrt、iStoreOS、LEDE、KWRT、Kiddin' 等）；实际能否安装由 CPU 架构、原生包管理器声明的包架构及依赖解析决定。Release 资产存在或 CI 编译通过，不等于所有设备均已完成运行时验收。

## 安装前要求

1. OpenWrt 及其衍生/定制固件，使用 root 权限；安装器不检查发行版名称或 DISTRIB_ID。
2. 设备 CPU 与包管理器属于上表支持组合。
3. 有可用网络访问 GitHub Release，或按下文配置可用的 Cloudflare Worker HTTP(S) 反代入口。
4. 系统具有 `sha256sum`，以及 `wget`、`curl` 或 `uclient-fetch` 中至少一种下载工具。
5. 安装前确认设备有足够的可写空间；不要在空间不足或文件系统只读时升级。

## 安装器执行流程

1. 检查 root 权限、UCI 与原生包管理器环境；不检查发行版身份。
2. 识别 CPU 架构与原生包管理器。
3. 选择 Universal 9.9.9.1 中与架构、包格式匹配的客户端和 LuCI 包。
4. 下载该架构的官方 SHA256 清单及两个软件包。
5. 从官方清单提取对应文件的摘要并执行 `sha256sum -c`；校验失败立即停止。
6. 尝试刷新软件包索引，然后安装本地已校验的软件包。索引刷新失败会给出警告并继续尝试；若依赖无法满足，包管理器安装步骤仍会失败并明确报错。
7. 启用并重启 OpenRung 服务。
8. 最长等待 30 秒检查固定 SOCKS5 监听地址 `127.0.0.1:44025`；若仍未监听，输出服务状态及最近相关日志后报错。

注意：安装成功和本地端口监听成功，不等于远端节点一定连通；仍需从实际使用设备验证代理访问。

## 安装后检查

```sh
opkg list-installed | grep -i openrung
# apk 系统可使用：
# apk info | grep -i openrung

/etc/init.d/openrung status
logread -e openrung | tail -n 80

# 检查 SOCKS5 TCP 监听
ss -lnt 2>/dev/null | grep '127.0.0.1:44025' \
  || netstat -lnt 2>/dev/null | grep '127.0.0.1:44025'
```

预期应看到客户端和 LuCI 软件包版本为 `9.9.9.1-r1`（ARM 包名按架构命名），服务处于运行状态，并监听 `127.0.0.1:44025`。如果服务未运行，先查看 `logread`，不要通过删除原配置来尝试修复。

## 升级、重装与卸载

- **升级：** 再次执行同一条一键安装命令。安装器会按当前设备架构重新选择 9.9.9.1 对应包。
- **配置：** 安装器启用服务，不应要求用户清空 `/etc/config/openrung`。升级时如包管理器提示配置文件冲突，请保留现有配置并检查生成的 opkg/apk 新配置文件，不要直接覆盖。
- **卸载：** 请先在 LuCI 或命令行停止服务，再使用设备当前包管理器卸载对应的 `openrung-client` 与 `luci-app-openrung`。卸载前备份配置；不要手动删除不确定归属的系统网络文件。

## Cloudflare Worker 官方域名反代与优选 IP

本节说明的是**可选的 HTTP(S) 反向代理接入方式**，不是安装器必需组件，也不会自动替用户创建 Worker、修改 DNS 或更改 OpenRung 节点配置。

### 工作方式

```text
OpenRung / 支持 HTTP(S) 代理的客户端
          |
          | HTTPS：请求 Worker 自定义域名
          | DNS 可按需使用 Cloudflare 优选 IP
          v
Cloudflare 边缘网络 / Worker
          |
          | Worker 按固定上游主机名发起 HTTPS 请求
          | TLS 校验针对官方上游主机名
          v
官方源站域名
```

- **上游主机名：** Worker 固定转发到官方服务域名，保持官方源站 Host 和 TLS SNI 语义；不要把官方源站域名改成一个未经验证的 IP。
- **反代入口：** 将 Worker 绑定到自己控制的域名，例如 `proxy.example.com`。使用 Cloudflare 管理的 Worker Custom Domain 或 Route，并确保域名 DNS 记录按 Cloudflare 要求配置。
- **优选 IP：** 如果你的目的，是让客户端连接 Worker 入口时使用自己测试出的 Cloudflare 边缘优选 IP，应在客户端侧对 Worker 入口域名做受控 DNS 解析/映射，同时保留 URL 主机名、HTTPS 证书校验和 TLS SNI 为 Worker 域名。不要把优选 IP 直接写成 HTTPS URL 的主机名。
- **源站 IP 与边缘 IP 不同：** 客户端优选的是 Cloudflare 边缘入口 IP；Worker 到官方源站的连接由 Cloudflare Worker 运行环境建立。普通 Worker `fetch()` 并不等于允许用户任意指定官方源站的 TCP 连接 IP。若你想优选的是**官方源站 IP**，需要另行设计并验证受支持的源站解析/路由方式，不能把边缘优选 IP 与源站 IP 混为一谈。

### 创建 Worker 的基本步骤

1. 在 Cloudflare Dashboard 创建 Worker。
2. 在 Worker 的设置中配置固定上游主机名变量（例如 `ORIGIN_HOST`），值填写官方服务的主机名，不带协议、路径或端口。
3. 在 Worker 代码中只允许转发到该固定上游；不要把用户传入的任意 URL 直接交给 `fetch()`，否则会形成开放代理并带来 SSRF 风险。
4. 为 Worker 绑定自己控制的自定义域名，并确认 HTTPS 正常。
5. 先用普通 HTTP(S) 请求验证状态码、响应内容、重定向、请求方法及必要请求头，再逐步切换客户端入口。
6. 通过 Cloudflare 优选 IP 测试工具选出可用边缘 IP 后，在客户端 DNS 层为 Worker 域名设置优选解析；保留 Worker 域名作为访问主机名/SNI。优选结果应定期复测，失效时恢复正常 DNS 解析。

### Worker 适用范围与重要限制

- 普通 Worker `fetch()` 适合 HTTP(S) 请求反代。
- WebSocket 需要单独实现并验证 Upgrade/双向转发；不能因为普通 HTTP 反代成功，就认为 WebSocket 已经可用。
- Cloudflare Worker 不是任意 TCP/UDP 转发器。不能仅凭此方案宣称 VLESS 原始 TCP、UDP/XUDP、SO_MARK 或 OpenRung 的 SOCKS5 出站已被 Worker 接管。
- Worker 反代是否可用，取决于官方上游服务是否允许该请求方式、路径、Host、TLS 及 Cloudflare 网络访问；不要绕过上游鉴权或证书校验。
- 不要将管理接口、密钥、令牌或私人配置写入公开 Worker 源码。必要时使用 Worker Secrets，并限制访问来源/路径。
- 本 README 的 Worker 说明是网络接入部署指南，不代表 Universal 9.9.9.1 已内置 Worker 客户端或自动切换逻辑。

### 故障排查

- **Worker 返回 404/403：** 检查 Worker 路由、自定义域名、上游路径及上游访问策略。
- **502/连接失败：** 检查 `ORIGIN_HOST`、上游 TLS 证书、源站可达性和 Worker 日志。
- **证书或主机名错误：** 确认客户端访问的是 Worker 自定义域名，Worker 转发目标是官方上游主机名；不要用裸 IP 替代 HTTPS URL 主机名。
- **优选 IP 失效：** 暂时恢复 Worker 域名的正常 DNS 解析，再重新测试边缘 IP。优选 IP 会随网络和时间变化，不保证永久可用。
- **代理协议无法连接：** 先确认目标流量是否为 HTTP(S)/已实现的 WebSocket。普通 Worker HTTP 反代不能替代原始 TCP/UDP 代理。

## 不可变的生产行为

- SOCKS5 固定监听：`127.0.0.1:44025`。
- IPv4 / IPv6 双栈（具体可用性取决于网络环境）。
- SO_MARK 固定为 `0x4f52`，设置失败必须 fail closed。
- OpenRung 自身连接绕过 PassWall，避免代理回环。
- 不修改用户网关、DHCP、防火墙、NAT、默认路由和 DNS 行为。
- 不改 LuCI 页面布局，不增加 Logo，不合并实验性加密 DNS UI。

## 版本与验收边界

Universal 9.9.9.1 是本仓库当前指定的通用安装 Release。资产构建、SHA256 校验与设备运行时验收是不同层次：某个架构有 Release 包，不代表所有该架构设备、第三方固件或所有网络环境都已通过完整测试。请以 [Release 资产](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1) 和兼容清单为准。

许可证：GPL-3.0-or-later。
