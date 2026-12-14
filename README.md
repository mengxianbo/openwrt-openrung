# OpenRung Universal

OpenRung 是面向 OpenWrt 的客户端与 LuCI 管理插件。仓库同时包含客户端打包、LuCI 页面、架构构建脚本、统一安装器、兼容性测试和发布工作流。

> **当前正式版本：OpenRung Universal 9.9.9.3**  
> Release：[`openrung-universal-v9.9.9.3`](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.3)  
> 9.9.9.3 已正式发布，包含 x86_64（opkg/IPK、apk/APKv3）及 ARM64、ARMv7、ARMv5（opkg/IPK）。9.9.9.1 的正式标签和 Release 资产保持不变。

## 支持架构与包格式

9.9.9.3 的构建目标如下。实际安装必须同时满足设备 CPU、OpenWrt 包管理器及其声明的包架构；安装器不会因架构不匹配而强行安装。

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

当前正式版为 **9.9.9.3**。仓库现为私有仓库，安装必须先使用辅助账号 `jianxianapp` 的 classic PAT 读取私有安装器并申请设备授权。GitHub Fine-grained PAT 目前不支持访问由其他个人账号拥有、且令牌创建者只是协作者的仓库。请严格按照 [INSTALL-GUIDE.md](INSTALL-GUIDE.md) 的完整步骤操作，不再使用旧的公开 Raw URL、wget 或 curl 一行命令。

classic PAT 需要 `repo` scope；该 scope 权限较宽，覆盖辅助账号可访问的私有仓库，不能限制为单一仓库。建议辅助账号不要拥有或访问其他私有仓库，并设置较短有效期。设备授权请求由辅助账号发起，主账号在 GitHub 手机客户端评论 `APPROVE` 或 `REJECT`。每次授权 10 分钟有效、一次性消费，并使用设备本地 Ed25519 私钥绑定设备。拒绝、超时、验签失败或 GitHub 不可用时，安装器会停止。

设备需要预先具备 `curl`、支持 Ed25519 的 `openssl`、`jsonfilter`、`sha256sum` 和 `base64`。OpenWrt 24.10 / opkg 可执行：

```sh
opkg update
opkg install curl openssl-util jsonfilter
```

安装器在授权通过后，才会从固定正式标签 `openrung-universal-v9.9.9.3` 下载匹配架构的客户端、LuCI 软件包和 SHA256 清单；通过校验后继续原有安装步骤。
 
## 安装器会执行什么

正式版安装器的预期流程：

1. 检查 root 权限及 OpenWrt 系统身份；拒绝普通 Debian、Ubuntu 和未知发行版。
2. 识别 CPU 架构以及唯一的原生包管理器（opkg 或 apk）。
3. 校验包管理器声明的架构 ABI，选择对应客户端和 LuCI 软件包。
4. 下载对应 SHA256 清单和两个软件包。
5. 对下载文件执行 SHA256 校验；校验失败立即停止。
6. 刷新包索引并安装本地已校验的软件包。
7. 启用并重启 OpenRung 服务。
8. 最长等待 30 秒，检查固定代理监听地址 `127.0.0.1:44025`；超时则输出服务状态和相关日志。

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

## 官方 Broker 域名反向代理

OpenRung 默认使用官方 Broker 域名 `broker.openrung.org`。如果设备所在网络无法直接访问官方域名，或希望通过自己控制的域名接入，可以使用 Cloudflare Workers 建立反向代理。客户端填写你绑定到 Worker 的自定义域名后，Worker 会将请求转发到官方 Broker：`https://broker.openrung.org`。

### 配置步骤

1. 在 Cloudflare 中添加并启用你自己的域名，确保该域名由 Cloudflare DNS 管理。
2. 创建一个 Cloudflare Worker，将下面的代码完整粘贴到 Worker 编辑器并部署。
3. 在 Worker 的 **Settings / Domains & Routes** 中，为 Worker 绑定自定义域名（或配置指向该 Worker 的路由）。确保访问自定义域名时实际命中这个 Worker。
4. 使用 HTTPS 访问自定义域名，确认 Worker 已部署并可正常响应。
5. 打开 OpenWrt 的 OpenRung LuCI 页面，将 Broker 域名改为你的自定义域名（只填写域名，不要添加协议头或路径），按页面要求完成系统验证，然后保存并重启服务。
6. 查看 OpenRung 服务日志，并进行实际代理连接测试。仅能访问 Worker 域名或收到 HTTP 响应，不代表 Broker 注册和代理链路已经全部正常。

**注意事项：**

- 下方代码将所有收到的请求转发至官方上游 `broker.openrung.org`，保留原始路径、查询参数、请求方法、请求头和请求正文，并将上游响应原样返回。
- 请将自定义域名直接绑定到该 Worker。不要把 Worker 的上游目标改成自定义域名，否则可能形成反向代理回环。
- 自定义域名必须能通过 HTTPS 访问；DNS 记录及 Cloudflare Worker 路由应正确生效。
- 请勿在 Worker 前配置会缓存 Broker 响应、篡改请求路径或拦截 WebSocket/升级请求的规则。若实际连接失败，请同时检查 Worker 日志、Cloudflare 路由和 Broker 服务日志。
- 此方案只提供到官方 Broker 的反向代理入口，不会改变 OpenRung 的本地代理端口、设备识别码或节点配置，也不代表可以绕过上游服务端的访问策略。

### Cloudflare Workers 反向代理代码

将以下代码粘贴到 Cloudflare Worker：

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

- 正式 Release：[`OpenRung Universal 9.9.9.2`](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.3)。
- x86_64：opkg/IPK 与 apk-tools v3/APKv3。
- ARM64、ARMv7、ARMv5：原生 opkg/IPK。
- Release 附件包含对应软件包及 SHA256 清单；安装器下载后先校验再安装。
- CI 构建和安装/升级测试通过不等于所有实体设备均已完成长期运行验收。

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

---

## 赞赏支持

如果 OpenRung 对你有所帮助，欢迎赞赏支持项目持续维护。

![赞赏二维码](https://github.com/mengxianbo/openwrt-openrung/blob/main/zanshang.jpg?raw=true)
