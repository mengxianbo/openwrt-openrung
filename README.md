# OpenRung Universal 5.6.5

<details>
<summary>中文说明（默认安装入口）</summary>

**当前正式版本：OpenRung Universal 5.6.5**  
**默认安装仓库：** `mengxianbo/openwrt-openrung`（`main` 分支）  
**正式 Release：** https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5

本仓库当前默认安装器固定获取上述 5.6.5 Release，不会自动选择其他历史版本。

## 一、一键安装 / 升级（推荐）

适用于满足下方适配条件的 OpenWrt 设备。SSH 登录设备，以 root 执行：

```sh
rm -f /tmp/openrung-install.sh && \
wget -O /tmp/openrung-install.sh \
https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && \
sh /tmp/openrung-install.sh
```

安装器来自本仓库 `main/install.sh`，会检查系统发行版、固件版本、CPU 架构、opkg/IPK 环境和包架构，然后从固定的 5.6.5 Release 下载客户端、LuCI 插件及 SHA256SUMS，完成校验后再安装。环境不匹配、下载失败或校验失败时应停止，不要强制绕过架构或依赖检查。

## 二、适配环境

| 项目 | 支持要求 |
|---|---|
| 固件发行版 | 官方 OpenWrt |
| 固件版本 | **24.10.8** |
| CPU 架构 | **x86_64 / amd64** |
| 包管理器 | opkg |
| 软件包格式 | IPK |
| 客户端包架构 | x86_64 |
| LuCI 包架构 | all |
| 安装权限 | root |

主路由、旁路由、PVE LXC、x86_64 实体机，在同时满足上述固件、架构和 opkg 条件时使用同一组软件包。设备角色本身不改变软件包。

**不在本版本支持范围：**
- ARM、ARM64、ARMv7 及其他非 x86_64 架构；
- OpenWrt 23.05、24.10.3、其他 24.10.x 小版本、25.12 等其他版本；
- ImmortalWrt、iStoreOS、LEDE、KWRT、X-WRT 等衍生发行版；
- APK/apk 包管理器及非 OpenWrt Linux 发行版。

安装前可检查：

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
command -v opkg
```

必须确认是官方 OpenWrt 24.10.8、`x86_64`，并具有 `opkg`。

## 三、正式版信息与下载附件

- Release 名称：OpenRung Universal 5.6.5
- Release Tag：`openrung-universal-v5.6.5`
- 客户端版本：`5.6.5-r1`
- LuCI 版本：`5.6.5-r1`
- 构建目标：官方 OpenWrt 24.10.8 x86_64 SDK（GCC 13.3.0 / musl）
- 上游生产源码基线：OpenRung v1.2.6+515
- 上游固定提交：`9240c6aa1224dc39f998dbcd45a8f7974b1973c1`

正式 Release 附件：

| 文件 | SHA-256 |
|---|---|
| `openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk` | `596afe5027bf66218f7f96a8335034de375f597c74bfb812bc4a5ce64e2d7050` |
| `luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk` | `2e9248976e29fa55452ac28eb4a4188d634f672a2a0e94be3908b4fcedc319a1` |
| `SHA256SUMS` | `ba61b146264e20e27336587ee3787e700e20383acb3924d2c0f31068968cbd8b` |

下载页面：  
https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5

## 四、手动下载、校验和安装

如果不使用一键安装器，可在目标设备 SSH 中以 root 执行：

```sh
cd /tmp
TAG="openrung-universal-v5.6.5"
BASE="https://github.com/mengxianbo/openwrt-openrung/releases/download/$TAG"

wget -O openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk \
  "$BASE/openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk"

wget -O luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk \
  "$BASE/luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk"

wget -O SHA256SUMS "$BASE/SHA256SUMS"

sha256sum -c SHA256SUMS

opkg install ./openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk \
             ./luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk
```

只有在校验结果全部为 `OK` 后才继续安装。若下载失败、校验失败或 opkg 报告架构/依赖不匹配，应停止操作；不要使用 `--force-depends` 或 `--force-architecture` 绕过检查。

## 五、启动与运行检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

端口监听只说明本机 SOCKS5 服务正在监听，不代表远端节点或代理访问一定可用；实际联网仍需通过 SOCKS5 做连通性验证。

## 六、生产网络行为与固定参数

- 本机 SOCKS5 地址：`127.0.0.1:44025`，固定端口。
- Socket 标记：`SO_MARK=0x4f52`（十进制 20306）。
- OpenRung 自身出站连接绕过 PassWall，避免 PassWall `localhost_proxy=1` 时出现代理回环。
- SO_MARK 设置失败时 fail-closed，不允许连接以未受保护状态继续。
- 保留既有生产 DNS 处理逻辑。
- 不主动修改用户网关、DHCP、NAT、默认路由或系统网络拓扑。
- 不包含实验性加密 DNS 设置界面，不更改现有 UI 布局或 Logo。

## 七、升级与卸载

升级前建议备份配置，然后重新执行上方“一键安装 / 升级”命令：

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

不要在卸载时清空整套防火墙规则；不要删除与 OpenRung 无关的用户规则。

## 八、验证范围与说明

- 5.6.5 软件包由官方 OpenWrt 24.10.8 x86_64 SDK 构建。
- CI 检查客户端包版本/架构为 `5.6.5-r1 / x86_64`，LuCI 包版本/架构为 `5.6.5-r1 / all`，并检查安装器语法、目标环境约束和校验逻辑。
- 用户已确认此前 24.10.8 基线设备验收成功；这不代表所有主路由、旁路由、PVE LXC 和实体机组合都分别完成了 5.6.5 实机测试。
- SOCKS5、SO_MARK、PassWall 隔离及 DNS 的既有生产逻辑按指定上游生产基线保留。

## 九、相关文件

- 默认安装脚本：[install.sh](./install.sh)
- OpenWrt 24.10.8 x86_64 安装使用说明：[OpenWrt-24.10.8-x86_64-安装使用说明.md](./OpenWrt-24.10.8-x86_64-安装使用说明.md)
- 详细发布说明：[OpenRung-Universal-5.6.5-发布与安装说明.md](./OpenRung-Universal-5.6.5-发布与安装说明.md)
- 自动构建工作流：`.github/workflows/universal-5.5.5-build.yml`（文件名保留历史名称，当前正式包版本为 5.6.5）

许可证：GPL-3.0-or-later。

</details>

---

# OpenRung Universal 5.6.5 (English)

The current default installer is configured to install the pinned **OpenRung Universal 5.6.5** GitHub Release.

- Repository: `mengxianbo/openwrt-openrung`
- Default branch: `main`
- Release: [OpenRung Universal 5.6.5](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5)
- Installer: [install.sh](./install.sh)
- Target: official OpenWrt 24.10.8 x86_64 only
- Package manager: opkg / IPK

Run the following command as root over SSH:

```sh
rm -f /tmp/openrung-install.sh && \
wget -O /tmp/openrung-install.sh \
https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && \
sh /tmp/openrung-install.sh
```

The installer checks the target system and package architecture, downloads the pinned 5.6.5 release assets, verifies SHA-256 checksums, and stops if validation fails. See the Chinese documentation above for supported environments, manual installation, network behavior, upgrade and removal instructions.

License: GPL-3.0-or-later.
