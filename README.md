# OpenRung for OpenWrt (x86_64)

![Open Source](https://img.shields.io/badge/Open%20Source-Public%20Repository-blue?logo=github)
![Platform](https://img.shields.io/badge/Platform-OpenWrt%20x86__64-blue)
![Build](https://img.shields.io/badge/Build-GitHub%20Actions-success)

面向 KWRT/OpenWrt x86_64 的 OpenRung CLI + LuCI 管理包。

> **许可证：** 本项目自编写的代码采用 **GNU GPL-3.0-or-later** 发布。项目集成的 OpenRung 客户端及其第三方组件仍须遵守各自上游许可证与版权声明；请同时查看 [LICENSE](./LICENSE) 和 [OpenRung 上游许可证](https://github.com/openrung/openrung/blob/main/LICENSE)。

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

## x86_64 统一安装（自动识别固件，无需填写版本号）

本项目提供一个统一安装入口，当前正式版构建矩阵包含以下 **7 套 x86_64 固件构建目标**：

1. **OpenWrt 官方 25.12.6 x86_64**：官方 SDK，APK 格式。
2. **OpenWrt 官方 24.10.8 x86_64**：官方 SDK，IPK 格式。
3. **ImmortalWrt 官方 25.12.2 x86_64**：官方 SDK，按 SDK 实际包格式构建。
4. **LEDE x86_64**：使用 `coolsnowwolf/lede` 主线源码及其原生工具链。
5. **iStoreOS x86_64**：使用 `istoreos/istoreos` 的 `istoreos-25.12` 源码及原生工具链。
6. **KWRT x86_64**：使用 `kiddin9/Kwrt` 的 x86_64 设备配置，以 OpenWrt 25.12 工具链基线构建。
7. **X-WRT x86_64**：使用 `x-wrt/x-wrt` 主线源码及原生工具链。

每套固件分别生成两个安装包：`openrung-client-<固件家族>.apk/ipk`（核心客户端）和 `luci-app-openrung-<固件家族>.apk/ipk`（LuCI 网页管理界面）。每个包都有独立的 `.sha256` 校验文件。

安装器自动读取 `/etc/openwrt_release`，识别发行版、x86_64 平台及系统包管理器（APK/IPK），再选择对应固件构建产物。**不再按 OpenWrt 版本号设置硬性拦截条件**。

在路由器 SSH 终端以 root 执行以下唯一命令：

```sh
wget -O /tmp/openrung-install.sh https://github.com/mengxianbo/openwrt-openrung/releases/download/openrung-x86_64-universal-v1.0.0/install.sh && sh /tmp/openrung-install.sh
```

安装器会自动完成下载、SHA256 校验、软件包安装、服务启用和启动，并检查默认本地代理端口 `44025` 是否监听。无需手动判断 APK/IPK，也无需输入固件版本号。

### 兼容性边界

“取消版本号限制”不等于所有固件 ABI 都能无条件通用。各固件仍可能存在 libc、内核、LuCI 或依赖包差异。本安装器优先按发行版选择对应的原生构建包，并由 APK/opkg 检查依赖；如果系统标识无法识别则回退到相同包管理器的 OpenWrt x86_64 基线包。若依赖或 ABI 不兼容，安装会报错停止，不会强制覆盖依赖或架构。

本正式版范围为 **x86_64**，不代表 ARM、MIPS、RISC-V 等架构已包含在本次发布中。

### 手动安装包

正式版 Release 同时提供七套固件各自的 APK/IPK 核心客户端和 LuCI 管理包、单包 SHA256 文件、总校验清单、`BUILD-MANIFEST.txt` 详细对应表、`固件兼容与安装说明.txt` 中文说明及统一安装器：
[OpenRung x86_64 统一正式版](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-x86_64-universal-v1.0.0)。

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
