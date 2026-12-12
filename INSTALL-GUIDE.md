# OpenRung Universal 9.9.9.1 安装指南

**统一正式版：x86_64 + ARM。** 所有支持设备使用同一条命令；安装器自动识别 CPU 架构和原生包管理器，选择匹配的软件包并校验 SHA256。

## 一键安装 / 升级

```sh
rm -f /tmp/openrung-universal-install.sh && wget -O /tmp/openrung-universal-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/openrung-universal-v9.9.9.1/install.sh && sh /tmp/openrung-universal-install.sh
```

## 自动识别范围

- x86_64 / amd64：opkg 使用 IPK；apk-tools v3 使用 APKv3。
- ARM64 / aarch64_generic：opkg / IPK。
- ARMv7 / arm_cortex-a15_neon-vfpv4：opkg / IPK。
- ARMv5 / arm_xscale：opkg / IPK。

ARMv6、Big-endian ARM、未知 opkg ABI，以及 ARM APKv3 当前不在支持范围。安装器遇到不匹配或无法确认的架构会停止，不会强行安装。

## 安装后检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ss -lntp | grep ':44025'
logread -e openrung | tail -80
```

检测到 127.0.0.1:44025 监听只证明本地 SOCKS5 端口已启动，不代表远端节点连通；仍需进行真实代理请求、IPv4/IPv6、TCP/UDP SO_MARK、PassWall 防回环和重启回归测试。

旧版 9.9.9 Release 保留不动。9.9.9.1 是合并 x86_64 与 ARM 资产的新统一发布。
