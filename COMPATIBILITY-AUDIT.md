# OpenRung 兼容性清单与安装器检测说明

> 本文件记录仓库构建矩阵和安装器当前支持范围。**本项目采用通用兼容性识别，不要求 Board Name / Model 精确命中白名单。**
>
> 机器可读清单：[`COMPATIBILITY-MANIFEST.json`](./COMPATIBILITY-MANIFEST.json)

## 1. 兼容性判断原则

- 兼容范围以实际构建工作流、Release 安装包、客户端 package ABI 和包管理器为依据。
- 不维护逐型号 Board Name / Model 白名单，也不因型号未列入清单而单独拒绝安装。
- 设备仍必须匹配 CPU 架构、软件包 ABI、包管理器和包格式；固件识别结果必须对应当前 Release 中真实存在的安装包。
- 安装器会对下载的安装包执行 SHA256 校验。缺少对应资产、校验记录或 ABI 不匹配时应停止，不能跨架构、跨格式强行安装。
- SDK target/subtarget 是构建来源信息，不是物理设备型号白名单，也不表示该 target 下所有设备都经过实机测试。
- “有对应构建包”不等于“已在每一台实体设备上完成安装和功能验证”。

## 2. 兼容范围摘要

| 平台类别 | CPU / ABI 范围 | 固件与构建来源 | 包管理器 / 格式 |
|---|---|---|---|
| x86_64 | x86_64 | OpenWrt 23.05.6、24.10.8、25.12.6、25.12-SNAPSHOT；ImmortalWrt 25.12.2；SDK target x86/64 | opkg/IPK 或 apk/APK，按固件版本对应 |
| ARM64 IPK | aarch64_generic、aarch64_armv8-a、aarch64_cortex-a53/a72/a76 | ARM ABI 独立构建 | opkg/IPK |
| ARM32 IPK | arm_cortex-a5/a7/a8/a9/a15 系列，以及对应列出的 VFP/NEON ABI | ARMv5 / ARMv6 / ARMv7 Go 指令集基线构建 | opkg/IPK |
| ARM64 APK | aarch64_generic | OpenWrt 25.12.6 SDK armsr/armv8 | apk/APK |
| ARM32 APK | arm_cortex-a15_neon-vfpv4 | OpenWrt 25.12.6 SDK armsr/armv7 | apk/APK |

完整 ABI、包名和校验文件映射见 [COMPATIBILITY-MANIFEST.json](./COMPATIBILITY-MANIFEST.json)。

## 3. x86_64 构建矩阵

| 固件 | 版本 | SDK target/subtarget | 包格式 | 客户端包架构 |
|---|---|---|---|---|
| OpenWrt | 25.12-SNAPSHOT | x86/64 | APK | x86_64 |
| OpenWrt | 25.12.6 | x86/64 | APK | x86_64 |
| OpenWrt | 24.10.8 | x86/64 | IPK | x86_64 |
| ImmortalWrt | 25.12.2 | x86/64 | APK | x86_64 |
| OpenWrt | 23.05.6 | x86/64 | IPK | x86_64 |
| LEDE | 23.05（历史资产标签，未声明精确构建修订） | 构建元数据未声明 | IPK | x86_64 |
| iStoreOS | Release 历史资产，未声明精确固件版本 | 构建元数据未声明 | APK | x86_64 |
| KWRT | Release 历史资产，未声明精确固件版本 | 构建元数据未声明 | APK | x86_64 |
| X-WRT | Release 历史资产，未声明精确固件版本 | 构建元数据未声明 | APK | x86_64 |

LEDE、iStoreOS、KWRT、X-WRT 已作为历史 x86_64 Release 资产纳入机器可读清单；其当前工作流未声明精确 SDK 版本/target，因此清单明确标注为历史资产，不能虚构构建来源。安装时仍以安装器识别分支、包格式、实际 Release 资产和 SHA256 清单为准。

## 4. ARM 构建矩阵

### ARM64 IPK

- `aarch64_generic`
- `aarch64_armv8-a`
- `aarch64_cortex-a53`
- `aarch64_cortex-a72`
- `aarch64_cortex-a76`

### ARM32 IPK

- `arm_cortex-a5`
- `arm_cortex-a5_neon-vfpv4`
- `arm_cortex-a7`
- `arm_cortex-a7_neon-vfpv4`
- `arm_cortex-a8_vfpv3`
- `arm_cortex-a9`
- `arm_cortex-a9_neon`
- `arm_cortex-a9_vfpv3`
- `arm_cortex-a9_vfpv3-d16`
- `arm_cortex-a15_neon-vfpv4`
- `arm_arm1176jzf-s_vfp`
- `arm_mpcore_vfp`
- `arm_arm926ej-s`
- `arm_xscale`

### ARM APK

- ARM64：OpenWrt 25.12.6，SDK target `armsr/armv8`，ABI `aarch64_generic`。
- ARM32：OpenWrt 25.12.6，SDK target `armsr/armv7`，ABI `arm_cortex-a15_neon-vfpv4`。

注意：ARM APK 只覆盖以上两个明确 ABI；其他 ARM ABI 请使用有对应资产的 IPK 构建，不能将 IPK 与 APK 混用。

## 5. 安装器检测与安全边界

| 检测项目 | 处理方式 |
|---|---|
| 固件品牌 / 版本 | 读取系统实际信息，按安装器支持的固件分支选择对应包 |
| CPU 架构 | 使用 `uname -m` 识别平台类别 |
| 软件包 ABI | 使用 `apk --print-arch` 或 `opkg print-architecture` 识别实际 ABI |
| 包管理器 | 识别 `apk` 或 `opkg` |
| 包格式 | apk 对应 APK；opkg 对应 IPK |
| Board Name / Model | 可作为诊断信息，不做精确白名单匹配 |
| Release 资产 | 下载前后检查所选包及校验文件是否存在 |
| SHA256 | 安装前校验客户端和 LuCI 包摘要 |

以下情况必须停止安装：

1. CPU 架构不在当前构建范围内。
2. 包管理器与所选包格式不一致。
3. 系统报告的 ABI 没有对应客户端构建包。
4. Release 中缺少客户端包、LuCI 包或 SHA256 记录。
5. SHA256 校验失败。
6. 固件身份无法可靠识别，或当前正式版没有对应安装资产。

不会因 Board Name / Model 未列入清单而单独拒绝安装；但这不等于绕过 ABI、包格式、固件识别和校验。

## 6. 设备侧信息采集（可选诊断）

下面命令只读取信息，不修改系统：

```sh
echo '===== Firmware release ====='
cat /etc/openwrt_release 2>/dev/null || true
echo '===== OS release ====='
cat /etc/os-release 2>/dev/null || true
echo '===== CPU ====='
uname -m
echo '===== Board / Model (diagnostic only) ====='
ubus call system board 2>/dev/null || true
cat /tmp/sysinfo/board_name 2>/dev/null || true
cat /tmp/sysinfo/model 2>/dev/null || true
echo '===== Package manager ====='
command -v apk || true
command -v opkg || true
echo '===== APK ABI ====='
apk --print-arch 2>/dev/null || true
echo '===== OPKG ABI ====='
opkg print-architecture 2>/dev/null || true
```

## 7. Release 资产自动核验

`.github/workflows/x86_64-compatibility-matrix.yml` 已统一针对 `openrung-x86_64-universal-v1.1.0` 检查 x86_64 固件包，覆盖 OpenWrt 23.05.6、24.10.8、25.12.6、25.12-SNAPSHOT、ImmortalWrt 25.12.2，以及 LEDE、iStoreOS、KWRT、X-WRT 历史资产。检查包括资产下载、GitHub Release API 中每个资产的 SHA256 digest、APK/IPK 容器格式及 IPK Architecture 元数据。这样不会依赖并不覆盖所有旧版资产的单一 SHA256SUMS 文件。

## 8. 当前正式版说明

安装器从 GitHub `/releases/latest` 获取最新稳定正式版，不再固定 v1.1.0 标签；实际可安装范围仍以最新 Release 中存在的客户端包、LuCI 包、ABI 和 SHA256 校验记录为准。本兼容清单用于汇总构建目标和安装包范围，不把 v1.1.0 描述为逐设备型号验证版，也不声称所有列出的设备均已实机测试。

一键安装入口：

```sh
rm -f /tmp/openrung-install.sh
wget -O /tmp/openrung-install.sh https://github.com/mengxianbo/openwrt-openrung/releases/latest/download/install.sh
chmod 755 /tmp/openrung-install.sh
sh /tmp/openrung-install.sh
```

- 完整中文安装/升级/卸载说明：[`七固件安装使用说明.md`](./七固件安装使用说明.md)
- 机器可读兼容清单：[`COMPATIBILITY-MANIFEST.json`](./COMPATIBILITY-MANIFEST.json)
- 项目首页：[`README.md`](./README.md)
