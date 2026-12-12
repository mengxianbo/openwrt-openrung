# OpenRung 通用版 9.9.9.1 安装、升级与故障排查指南

## 一、版本与默认安装来源

| 项目 | 统一配置 |
|---|---|
| 项目名称 | OpenRung 通用版 |
| 正式版本 | 9.9.9.1 |
| 正式版本标签 | `openrung-universal-v9.9.9.1` |
| GitHub 仓库 | `mengxianbo/openwrt-openrung` |
| 默认分支 | `main` |
| 默认安装脚本 | `https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh` |
| 正式发布页 | `https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1` |

所有受支持目标统一使用 `main` 分支中的安装脚本。安装脚本固定面向 9.9.9.1 正式版，不会自动选择旧版、实验分支或 Actions 临时构建产物。

## 二、执行前准备

1. 确认设备运行的是 OpenWrt 系列固件；本项目不支持 Debian 或 Ubuntu。
2. 使用 SSH 登录设备。
3. 使用 `root` 账户，或确认当前账户具有安装软件包和管理系统服务的权限。
4. 确认设备可以访问 GitHub，并且系统时间、DNS 和网络连接正常。
5. 如果设备上已经有重要配置或自定义数据，升级或重新安装前先自行备份。

## 三、统一一键安装命令

**首次安装、日常升级和重新部署均使用同一条命令。**

请在 OpenWrt SSH 终端中完整复制并执行：

```sh
rm -f /tmp/openrung-install.sh && \
wget -O /tmp/openrung-install.sh \
https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && \
sh /tmp/openrung-install.sh
```

请不要只复制其中一行，也不要删除命令中的 `&&`。如果希望粘贴为单行，等价命令如下：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && sh /tmp/openrung-install.sh
```

### 命令执行顺序

| 顺序 | 命令 | 作用 |
|---|---|---|
| 1 | `rm -f /tmp/openrung-install.sh` | 清除旧的临时安装脚本，避免误执行旧文件 |
| 2 | `wget -O /tmp/openrung-install.sh ...` | 从 GitHub 的 `main` 分支下载当前统一安装脚本 |
| 3 | `sh /tmp/openrung-install.sh` | 执行下载完成的脚本，开始自动检测和安装 |

使用 `&&` 串联步骤，意味着只有前一步成功才会执行下一步。如果下载失败，Shell 不会继续执行安装步骤。

### 三种使用场景

- **首次安装：** 设备尚未安装 OpenRung，直接执行统一命令。
- **升级：** 设备已安装 OpenRung，仍执行同一命令，不需要自行查找升级包。
- **重新部署：** 需要重新安装时使用同一入口；操作前请先备份需要保留的配置和数据。

## 四、安装器自动识别与软件包选择

安装器根据设备实际报告的信息选择软件包，不应仅凭 CPU 商品名称或设备型号手动猜测架构。

| 设备目标 | 原生包管理器 | 软件包格式 | OpenWrt 软件包 ABI |
|---|---|---|---|
| x86_64 | opkg | IPK | x86_64 |
| x86_64 | apk-tools v3 | APKv3 | x86_64 |
| ARM64 | opkg | IPK | aarch64_generic |
| ARMv7 | opkg | IPK | arm_cortex-a15_neon-vfpv4 |
| ARMv5 | opkg | IPK | arm_xscale |

安装器会检测系统架构、包管理器及 ABI，并为匹配目标选择相应正式包和 SHA256 校验清单。若系统类型、架构、包管理器或 ABI 不匹配，应停止安装，不要手动替换成其他目标的软件包。

### 明确不支持的目标

- ARMv6。
- 大端 ARM。
- ARM APKv3。
- Debian、Ubuntu。
- 未纳入构建矩阵、未完成对应适配的未知 ABI 或第三方固件组合。

## 五、下载、校验与安装安全流程

统一安装流程遵循以下顺序：

1. 读取设备系统信息和软件包架构。
2. 判断系统使用的原生包管理器。
3. 匹配正式发布中的目标软件包。
4. 下载对应 SHA256 校验清单。
5. 对下载的软件包执行 SHA256 校验。
6. 校验成功且目标匹配后，才调用系统包管理器安装。
7. 安装过程出现错误时停止并输出错误信息，供后续排查。

**安全要求：** 校验失败、文件不完整、架构不匹配或依赖不满足时，不要强制继续。不要混装 IPK 与 APKv3，也不要将其他架构的包用于当前设备。

## 六、安装完成后的服务检查

安装结束后，执行以下命令检查服务状态：

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

各命令用途：

- `enable`：设置 OpenRung 服务随系统启动。
- `restart`：重新启动 OpenRung 服务。
- `status`：查看服务状态。
- `ubus`：查看系统服务管理器记录的 OpenRung 服务信息。
- `ss`：检查本地代理端口是否正在监听。
- `logread`：查看最近的 OpenRung 运行日志。

OpenRung 的本地 SOCKS5 地址固定为：

```text
127.0.0.1:44025
```

**注意：** 端口正在监听不等于远端节点已经连通，也不等于代理请求、DNS 或 PassWall 绕行已经通过实际验证。必须进一步发起真实网络请求进行验收。

## 七、正式版生产网络行为

安装和升级不得改变以下生产约束：

1. SOCKS5 监听地址固定为 `127.0.0.1:44025`。
2. SO_MARK 固定为 `0x4f52`；设置失败必须 fail-closed。
3. OpenRung 自身出站连接绕过 PassWall，避免流量回环。
4. 保留现有 IPv4、IPv6 和 DNS 处理行为。
5. 不擅自修改用户网关、DHCP、防火墙、NAT、默认路由或代理隔离逻辑。
6. 统一安装入口的更新不等于 UI 更新；独立 UI 分支不会自动并入正式版本。

## 八、当前构建与验收说明

当前构建目标包括 x86_64 IPK/APKv3、ARM64 IPK、ARMv7 IPK 和 ARMv5 IPK。

x86_64 IPK/APKv3 属于 9.9.9.1 正式发布资产。ARM 目标已经完成 CI 软件包构建及安装器契约检查，但 CI 成功不能替代实体机或虚拟机上的完整运行验收。对每个具体固件和设备组合，仍需分别验证安装、升级、卸载、重装、服务启动、真实代理访问、IPv4/IPv6、DNS 和 PassWall 绕行等项目。

不能将“成功编译”或“自动化检查通过”表述为“所有设备均已完成真机验收”。

## 九、常见故障排查

### 1. 无法下载安装脚本

检查网络、DNS、系统时间及 GitHub 访问情况。可以先单独执行：

```sh
wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh
```

确认下载成功后，再按统一命令执行。不要在下载失败时运行目录中遗留的旧脚本。

### 2. 提示架构或 ABI 不支持

收集以下信息：

```sh
ubus call system board
opkg print-architecture 2>/dev/null
command -v opkg
command -v apk
uname -m
```

将完整输出和安装器错误信息一并用于判断。不要通过修改架构检测结果或强制安装其他平台软件包来绕过限制。

### 3. 安装成功但服务无法启动

执行：

```sh
/etc/init.d/openrung status
logread -e openrung | tail -100
ubus call service list '{"name":"openrung"}'
```

检查服务日志、依赖和系统环境。请保留完整报错，不要先删除日志或反复覆盖安装，以免影响定位。

### 4. 端口 44025 没有监听

执行：

```sh
/etc/init.d/openrung restart
sleep 2
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

如果仍未监听，请提供命令输出、设备架构和固件版本。

### 5. 端口已监听但代理访问失败

端口监听只代表本地监听状态。还需要检查远端节点连通性、DNS 解析、实际 SOCKS5 请求、SO_MARK 设置结果以及 PassWall 绕行情况。不要仅凭端口存在就认定代理已经可用。

## 十、正式发布文件

正式版本及其软件包、校验清单均以以下页面为准：

https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.1

建议普通用户优先使用本指南的统一在线安装命令。只有在需要人工审计或离线部署时，才从正式发布页手动选择对应架构的软件包，并核对同一发布版本中的 SHA256 清单。

---

**统一原则：所有受支持的 OpenWrt 目标使用同一个安装入口、同一条安装命令；由安装器自动识别架构、包管理器和 ABI，匹配正式包并校验后安装。**
