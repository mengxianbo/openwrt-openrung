# OpenRung 通用版 9.9.9.1

**当前统一安装版本：OpenRung Universal 9.9.9.1**  
**默认安装仓库：** `mengxianbo/openwrt-openrung`（`main` 分支）  
**正式发布版本标签：** `openrung-universal-v9.9.9.1`  
**正式发布页：** https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1

本仓库的 `main/install.sh` 是唯一推荐的默认在线安装入口。安装器固定获取 OpenRung Universal 9.9.9.1 正式版，不会自动切换到旧版、实验分支或临时构建产物。

## 一、统一安装命令（首次安装与升级通用）

请通过 SSH 登录 OpenWrt，使用具有管理员权限的 `root` 账户执行以下完整命令：

```sh
rm -f /tmp/openrung-install.sh && \
wget -O /tmp/openrung-install.sh \
https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && \
sh /tmp/openrung-install.sh
```

**这是一条完整命令**，请从第一行复制到最后一行，在 SSH 终端中一次性粘贴执行。命令中的 `&&` 表示前一步成功后才继续执行，避免脚本下载失败时仍然运行旧文件。

### 命令逐项说明

1. `rm -f /tmp/openrung-install.sh`：删除临时目录中可能存在的旧安装脚本，避免误执行旧版本。
2. `wget -O /tmp/openrung-install.sh .../main/install.sh`：从本项目 GitHub 仓库的 `main` 分支下载统一安装脚本，并保存到临时目录。
3. `sh /tmp/openrung-install.sh`：使用系统 Shell 执行刚下载的安装脚本。

### 什么时候使用

- **首次安装：** 在尚未安装 OpenRung 的受支持 OpenWrt 设备上执行。
- **日常升级：** 已安装 OpenRung 的设备执行同一命令，安装器会按正式版安装流程处理。
- **重新安装：** 需要重新部署时仍使用同一入口；执行前请先确认设备配置及数据备份情况。

首次安装、升级和重新安装不需要分别寻找不同架构的下载链接，也不要自行拼接软件包下载地址。

## 二、安装器会自动检测什么

安装器会读取设备的 CPU 架构、OpenWrt 软件包架构（ABI）及系统原生包管理器，再选择匹配的正式软件包和 SHA256 校验清单。

| 目标设备 | 系统包管理器 | 软件包格式 | 构建目标 |
|---|---|---|---|
| x86_64 | opkg | IPK | x86_64 |
| x86_64 | apk-tools v3 | APKv3 | x86_64 |
| ARM64 | opkg | IPK | aarch64_generic |
| ARMv7 | opkg | IPK | arm_cortex-a15_neon-vfpv4 |
| ARMv5 | opkg | IPK | arm_xscale |

不能只根据处理器名称判断是否兼容。设备必须同时符合安装器识别的系统类型、包管理器和软件包 ABI。检测结果不明确、软件包不匹配、下载失败或校验失败时，应停止安装，不要手动绕过检查或强制安装其他架构的软件包。

## 三、当前支持范围与验收边界

**已纳入构建目标：** x86_64（IPK、APKv3）、ARM64（IPK）、ARMv7（IPK）、ARMv5（IPK）。

**明确不支持：** ARMv6、大端 ARM、ARM APKv3、Debian、Ubuntu，以及尚未单独构建和验收的其他系统或固件组合。

请注意以下区别：

- x86_64 IPK/APKv3 软件包属于 9.9.9.1 正式发布资产。
- ARM64、ARMv7、ARMv5 已完成对应 CI 软件包构建及安装器契约检查。
- CI 构建或自动化检查通过，不代表已经在每一款实体设备、虚拟机或第三方固件上完成真实运行验收。
- 对尚未完成设备级验收的组合，不应宣传为已经通过完整安装、升级、卸载、重装和网络功能测试。

## 四、安装过程与安全检查

统一安装器按以下原则工作：

1. 获取设备架构、包管理器和软件包 ABI 信息。
2. 根据检测结果选择对应的软件包及 SHA256 校验清单。
3. 下载正式 Release 中对应的文件。
4. 校验下载文件的 SHA256 值。
5. 只有架构匹配且校验通过，才继续调用系统包管理器安装。
6. 遇到下载、校验、架构或依赖错误时停止，并保留错误信息供排查。

不要使用其他设备的安装包，不要把 IPK 与 APKv3 混用，也不要在校验失败时强制继续。

## 五、安装后检查与启动

安装完成后，可执行以下命令检查服务：

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

本地 SOCKS5 代理地址固定为：

```text
127.0.0.1:44025
```

如果能够看到端口监听，只能说明本地服务正在监听，不能单凭这一项判断远端节点、DNS 或实际代理访问已经正常。还需要通过真实代理请求检查网络连通性。

## 六、生产网络行为约束

正式版必须保持以下既有行为：

- SOCKS5 地址固定为 `127.0.0.1:44025`。
- SO_MARK 固定为 `0x4f52`；标记设置失败时必须 fail-closed，不得假装隔离成功。
- OpenRung 自身出站连接绕过 PassWall，避免代理回环。
- 保留既有 IPv4、IPv6 和 DNS 处理逻辑。
- 不擅自修改用户网关、DHCP、防火墙、NAT、默认路由或代理隔离规则。
- 本次统一安装入口不代表 UI 改版；独立 UI 开发分支不自动并入正式版。

## 七、可选：使用 Cloudflare Worker 反向代理官方 Broker

如果你的网络环境访问官方 Broker 不稳定，可以自行部署 Cloudflare Worker，将请求反向转发到 OpenRung 官方 Broker。此功能是**可选的网络接入方式**，不是安装 OpenRung 的必需步骤，也不会改变 OpenRung 的本地 SOCKS5 地址或生产代理隔离逻辑。

### 重要：必须替换成你自己的反代域名

部署 Worker 后，请先在 Cloudflare 为 Worker 绑定你自己控制的域名或子域名（例如 `broker-proxy.example.com`），并确认该域名已正确指向 Worker。

**然后将下面代码中的 `YOUR_OWN_PROXY_DOMAIN` 替换为你自己的反代域名。** 例如，你绑定的是 `broker-proxy.example.com`，就把代码中的占位值改成该域名。不要把示例域名原样照抄，也不要把官方上游域名 `broker.openrung.org` 改掉。

将以下代码粘贴到 Cloudflare Workers 的代码编辑器并部署：

```javascript
// 官方 Broker 上游地址：保持为官方域名，不要替换
const UPSTREAM_HOST = "broker.openrung.org";

// 将这里替换成你在 Cloudflare Worker 绑定的自己的反代域名
const YOUR_OWN_PROXY_DOMAIN = "broker-proxy.example.com";

export default {
  async fetch(request, env, ctx) {
    try {
      // 仅允许通过你自己的反代域名访问 Worker
      const incomingUrl = new URL(request.url);
      if (incomingUrl.hostname !== YOUR_OWN_PROXY_DOMAIN) {
        return new Response("Invalid proxy hostname", {
          status: 403,
          headers: {
            "Content-Type": "text/plain; charset=utf-8",
            "Cache-Control": "no-store"
          }
        });
      }

      // 构造官方 Broker 上游地址
      const upstreamUrl = new URL(incomingUrl);
      upstreamUrl.protocol = "https:";
      upstreamUrl.hostname = UPSTREAM_HOST;
      upstreamUrl.port = "";

      // 保留原始路径、查询参数、请求方法、请求头、请求正文及 WebSocket 请求属性
      const upstreamRequest = new Request(upstreamUrl.toString(), request);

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

### 部署与使用步骤

1. 登录 Cloudflare，进入 **Workers & Pages**，创建一个 Worker。
2. 将上面的代码粘贴到 Worker 编辑器中。
3. 把 `YOUR_OWN_PROXY_DOMAIN` 的值改成你自己的反代域名；同时在 Cloudflare Worker 的域名设置中绑定同一个域名。
4. 部署 Worker，并确认该域名可以正常访问。
5. 在 OpenRung 对应的反代地址配置位置填写你自己的反代域名，而不是填写 `broker.openrung.org`。

**请特别注意：**

- `broker.openrung.org` 是官方 Broker 上游地址，代码中应保持不变。
- `broker-proxy.example.com` 只是示例。每位用户都必须替换为自己在 Cloudflare 绑定的反代域名。
- 不要将自己的反代域名填写到 `UPSTREAM_HOST`；也不要把官方上游域名填写成自己的 Worker 域名。
- 反代域名必须由你自己控制并完成 Worker 绑定。仅修改代码变量、但没有绑定域名，不能完成部署。
- 此示例按原请求转发路径、查询参数、方法、请求头和请求正文；请在实际环境中验证 Broker API 与 WebSocket 等所需请求均可正常工作。
- 自建反代由使用者自行维护。请勿将反代域名、密钥或其他私人配置提交到公开仓库。

## 八、正式版下载与校验文件

请从以下正式发布页查看版本说明及文件：

https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1

发布资产包含对应架构的软件包和校验清单。安装器会根据设备类型选择文件；通常无需用户手动下载或指定资产。

如需人工核对，重点确认软件包与校验清单属于同一正式 Release、架构一致，并且 SHA256 校验通过。不要使用 Actions 临时构建产物替代正式发布文件。

## 九、常见问题

**1. 下载命令提示 wget 失败怎么办？**  
先检查设备是否能访问 GitHub、DNS 是否正常、系统时间是否正确，以及是否存在网络或证书拦截。下载没有成功时不要继续运行旧脚本。

**2. 提示架构或 ABI 不支持怎么办？**  
记录以下信息后再排查，不要强制安装其他架构的软件包：

```sh
ubus call system board
opkg print-architecture 2>/dev/null
command -v opkg
command -v apk
```

**3. 安装成功但服务没有启动怎么办？**  
查看 `/etc/init.d/openrung status` 和 `logread -e openrung | tail -100` 的输出。请同时提供设备架构、固件版本和完整错误日志。

**4. 端口 44025 正在监听，是否代表代理可用？**  
不代表。端口监听只验证本地监听状态，还必须执行真实代理请求，并检查 DNS、远端连接及 PassWall 绕行是否符合预期。

## 许可证

GPL-3.0-or-later。
