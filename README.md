# OpenRung for OpenWrt（x86_64 / ARM64 / ARMv7）

![Open Source](https://img.shields.io/badge/Open%20Source-Public%20Repository-blue?logo=github)
![Platform](https://img.shields.io/badge/Platform-OpenWrt%20x86__64%20%7C%20ARM64%20%7C%20ARMv7-blue)
![Build](https://img.shields.io/badge/Build-GitHub%20Actions-success)

面向 OpenWrt 系列固件的 OpenRung CLI + 中文 LuCI 管理包。项目提供 x86_64 七固件安装包，以及 ARM64、ARMv7 对应架构的软件包和自动识别安装逻辑。

> **当前正式版：** [OpenRung 多架构统一正式版（x86_64 + ARM64 + ARMv7）](https://github.com/mengxianbo/openwrt-openrung/releases/latest)。请以 GitHub Releases 的 latest 指向为准；历史版本保留用于回滚。

> **许可证：** 本项目自编写的代码采用 **GNU GPL-3.0-or-later**。集成的 OpenRung 客户端及第三方组件仍遵守各自上游许可证与版权声明，详见 [LICENSE](./LICENSE) 和 [OpenRung 上游许可证](https://github.com/openrung/openrung/blob/main/LICENSE)。

## 一键安装（推荐）

适用于已列入本项目支持范围的设备。请使用 root 用户通过 SSH 执行：

```sh
rm -f /tmp/openrung-install.sh
wget -O /tmp/openrung-install.sh https://github.com/mengxianbo/openwrt-openrung/releases/latest/download/install.sh
chmod 755 /tmp/openrung-install.sh
sh /tmp/openrung-install.sh
```

**安装器修复说明：** 已修复部分设备 BusyBox `tr` 字符类转换异常导致 `OpenWrt` 被误读为 `OwenWrt` 的问题，统一使用 `awk tolower()`。安装命令通过 `/releases/latest/download/install.sh` 获取最新稳定正式版，不再固定 v1.1.0；请每次重新下载，不要重复使用设备上的旧脚本。

**统一安装入口：** 安装器自动获取 GitHub 最新稳定正式版，再依据设备 CPU 架构、固件 ID/版本/系统描述、ABI 和实际包管理器选择匹配的软件包，并执行 SHA256 校验。所选包或校验资产缺失、校验失败、ABI/包管理器不匹配时会停止，不会强行安装。

**注意：** 通用识别不代表兼容所有 OpenWrt 衍生固件或所有 x86_64/ARM 设备。请以本页列出的构建目标和完整说明为准。

## x86_64 固件包

| 固件目标 | 核心客户端 | LuCI 管理界面 |
|---|---|---|
| OpenWrt 23.05.6（IPK） | `openrung-client-openwrt-23.05.6.ipk` | `luci-app-openrung-openwrt-23.05.6.ipk` |
| OpenWrt 24.10.8（IPK） | `openrung-client-openwrt-24.10.8.ipk` | `luci-app-openrung-openwrt-24.10.8.ipk` |
| OpenWrt 25.12.6（APK） | `openrung-client-openwrt-25.12.6.apk` | `luci-app-openrung-openwrt-25.12.6.apk` |
| ImmortalWrt 25.12.2（APK） | `openrung-client-immortalwrt-25.12.2.apk` | `luci-app-openrung-immortalwrt-25.12.2.apk` |
| LEDE x86_64（IPK） | `openrung-client-lede.ipk` | `luci-app-openrung-lede.ipk` |
| iStoreOS x86_64（APK） | `openrung-client-istoreos.apk` | `luci-app-openrung-istoreos.apk` |
| KWRT x86_64（APK） | `openrung-client-kwrt.apk` | `luci-app-openrung-kwrt.apk` |
| X-WRT x86_64（APK） | `openrung-client-x-wrt.apk` | `luci-app-openrung-x-wrt.apk` |

以上列出的是当前 Release 的具体构建目标；不要将 IPK 与 APK 混用，也不要把未列出的固件版本视为已验证支持。

**兼容性清单：** 已同步机器可读的 [COMPATIBILITY-MANIFEST.json](./COMPATIBILITY-MANIFEST.json) 和[兼容性审计说明](./COMPATIBILITY-AUDIT.md)。本项目采用通用兼容性识别，不要求 Board Name / Model 精确命中白名单；仍会按 CPU 架构、软件包 ABI、包管理器、包格式及 Release 资产选择安装包，并执行 SHA256 校验。兼容清单按构建矩阵整理，不代表每个实体设备型号均已实机验证。

## ARM 架构支持

| 架构 | OpenWrt package arch | 包格式 | 说明 |
|---|---|---|---|
| ARM64 | `aarch64_generic`、`aarch64_armv8-a`、`aarch64_cortex-a53/a72/a76` | IPK；`aarch64_generic` 另有 APK | ARM64 / ARMv8 |
| ARMv7 | `arm_cortex-a5/a7/a8/a9/a15` 及清单列出的 VFP/NEON ABI | IPK；`arm_cortex-a15_neon-vfpv4` 另有 APK | Go `GOARM=7` |

ARM IPK 与 APK 分别使用 `ARM-SHA256SUMS`、`ARM-APK-SHA256SUMS`。安装器会检查 CPU 架构、包管理器和包 ABI；不匹配即停止。32 位 ARM 仅接受 `armv7l` / `armv7`，ARMv5/v6、未列出的 ARMv7 ABI，以及未列出的 ARM64 package arch 不在当前支持范围内。完整映射以 [兼容性清单](./COMPATIBILITY-MANIFEST.json) 为准。

## 安装后初始化与检查

安装完成后，可按需初始化并启动服务：

```sh
uci set openrung.main.enabled='1'
uci set openrung.main.mode='proxy'
uci set openrung.main.proxy_port='44025'
uci set openrung.main.passwall_guard='1'
uci commit openrung
/etc/init.d/openrung enable
/etc/init.d/openrung restart
```

检查服务和本地监听：

```sh
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp 2>/dev/null | grep ':44025' || netstat -lntp 2>/dev/null | grep ':44025'
logread -e openrung | tail -50
```

- LuCI 页面菜单名称为 **OpenRung**，提供中文配置界面。
- 默认本地代理监听地址为 `127.0.0.1:44025`，仅绑定回环地址，不向 LAN 暴露无认证代理。
- 可在 LuCI 页面修改本地监听端口，保存后重启服务生效。
- 节点筛选支持国家代码、Relay ID、Relay Label；全部留空时由官方引擎自动选择。
- 进程运行或本地端口监听只证明本地服务已启动，不能单独证明远端节点已连接；还需进行实际网络访问测试。

## 一键卸载（APK / IPK 自动识别）

适用于本项目已安装的 x86_64、ARM64、ARMv7 版本。请以 root 用户通过 SSH 登录路由器，完整复制下面整段命令执行。脚本会自动识别 `apk` 或 `opkg`，先备份配置，再停止服务、取消开机启动，卸载 LuCI 和核心包，并检查残留。默认保留配置和备份。

```sh
cat > /tmp/openrung-uninstall.sh <<'OPENRUNG_UNINSTALL'
#!/bin/sh
set -u

say() { printf '%s\n' "[OpenRung 卸载] $*"; }
fail() { say "错误：$*"; exit 1; }

[ "$(id -u)" = "0" ] || fail "请使用 root 用户执行。"

# 先备份配置；默认不删除 /etc/config/openrung。
BACKUP="/root/openrung.config.backup.$(date +%Y%m%d-%H%M%S 2>/dev/null || echo manual)"
if [ -f /etc/config/openrung ]; then
  cp -p /etc/config/openrung "$BACKUP" || fail "配置备份失败，已停止卸载。"
  say "配置已备份到：$BACKUP"
else
  say "未发现 /etc/config/openrung，跳过配置备份。"
fi

# 停止服务并取消开机启动。
if [ -x /etc/init.d/openrung ]; then
  /etc/init.d/openrung stop || say "服务停止命令返回非零，继续检查卸载。"
  /etc/init.d/openrung disable || say "取消开机启动返回非零，继续检查卸载。"
else
  say "未发现 /etc/init.d/openrung。"
fi

# 自动识别包管理器。
if command -v apk >/dev/null 2>&1; then
  PM="apk"
elif command -v opkg >/dev/null 2>&1; then
  PM="opkg"
else
  fail "未检测到 apk 或 opkg，无法安全判断软件包状态。"
fi
say "检测到包管理器：$PM"

remove_pkg() {
  pkg="$1"
  if [ "$PM" = "apk" ]; then
    if apk info -e "$pkg" >/dev/null 2>&1; then
      say "正在卸载：$pkg"
      apk del "$pkg" || fail "卸载 $pkg 失败；请检查包管理器错误。"
    else
      say "未安装，跳过：$pkg"
    fi
  else
    if opkg list-installed 2>/dev/null | awk -v p="$pkg" '$1 == p { found=1 } END { exit !found }'; then
      say "正在卸载：$pkg"
      opkg remove "$pkg" || fail "卸载 $pkg 失败；请检查包管理器错误。"
    else
      say "未安装，跳过：$pkg"
    fi
  fi
}

# 先卸载 LuCI，再卸载客户端核心。
remove_pkg "luci-app-openrung"
remove_pkg "openrung-client"

# 清理本项目安装器临时文件，不碰用户配置及其他软件。
rm -rf /tmp/openrung-install /tmp/openrung-pkgs
rm -f /tmp/openrung-install.sh /tmp/openrung-uninstall.sh

say "卸载命令执行完毕，正在检查残留状态。"
if [ "$PM" = "apk" ]; then
  apk info 2>/dev/null | grep -i openrung || true
else
  opkg list-installed 2>/dev/null | grep -i openrung || true
fi
[ ! -x /etc/init.d/openrung ] || say "提示：服务脚本仍存在，请检查是否有其他软件包提供该文件。"
[ ! -f /etc/config/openrung ] || say "配置文件仍保留：/etc/config/openrung（默认保护行为）。"
say "完成。若要彻底删除配置，请先确认已保存所需设置，再单独执行下方可选清理命令。"
OPENRUNG_UNINSTALL

chmod 755 /tmp/openrung-uninstall.sh
sh /tmp/openrung-uninstall.sh
```

**卸载后检查：**

```sh
echo "===== OpenRung 软件包 ====="
if command -v apk >/dev/null 2>&1; then
  apk info 2>/dev/null | grep -i openrung || echo "未发现 OpenRung APK 包"
elif command -v opkg >/dev/null 2>&1; then
  opkg list-installed 2>/dev/null | grep -i openrung || echo "未发现 OpenRung IPK 包"
fi
echo "===== 服务脚本 ====="
[ -e /etc/init.d/openrung ] && ls -l /etc/init.d/openrung || echo "服务脚本不存在"
echo "===== 配置文件 ====="
[ -e /etc/config/openrung ] && ls -l /etc/config/openrung || echo "配置文件不存在"
echo "===== 进程 ====="
pgrep -af openrung 2>/dev/null || echo "未发现 OpenRung 进程"
```

**可选：彻底删除配置和备份（不可恢复）**。只有确定不再需要旧配置时才执行：

```sh
rm -f /etc/config/openrung
rm -f /root/openrung.config.backup*
```

默认卸载不会执行以上清理，也不会删除其他软件或系统依赖。若只想手动卸载，APK 使用 `apk del luci-app-openrung openrung-client`；IPK 使用 `opkg remove luci-app-openrung openrung-client`。详细说明见[《七固件安装使用说明》第 9 节](./七固件安装使用说明.md#9-统一停止禁用与卸载apk--ipk-自动识别)。

## 项目实现与安全说明

- `openrung-client`：从 OpenRung 上游源码构建的 Linux 客户端。
- `luci-app-openrung`：中文 LuCI 管理界面。
- 使用 procd 管理后台服务并配置开机启动和进程异常重启。
- 默认使用无 TUN 的本地代理模式。
- LuCI 状态检查实际 TCP 监听地址/端口，并区分进程状态与监听状态。
- PassWall 联动检查会在检测前后恢复原有运行状态。
- 每次构建记录打包仓库与上游源码的精确 commit，并随包提供 `SOURCE-INFO.txt`、许可证及第三方声明文件。

## 运行验收清单

1. LuCI 状态栏显示实际监听地址和端口。
2. `ubus call service list '{"name":"openrung"}'` 显示服务实例正在运行。
3. `ss -lntp` 或 `netstat -lntp` 显示配置端口正在监听。
4. 修改端口后，旧端口停止监听，新端口开始监听。
5. 重启路由器后服务能够自动启动。
6. 使用本地代理完成实际网络访问，确认远端连接可用。

**构建验证不等于所有实体设备安装验证。** 设备最终是否可用，还取决于固件差异、依赖、网络环境和实际运行测试。

## 相关链接

- [v1.1.0 正式版下载](https://github.com/mengxianbo/openwrt-openrung/releases/latest)
- [七固件完整安装与卸载说明](./七固件安装使用说明.md)
- [GitHub Actions 构建记录](https://github.com/mengxianbo/openwrt-openrung/actions)
- [问题反馈](https://github.com/mengxianbo/openwrt-openrung/issues)

---

<div align="center">

**⚡ OPENWRT × OPENRUNG — BUILT FOR THE COMMUNITY**

[⭐ Star this project](https://github.com/mengxianbo/openwrt-openrung) · [View Repository](https://github.com/mengxianbo/openwrt-openrung)

</div>


## 正式版发布与验收

正式版发布工作流为 `.github/workflows/publish-unified-release.yml`，只在 GitHub Actions 手动触发。它会检查同一 main 提交的 x86_64 SDK、ARM IPK、ARM APK 三组构建均成功，再组装资产、核对兼容清单、重新生成并验证三份 SHA256 清单，最后创建独立的 Draft Release。默认新标签为 `openrung-x86_64-universal-v1.2.0`，可在触发时指定其他未使用的版本标签。

**该工作流只创建草稿，不会自动发布，也不会修改 v1.1.0。** 完成实际 OpenWrt/iStoreOS 设备的安装、升级、卸载验证并审核草稿资产后，再由维护者在 GitHub Releases 页面点击 Publish release。CI 构建通过不等于实体设备实测通过。
