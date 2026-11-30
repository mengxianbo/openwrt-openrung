# OpenRung for OpenWrt (x86_64 / ARM64 / ARMv7)

![Open Source](https://img.shields.io/badge/Open%20Source-Public%20Repository-blue?logo=github)
![Platform](https://img.shields.io/badge/Platform-OpenWrt%20x86__64%20%7C%20ARM64%20%7C%20ARMv7-blue)
![Build](https://img.shields.io/badge/Build-GitHub%20Actions-success)

面向 OpenWrt 系列固件的 OpenRung CLI + LuCI 管理包，包含原有 x86_64 七固件包，以及新增 ARM64、ARMv7 IPK。

> **许可证：** 本项目自编写的代码采用 **GNU GPL-3.0-or-later** 发布。项目集成的 OpenRung 客户端及其第三方组件仍须遵守各自上游许可证与版权声明；请同时查看 [LICENSE](./LICENSE) 和 [OpenRung 上游许可证](https://github.com/openrung/openrung/blob/main/LICENSE)。

## 固定正式版 v1.0.0 与统一安装（x86_64 通用识别 / ARM64 / ARMv7 自动识别）

**一键安装命令（SSH 以 root 执行；固定安装 openrung-x86_64-universal-v1.1.0）：**

```sh
# SSH 登录 OpenWrt 后，以 root 身份完整复制执行
URL="https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh"
OUT="/tmp/openrung-install.sh"
rm -f "$OUT"

# 按实际 HTTPS 下载能力尝试，不能仅因 uclient-fetch 存在就假定它支持 TLS。
if command -v curl >/dev/null 2>&1; then
  curl -fL --retry 3 --connect-timeout 20 -o "$OUT" "$URL" || rm -f "$OUT"
fi
if [ ! -s "$OUT" ] && command -v wget >/dev/null 2>&1; then
  wget -O "$OUT" "$URL" || rm -f "$OUT"
fi
if [ ! -s "$OUT" ] && command -v uclient-fetch >/dev/null 2>&1; then
  uclient-fetch -q -O "$OUT" "$URL" || rm -f "$OUT"
fi

if [ ! -s "$OUT" ]; then
  echo "错误：curl、wget、uclient-fetch 均无法下载 HTTPS 安装脚本。"
  echo "请检查网络、TLS 支持和 CA 证书；不要执行空文件。"
  exit 1
fi

chmod 755 "$OUT"
sh "$OUT"
```

逐固件下载命令、SHA256 校验、安装后初始化、状态检查、LuCI 使用、升级卸载及故障排查，见[《七固件安装使用说明》](./七固件安装使用说明.md)。


> **本安装器固定使用指定正式版：** [openrung-x86_64-universal-v1.1.0](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-x86_64-universal-v1.1.0)。脚本不会切换到其他 Release；会先验证该 Release 不是 Draft / Pre-release，再按设备 CPU 架构、固件 ID/版本/系统描述、固件 ABI 和实际包管理器进行通用识别，从该 Release 的附件中选择对应核心包、LuCI 包及校验清单。Release 只存放二进制安装包、校验清单和构建元数据；详细中文说明与安装脚本源码只保存在仓库。

| 固件 | 核心客户端 | LuCI 管理界面 |
|---|---|---|
| OpenWrt 25.12.6 | `openrung-client-openwrt-25.12.6.apk` | `luci-app-openrung-openwrt-25.12.6.apk` |
| OpenWrt 24.10.8 | `openrung-client-openwrt-24.10.8.ipk` | `luci-app-openrung-openwrt-24.10.8.ipk` |
| ImmortalWrt 25.12.2 | `openrung-client-immortalwrt-25.12.2.apk` | `luci-app-openrung-immortalwrt-25.12.2.apk` |
| LEDE x86_64 | `openrung-client-lede.ipk` | `luci-app-openrung-lede.ipk` |
| iStoreOS x86_64 | `openrung-client-istoreos.apk` | `luci-app-openrung-istoreos.apk` |
| KWRT x86_64 | `openrung-client-kwrt.apk` | `luci-app-openrung-kwrt.apk` |
| X-WRT x86_64 | `openrung-client-x-wrt.apk` | `luci-app-openrung-x-wrt.apk` |

### 推荐安装方式

1. SSH 登录路由器，使用 `root` 用户。
2. 打开上方唯一推荐 Release，按固件名称下载对应的两个安装包。
3. 下载 `SHA256SUMS`，将它与本次 Release 的安装包放在同一目录，执行 `sha256sum -c SHA256SUMS` 校验。
4. 在一个干净的临时目录中只放入该固件对应的两个 APK，然后执行：`apk add --allow-untrusted ./*.apk`。
5. 在一个干净的临时目录中只放入该固件对应的两个 IPK，然后执行：`opkg install ./*.ipk`。
6. 安装后执行：

```sh
uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci set openrung.main.proxy_port='44025'
uci set openrung.main.passwall_guard='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

7. 检查运行状态：

```sh
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp 2>/dev/null | grep ':44025' || netstat -lntp 2>/dev/null | grep ':44025'
logread -e openrung | tail -50
```

### 基本使用

- 在 LuCI 页面打开 **OpenRung** 菜单进行配置。
- 默认本地代理监听地址为 `127.0.0.1:44025`；仅绑定回环地址，不向 LAN 暴露无认证代理。
- 节点筛选可使用国家代码、Relay ID、Relay Label；全部留空时由官方引擎自动选择。
- 修改节点筛选条件并保存后，按项目当前流程重启 OpenWrt，让新配置在启动时生效；连接建立需要时间。
- 服务进程运行或本地端口监听，只能证明本地服务启动，不能单独证明远端节点已连接；请结合实际网络访问结果判断。

### 旧 Release 的处理

旧 Release 和附件全部保留，供历史版本、旧构建和源码追溯使用；它们不再作为普通用户的推荐下载入口。本次一键安装器固定使用上方 v1.0.0 七固件统一正式版。

---

## 当前实现

- `openrung-client`：从官方 OpenRung 源码编译的 Linux amd64 CLI。
- `luci-app-openrung`：中文 LuCI 配置页，可修改本地代理监听端口，并显示实际监听地址和端口。
- procd 后台服务：使用 `connect -headless`，开机启动并无限自动重启。
- **本地监听端口可配置**：默认 `127.0.0.1:44025`；在 LuCI 页面修改“本地监听端口”并保存后重启服务生效。
- procd 显式设置 `HOME=/root` 和 `XDG_CONFIG_HOME=/root/.config`，避免 Go 客户端因精简服务环境缺少 HOME 而初始化失败。
- LuCI 状态检查实际 TCP 监听地址/端口，并结合 procd 状态区分“正在监听”“进程启动但未监听”“服务未运行”。
- PassWall 联动：执行 `openrung-client check` 时，若 PassWall 原本正在运行则先暂停，检测结束后自动恢复；原本关闭则保持关闭。
- 默认使用无 TUN 的本地代理模式。TUN 当前禁用，因为目标设备没有 `/dev/net/tun`。

## LuCI 修改端口

进入 OpenRung 页面，修改“本地监听端口”（1–65535），保存并应用后重启 OpenRung。状态栏会显示实际监听地址和端口。默认端口为 44025。

## 逐固件安装命令与使用说明

本仓库不再把历史 Release 的安装包链接作为推荐入口。x86_64、ARM64 和 ARMv7 的完整下载命令、SHA256 校验、安装、初始化、检查、升级、卸载和故障排查，统一见[《七固件安装使用说明》](./七固件安装使用说明.md)。Release 只放安装包和校验文件。

## 许可证与源码对应关系

- 本仓库维护的 OpenWrt 打包脚本及 LuCI 管理代码采用 GPL-3.0-or-later。
- IPK 中的客户端来自 OpenRung 上游仓库；构建时会将上游 `LICENSE` 和 `THIRD_PARTY_NOTICES.md` 原样安装到 `/usr/share/openrung/`，保留第三方版权、许可证文本和适用的附加条款。
- 每次构建会记录打包仓库与 OpenRung 上游的精确 Git commit，并在 IPK 内提供 `SOURCE-INFO.txt`。
- GitHub Actions 会同时发布与该次构建对应的两个源码快照：本仓库打包源码和 OpenRung 上游源码。请下载与 IPK 同一次构建的源码归档，不要用最新版源码替代旧版 IPK。
- 客户端上游及其依赖的完整许可范围，以随包提供的 `THIRD_PARTY_NOTICES.md` 和各组件原始许可为准。

**注意：** 本项目提供源码定位与版权声明，不代表对所有第三方依赖重新授权。分发 IPK 时请同时保留包内的许可证和第三方声明文件。

## 运行验收

1. LuCI 状态栏显示实际监听地址及端口。
2. `ubus call service list '{"name":"openrung"}'` 中 OpenRung 实例为 `running: true`。
3. `ss -lntp` 或 `netstat -lnpt` 显示配置的端口正在监听。
4. 修改端口后，旧端口停止监听，新端口开始监听。
5. 重启路由器后服务自动启动并监听配置端口。

## 说明

- 代理仅绑定 IPv4 回环地址 `127.0.0.1`，不会向 LAN 暴露无认证代理。
- procd 使用 `respawn 3600 5 0`，无限自动重启。
- 若端口已被其他程序占用，客户端可能无法监听；请先释放该端口。
- 节点筛选支持国家代码、Relay ID、Relay Label；全部留空时由官方引擎自动选择。

---

<div align="center">

# ⚡ OPENRUNG

<a href="https://github.com/mengxianbo/openwrt-openrung">
  <img src="https://img.shields.io/badge/OPEN%20SOURCE-PUBLIC%20REPOSITORY-00C853?style=for-the-badge&logo=github&logoColor=white&labelColor=111111" alt="Public Repository" />
</a>
<a href="https://github.com/mengxianbo/openwrt-openrung">
  <img src="https://img.shields.io/badge/COMMUNITY-POWERED-7C3AED?style=for-the-badge&logo=opensourceinitiative&logoColor=white&labelColor=111111" alt="Community Powered" />
</a>
<a href="https://github.com/mengxianbo/openwrt-openrung">
  <img src="https://img.shields.io/badge/LICENSE-GPL--3.0--or--later-00C853?style=for-the-badge&logo=gnu&logoColor=white&labelColor=111111" alt="License Pending" />
</a>

**OPENWRT × OPENRUNG — BUILT FOR THE COMMUNITY**

[⭐ Star this project](https://github.com/mengxianbo/openwrt-openrung) · [View Repository](https://github.com/mengxianbo/openwrt-openrung)

</div>


### ARM 架构支持

| 架构 | OpenWrt package arch | 格式 | 说明 |
|---|---|---|---|
| ARM64 | `aarch64_generic` | IPK | 新增 |
| ARMv7 | `arm_cortex-a7` | IPK | `GOARM=7`，Cortex-A7 目标 |
| x86_64 | 按原七固件包 | 原 APK/IPK | 原正式版资产保持不变 |

ARM 使用单独的 `ARM-SHA256SUMS`。自动安装脚本会同时核对 CPU 架构、opkg 声明架构和包管理器；不匹配即停止。ARMv5/v6、其他 ARM32 ABI 以及未验证的 ARM64 package arch 不在本次支持范围内。完整命令见[《七固件安装使用说明》](./七固件安装使用说明.md)。
