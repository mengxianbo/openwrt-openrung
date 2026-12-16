# OpenRung Universal

OpenRung 是面向 OpenWrt 的客户端与 LuCI 管理插件。仓库同时包含客户端打包、LuCI 页面、架构构建脚本、统一安装器、兼容性测试和发布工作流。

> **当前正式版本：OpenRung Universal 9.9.9.5（通用架构版）**  
> Release：[`openrung-universal-v9.9.9.5`](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.5)  
> 通用目标：x86_64（opkg/IPK、apk-tools v3/APKv3）、ARM64、ARMv7、ARMv5（opkg/IPK）。所有目标共用同一套安装器；按设备架构、包管理器和 ABI 自动选择软件包。9.9.9.4 的既有 Release、Tag 和附件保持不变。

## 当前正式版支持范围

| 设备架构 | OpenWrt 包管理器 | 软件包格式 | 对应包架构 / 目标 |
|---|---|---|---|
| x86_64 / amd64 | opkg（24.10.x） | IPK | x86_64 |
| x86_64 / amd64 | apk-tools v3（25.12.x） | APKv3 | x86_64 |
| ARM64 / aarch64 | opkg | IPK | aarch64_generic |
| ARMv7 | opkg | IPK | arm_cortex-a15_neon-vfpv4 |
| ARMv5 | opkg | IPK | arm_xscale |

不支持 ARMv6、Big-endian ARM、ARM APKv3，以及未知或不匹配的包 ABI。第三方固件（ImmortalWrt、iStoreOS、LEDE、KWRT 等）未经独立 SDK/ABI/设备验收，不在承诺范围内。

9.9.9.5 的统一安装器固定从本版本 Release 下载，不会跟随 `releases/latest` 漂移。它会先识别 CPU 架构和唯一的原生包管理器，再核对 opkg/APK 架构 ABI、选择客户端与 LuCI 包、下载 SHA256 清单并校验。校验失败或设备不匹配时立即停止，不会回退安装旧版本。

**验收边界：** CI 交叉编译和包结构校验不等于每一类实体设备均完成运行时验收。ARM 设备仍需按具体硬件/固件进行安装、启动、网络与长期运行测试。9.9.9.4 历史 Release 保留原有资产，不作为 9.9.9.5 的安装回退源。

## 一键安装 / 升级命令

当前正式版为 **9.9.9.5 Universal**。在受支持的 OpenWrt 设备上使用 root 账户执行。统一安装器固定从正式 Release `openrung-universal-v9.9.9.5` 下载软件包，不会跟随 `releases/latest` 漂移；会自动识别设备架构和原生包管理器、核对 ABI、选择对应软件包并校验 SHA256，最终验证客户端和 LuCI 插件版本为 `9.9.9.5-r1`。

### 方法一：自动选择下载工具（推荐）

整段复制到 OpenWrt SSH 终端执行。脚本会按 curl、wget、uclient-fetch 的顺序下载统一安装器：

```sh
INSTALL_URL="https://github.com/mengxianbo/openwrt-openrung/raw/refs/heads/main/install.sh"
INSTALL_FILE="/tmp/openrung-install.sh"

rm -f "$INSTALL_FILE"

if command -v curl >/dev/null 2>&1; then
    curl -fL --retry 3 --connect-timeout 15 "$INSTALL_URL" -o "$INSTALL_FILE" || exit 1
elif command -v wget >/dev/null 2>&1; then
    wget -O "$INSTALL_FILE" "$INSTALL_URL" || exit 1
elif command -v uclient-fetch >/dev/null 2>&1; then
    uclient-fetch -O "$INSTALL_FILE" "$INSTALL_URL" || exit 1
else
    echo "错误：系统没有 curl、wget 或 uclient-fetch，无法下载安装器。"
    exit 1
fi

test -s "$INSTALL_FILE" || {
    echo "错误：安装器下载失败或文件为空。"
    exit 1
}

chmod 755 "$INSTALL_FILE"
sh "$INSTALL_FILE"
```

### 方法二：wget 一行安装

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://github.com/mengxianbo/openwrt-openrung/raw/refs/heads/main/install.sh && chmod 755 /tmp/openrung-install.sh && sh /tmp/openrung-install.sh
```

### 方法三：curl 一行安装

```sh
rm -f /tmp/openrung-install.sh && curl -fL --retry 3 --connect-timeout 15 https://github.com/mengxianbo/openwrt-openrung/raw/refs/heads/main/install.sh -o /tmp/openrung-install.sh && chmod 755 /tmp/openrung-install.sh && sh /tmp/openrung-install.sh
```

### 安装前检查（可选）

```sh
# 确认系统发行版
cat /etc/openwrt_release

# 确认 CPU 架构
uname -m

# 确认当前包管理器
command -v opkg
command -v apk

# opkg 系统查看设备支持的包架构
opkg print-architecture 2>/dev/null

# apk 系统查看设备支持的包架构
apk --print-arch 2>/dev/null
```

### 安装完成后检查

```sh
# 查看服务状态
/etc/init.d/openrung status

# opkg 系统查看已安装版本
opkg status openrung-client luci-app-openrung | grep -E '^(Package|Version):'

# apk 系统查看已安装版本
apk list -I 2>/dev/null | grep -E '^(openrung-client|luci-app-openrung)-'

# 查看本地代理监听
ss -lntp 2>/dev/null | grep '127.0.0.1:44025' || netstat -lnt 2>/dev/null | grep '127.0.0.1:44025'

# 查看最近日志
logread -e openrung | tail -n 80
```

预期客户端和 LuCI 插件版本均为 `9.9.9.5-r1`，本地 HTTP / SOCKS5 mixed 代理监听地址为 `127.0.0.1:44025`。端口监听只代表本地服务已启动，不代表远端 Broker 或代理节点连通；仍需执行真实代理访问测试。

## 安装器会执行什么

正式版安装器的预期流程：

1. 检查 root 权限及 OpenWrt 系统身份；拒绝普通 Debian、Ubuntu 和未知发行版。
2. 识别 x86_64、ARM64、ARMv7 或 ARMv5，并检测唯一的原生包管理器（opkg 或 apk）。
3. 校验包管理器声明的架构 ABI：x86_64 选择 opkg/IPK 或 apk/APKv3；ARM64/ARMv7/ARMv5 只选择各自匹配的 opkg/IPK。
4. 下载对应 SHA256 清单和两个软件包。
5. 对下载文件执行 SHA256 校验；校验失败立即停止。
6. 刷新包索引并安装本地已校验的软件包。
7. 启用并重启 OpenRung 服务。
8. 最长等待 30 秒，检查固定代理监听地址 `127.0.0.1:44025`；超时则输出服务状态和相关日志。

## 手动安装软件包

仅在已经从同一个正式 Release 下载了**匹配架构、匹配包管理器**的客户端包和 LuCI 包，并完成官方 SHA256 校验后使用。不要混用不同版本或不同 ABI 的包。

opkg / IPK（x86_64 或匹配的 ARM ABI）：

```sh
opkg update
opkg install ./openrung-client_<匹配设备架构>.ipk
opkg install ./luci-app-openrung_<匹配设备架构>.ipk
uci set openrung.main.enabled='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

apk-tools v3 / APKv3（仅 x86_64）：

```sh
apk update
apk add --allow-untrusted ./openrung-client_9.9.9.5-r1_openwrt-apkv3_x86_64.apk
apk add --allow-untrusted ./luci-app-openrung_9.9.9.5-r1_openwrt-apkv3_all.apk
uci set openrung.main.enabled='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

手动安装时必须从 9.9.9.5 Release 下载与设备架构及包管理器完全匹配的客户端和 LuCI 包，并按对应 SHA256 清单校验。x86_64 的 opkg 系统使用 IPK；x86_64 的 apk-tools v3 系统使用 APKv3；ARM64、ARMv7、ARMv5 使用各自 ABI 的 IPK。普通用户建议始终使用上方统一安装器，避免手动选错 ABI。

## 安装后检查

```sh
# 查看已安装的软件包
opkg list-installed | grep -i openrung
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

LuCI 页面会显示本设备识别码。当前版本提供手动“重新生成设备识别码”操作（仅由用户主动触发），对应执行程序为：

```
/usr/libexec/openrung-identity-reset
```

该流程会停止服务、删除旧身份文件并重新启动客户端，等待生成新的设备识别码；旧身份不会自动备份或回滚。新身份可能需要重新激活。普通系统启动、自动重连和系统触发的服务重启不会主动轮换身份。不要把身份文件当作普通缓存随意删除。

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

## 生产行为约束

- HTTP / SOCKS5 mixed 代理固定监听：`127.0.0.1:44025`。
- Socket mark 使用 `0x4f52`；设置失败必须 fail closed。
- OpenRung 自身连接应避免被 PassWall 再次代理，防止代理回环。
- 不擅自修改用户网关、DHCP、默认路由、DNS、NAT 或防火墙配置。
- 保留现有 LuCI 生产页面布局、Broker 域名编辑及其验证流程。
- 不把实验性功能或未经验收的功能混入正式生产版本。

## 9.9.9.5 正式发布与校验说明

- 正式 Release：[OpenRung Universal 9.9.9.5](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.5)。
- 目标资产矩阵：x86_64 opkg/IPK、x86_64 apk-tools v3/APKv3、ARM64 IPK、ARMv7 IPK、ARMv5 IPK。
- x86_64 opkg/IPK 的既有正式资产保留不变；通用矩阵补齐后只向同一 Release 增加 APKv3 和 ARM 对应资产，不删除或覆盖既有文件。
- 所有新增资产在上传前执行 SHA256 校验；每个架构有对应清单，统一安装器只下载并验证当前设备所需的两个包。
- 安装完成后检查客户端和 LuCI 包版本均为 9.9.9.5-r1，并确认固定代理监听地址 127.0.0.1:44025。
- CI 构建验证不替代各 ARM 实体设备的运行时验收。未知 ABI、ARMv6、Big-endian ARM 和 ARM APKv3 明确拒绝安装。
- 9.9.9.4 的 Tag、Release 和全部历史附件保持原样，不会被 9.9.9.5 发布流程修改。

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

[**微信赞赏支持**](wxp://f2f0G7nmfuUhAtLkyTuop122UnKV8ukyeSMk3vu8xz8rNuUHwy-0-4hoZV17jolRDe1X)

> 请使用支持微信的手机环境打开此链接。部分浏览器或 GitHub 页面可能会拦截自定义协议；如无法唤起微信，请在微信内打开本 README 链接后再试。
