# OpenRung Universal 9.9.9.2 安装指南

**当前正式版：9.9.9.2（软件包版本 9.9.9.2-r1）。** 本指南只介绍安装、升级、检查和卸载命令，不列出仓库目录或源代码文件说明。

## 1. 一键安装 / 升级（推荐）

以 root 用户登录 OpenWrt，通过 SSH 执行下面整段命令。安装器会自动识别 CPU 架构和原生包管理器，下载对应软件包并校验 SHA256：

```sh
INSTALL_URL="https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh"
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

安装器固定使用正式标签 `openrung-universal-v9.9.9.2`，不会使用会变化的 `releases/latest`。它会检查 root 权限、OpenWrt 系统身份、CPU 架构、包管理器和包 ABI；下载当前设备对应的客户端包、LuCI 包及 SHA256 清单；校验通过后才安装。

opkg 系统会使用强制重装/降级参数，确保客户端和 LuCI 插件最终版本为 **`9.9.9.2-r1`**。apk-tools v3 系统安装对应 APKv3 包。任一架构检查、文件下载、摘要校验、安装或版本核验失败，安装器都会停止并输出错误。

## 2. 最简一行命令

wget：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh && chmod 755 /tmp/openrung-install.sh && sh /tmp/openrung-install.sh
```

curl：

```sh
rm -f /tmp/openrung-install.sh && curl -fL --retry 3 --connect-timeout 15 https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh -o /tmp/openrung-install.sh && chmod 755 /tmp/openrung-install.sh && sh /tmp/openrung-install.sh
```

## 3. 安装前检查（可选）

```sh
# 系统版本与发行版
cat /etc/openwrt_release

# CPU 架构
uname -m

# 检查包管理器
command -v opkg
command -v apk

# opkg 系统：查看系统声明的包架构
opkg print-architecture 2>/dev/null
```

当前支持范围：

- x86_64 / amd64：opkg/IPK 或 apk-tools v3/APKv3。
- ARM64 / aarch64：opkg/IPK。
- ARMv7：opkg/IPK。
- ARMv5：opkg/IPK。

ARMv6、Big-endian ARM、ARM APKv3，以及未知或不匹配的包 ABI 不在当前支持范围。

## 4. 安装后检查

```sh
# 查看服务状态
/etc/init.d/openrung status

# opkg 系统：确认两个软件包版本
opkg status openrung-client luci-app-openrung | grep -E '^(Package|Version):'

# apk 系统：确认两个软件包版本
apk list -I 2>/dev/null | grep -E '^(openrung-client|luci-app-openrung)-'

# 查看代理监听
ss -lntp 2>/dev/null | grep '127.0.0.1:44025' || netstat -lnt 2>/dev/null | grep '127.0.0.1:44025'

# 查看最近日志
logread -e openrung | tail -n 80
```

预期版本为 `9.9.9.2-r1`，固定 HTTP / SOCKS5 mixed 代理地址为 `127.0.0.1:44025`。端口监听只证明本地服务启动，不代表远端节点连通；请再通过该地址执行真实代理访问测试。

## 5. 手动重启服务

```sh
/etc/init.d/openrung restart
/etc/init.d/openrung status
logread -e openrung | tail -n 80
```

## 6. 升级或重新安装

再次执行第 1 节的一键安装命令即可。安装器会重新下载并校验 9.9.9.2 正式版软件包，opkg 路径会强制重装/降级到 `9.9.9.2-r1`。升级前如需保留配置，可先备份：

```sh
cp -p /etc/config/openrung /root/openrung.config.backup
```

升级后重新执行第 4 节检查。

## 7. 卸载

先备份配置，再停止并禁用服务：

```sh
cp -p /etc/config/openrung /root/openrung.config.backup
/etc/init.d/openrung stop
/etc/init.d/openrung disable
```

opkg / IPK 系统：

```sh
opkg remove luci-app-openrung openrung-client
```

apk-tools v3 / APKv3 系统：

```sh
apk del luci-app-openrung openrung-client
```

卸载后确认软件包已移除：

```sh
# opkg
opkg list-installed | grep -i openrung

# apk
apk info | grep -i openrung
```

配置备份位于 `/root/openrung.config.backup`。确认不再需要配置后，再自行删除备份文件。

## 8. 正式版本

- 正式 Release：<https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.2>
- 安装器：<https://raw.githubusercontent.com/mengxianbo/openwrt-openrung/main/install.sh>
- GitHub 仓库：<https://github.com/mengxianbo/openwrt-openrung>
