# OpenRung Universal 9.9.9.2 安装指南

**当前正式版：9.9.9.2。** x86_64 + ARM 使用统一安装器；安装器自动识别 CPU 架构和原生包管理器，选择匹配的软件包并校验 SHA256。

## 一键安装 / 升级

以 root 用户在 OpenWrt 设备上执行：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && sh /tmp/openrung-install.sh
```

无 wget 时使用 curl：

```sh
curl -fL --retry 3 https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh -o /tmp/openrung-install.sh && sh /tmp/openrung-install.sh
```

安装器固定从正式标签 `openrung-universal-v9.9.9.2` 下载软件包和 SHA256 清单，不使用会变化的 `releases/latest`。安装前会检查 OpenWrt 身份、CPU、包管理器及包 ABI；校验失败或架构不匹配时停止安装。

## 自动识别范围

- x86_64 / amd64：opkg 使用 IPK；apk-tools v3 使用 APKv3。
- ARM64 / aarch64_generic：opkg / IPK。
- ARMv7 / arm_cortex-a15_neon-vfpv4：opkg / IPK。
- ARMv5 / arm_xscale：opkg / IPK。

ARMv6、Big-endian ARM、未知 opkg ABI，以及 ARM APKv3 当前不在支持范围。

## 安装后检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ss -lntp | grep ':44025'
logread -e openrung | tail -80
```

检测到 127.0.0.1:44025 监听只证明本地代理端口已启动，不代表远端节点连通；仍需进行真实代理访问测试。

## 版本与历史资产

9.9.9.2 正式 Release：<https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.2>

9.9.9.1 的标签及 Release 附件保留不变。
