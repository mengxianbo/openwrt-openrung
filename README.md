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

## Cloudflare Worker 官方 Broker 反向代理与优选 IP

仓库已同步提供 Worker 反代源码：[cloudflare-worker/openrung-broker-proxy.js](cloudflare-worker/openrung-broker-proxy.js)。

### 固定上游反代代码

Worker 将客户端请求固定转发到官方 Broker 主机 `broker.openrung.org`，不接受客户端传入的任意上游主机名。原始请求路径、查询参数、方法、请求头、请求正文和 WebSocket Upgrade 请求属性通过 `Request` 传递；上游使用 HTTPS。

```javascript
const UPSTREAM_HOST = "broker.openrung.org";

export default {
  async fetch(request, env, ctx) {
    try {
      // 获取客户端原始请求地址
      const incomingUrl = new URL(request.url);

      // 构造官方 Broker 上游地址
      const upstreamUrl = new URL(incomingUrl);

      upstreamUrl.protocol = "https:";
      upstreamUrl.hostname = UPSTREAM_HOST;
      upstreamUrl.port = "";

      // 保留原始路径、查询参数、请求方法、
      // 请求头、请求正文及 WebSocket 请求属性
      const upstreamRequest = new Request(
        upstreamUrl.toString(),
        request
      );

      // 转发到官方 Broker
      const response = await fetch(upstreamRequest);

      // 原样返回上游响应
      return response;

    } catch (error) {
      return new Response(
        "OpenRung Reverse Proxy Error: " + error.message,
        {
          status: 502,
          headers: {
            "Content-Type": "text/plain; charset=utf-8",
            "Cache-Control": "no-store"
          }
        }
      );
    }
  }
};
```

### 部署步骤

1. 在 Cloudflare Dashboard 创建 Worker。
2. 将上面的完整代码部署到 Worker；也可以直接使用仓库中的源码文件。
3. 为 Worker 绑定自己控制的自定义域名，并确认 HTTPS 访问正常。
4. 客户端使用该 Worker 自定义域名作为反代入口；路径和查询参数会原样传给官方 Broker。
5. 先验证普通 HTTPS 请求，再验证实际 Broker 请求和 WebSocket 双向连接。只有实际握手及业务请求成功，才算反代可用。

### Cloudflare 优选 IP

- 优选 IP 应用于客户端连接 Worker 自定义域名时使用的 Cloudflare 边缘 IP。
- 即使客户端通过优选 IP 建立连接，URL 主机名仍应保持 Worker 自定义域名，以便 HTTPS 证书校验和 TLS SNI 正确。
- Worker 到官方 Broker 的连接仍由 Cloudflare Worker 运行环境发起，目标固定为 `broker.openrung.org`；客户端侧的边缘优选 IP 不会改变官方源站解析。
- 优选 IP 可能随网络和时间变化，失效时恢复正常 DNS 解析并重新测试。

### 适用范围与限制

- 此 Worker 是固定官方 Broker 主机的 HTTP(S) 反向代理，不是通用任意 URL 代理。
- 代码通过 `fetch()` 转发请求；WebSocket 是否能正常工作仍需在 Cloudflare Worker 实际部署后验证 Upgrade 握手和双向数据。
- Worker 不能因此被视为任意 TCP/UDP 转发器，也不能据此宣称 VLESS 原始 TCP、UDP/XUDP、SO_MARK 或 OpenRung SOCKS5 出站已由 Worker 接管。
- 此 Worker 仅提供 Broker 请求入口，不会自动修改 OpenRung 客户端配置，也不会更改网关、DHCP、防火墙、NAT 或 DNS。
- 反代是否可用取决于官方 Broker 对请求路径、鉴权、请求方法及 Cloudflare 网络访问的支持情况。
- 502 表示 Worker 转发过程发生异常；请同时检查 Worker 日志和官方 Broker 可达性。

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
