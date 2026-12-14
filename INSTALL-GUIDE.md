# OpenRung Universal 9.9.9.3 安装指南

**当前正式版：9.9.9.3（软件包版本 9.9.9.3-r1）。**

> **草稿分支测试说明：** 本文件当前位于未合并的 PR 分支，仅供代码审查。`issue_comment` 授权工作流必须先存在于默认分支才能响应审批评论；因此 PR 合并前不能完成真实审批/消费测试。不要在此阶段按本指南对生产设备安装，也不要创建 PAT。PR 合并并经仓库所有者明确批准后，才将下方 `REF` 改为 `main` 并开始受控集成测试。 本指南只介绍安装、升级、检查和卸载命令。安装前授权是新增的前置门禁；原有架构识别、包管理器识别、SHA256 校验、安装、版本核验和服务检查步骤保持不变。

## 1. 安装前准备

安装器需要以下命令行工具：

- `curl`：通过 HTTPS 安全访问私有 GitHub 仓库和 Release 资产。
- `openssl`（支持 Ed25519）：生成并使用本设备专属密钥。
- `jsonfilter`：解析 GitHub API 响应。
- `sha256sum`、`base64`：校验软件包并处理设备公钥。

OpenWrt 24.10 / opkg 可先执行：

```sh
opkg update
opkg install curl openssl-util jsonfilter
```

如果系统已具备这些命令，不需要重复安装。APK 系统请使用其原生包管理器安装对应工具包。

## 2. 一键安装 / 升级（私有仓库）

以 root 用户登录 OpenWrt，通过 SSH 执行下面整段命令。请使用辅助账号 **`jianxianapp`** 创建的 Personal Access Token (classic)。GitHub 当前不支持 Fine-grained PAT 用于访问由其他个人账号拥有、且你只是协作者的仓库。令牌不要发送给任何人，也不要粘贴到聊天窗口。

```sh
# OpenRung 私有仓库一键安装 / 升级（root 用户执行）
set -eu
umask 077
INSTALL_FILE="/tmp/openrung-install.sh"
AUTH_FILE="/tmp/openrung-device-auth.sh"
API_BASE="https://api.github.com/repos/mengxianbo/openwrt-openrung/contents"
REF="feature/device-auth-client" # PR 测试分支；PR 合并后改为 main
trap 'stty echo 2>/dev/null || true; unset GH_TOKEN 2>/dev/null || true; rm -f "$INSTALL_FILE" "$AUTH_FILE"' EXIT
trap 'exit 1' HUP INT TERM
printf "请输入 GitHub 辅助账号 jianxianapp 的 Fine-grained PAT（输入不回显）："
stty -echo
IFS= read -r GH_TOKEN
stty echo
printf "\n"
[ -n "$GH_TOKEN" ] || { echo "错误：未输入令牌。"; exit 1; }
fetch_private_file() {
    path="$1"
    output="$2"
    printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github.raw+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$GH_TOKEN" |
        curl --config - -fsS --connect-timeout 15 \
        "$API_BASE/$path?ref=$REF" -o "$output" || {
            echo "错误：无法读取私有仓库文件 $path"
            exit 1
        }
    test -s "$output" || { echo "错误：文件为空：$path"; exit 1; }
}
command -v curl >/dev/null 2>&1 || { echo "错误：请先安装 curl。"; exit 1; }
fetch_private_file "install.sh" "$INSTALL_FILE"
fetch_private_file "scripts/openrung-device-auth.sh" "$AUTH_FILE"
chmod 700 "$INSTALL_FILE" "$AUTH_FILE"
if printf '%s' "$GH_TOKEN" | sh "$INSTALL_FILE"; then
    RESULT=0
else
    RESULT=$?
fi
unset GH_TOKEN
rm -f "$INSTALL_FILE" "$AUTH_FILE"
exit "$RESULT"
```

创建令牌前，请确认 `jianxianapp` 已接受仓库邀请。个人账号拥有的私有仓库对协作者提供写入权限，GitHub 不提供该场景下的 Triage/只读协作者角色。

在辅助账号的 Settings → Developer settings → Personal access tokens → Tokens (classic) 中创建经典令牌，只勾选 **repo** scope。注意：经典 `repo` scope 权限范围较宽，会覆盖辅助账号自己拥有的私有仓库以及该账号可访问的私有仓库；它不能像 Fine-grained PAT 那样只限定到本仓库。建议专门使用没有其他私有仓库访问权限的辅助账号，并设置较短有效期。不要给主账号令牌，也不要把令牌发送给任何人。

令牌只用于辅助账号访问本私有仓库、创建授权 Issue/评论及读取私有 Release。令牌不会写入 UCI 或永久配置文件；安装器通过 curl 配置标准输入传递 Authorization 头，不把令牌放进 curl 命令行参数。安装结束后会清理临时安装脚本。

首次运行时，设备会在 `/etc/openrung/device-auth-ed25519.pem` 生成本机专属 Ed25519 私钥（权限 600）。该私钥用于证明后续消费请求来自同一设备，**不要删除、复制或分享该文件**。GitHub Issue 只记录公钥和指纹，不记录私钥。

## 3. 手机审批流程

1. 设备创建私有仓库中的授权 Issue，并显示请求链接。
2. 使用 GitHub 手机客户端打开该 Issue。
3. 确认是自己的设备请求后，由主账号评论 `APPROVE` 或 `REJECT`。
4. 设备收到主账号审批回执后，使用本机 Ed25519 私钥签署一次性消费挑战。
5. GitHub Actions 验证辅助账号身份、主账号审批身份、设备公钥指纹、设备签名、随机 nonce 和请求有效期；成功后生成 `CONSUMED` 回执。
6. 只有设备收到并验证机器人回执，才会继续下载和安装 OpenRung 9.9.9.3。

授权请求有效期为 10 分钟，一次性使用并绑定本机密钥。拒绝、超时、签名验证失败、GitHub API 不可用或回执不完整时，均默认禁止安装。重新安装或升级时需要重新审批；同一设备继续使用原有设备密钥。

## 4. 安装器执行内容

授权成功后，安装器仍固定使用正式标签 `openrung-universal-v9.9.9.3`，不会使用会变化的 `releases/latest`。它会检查 root 权限、OpenWrt 系统身份、CPU 架构、包管理器和包 ABI；下载当前设备对应的客户端包、LuCI 包及 SHA256 清单；校验通过后才安装。

opkg 系统会使用强制重装/降级参数，确保客户端和 LuCI 插件最终版本为 **`9.9.9.3-r1`**。apk-tools v3 系统安装对应 APKv3 包。任一架构检查、授权、文件下载、摘要校验、安装或版本核验失败，安装器都会停止。

## 5. 安装前检查（可选）

```sh
cat /etc/openwrt_release
uname -m
command -v opkg
command -v apk
opkg print-architecture 2>/dev/null
```

当前支持范围：

- x86_64 / amd64：opkg/IPK 或 apk-tools v3/APKv3。
- ARM64 / aarch64：opkg/IPK。
- ARMv7：opkg/IPK。
- ARMv5：opkg/IPK。

ARMv6、Big-endian ARM、ARM APKv3，以及未知或不匹配的包 ABI 不在当前支持范围。

## 6. 安装后检查

```sh
/etc/init.d/openrung status
opkg status openrung-client luci-app-openrung | grep -E '^(Package|Version):'
apk list -I 2>/dev/null | grep -E '^(openrung-client|luci-app-openrung)-'
ss -lntp 2>/dev/null | grep '127.0.0.1:44025' || netstat -lnt 2>/dev/null | grep '127.0.0.1:44025'
logread -e openrung | tail -n 80
```

预期版本为 `9.9.9.3-r1`，固定 HTTP / SOCKS5 mixed 代理地址为 `127.0.0.1:44025`。端口监听只证明本地服务启动，不代表远端节点连通；请再通过该地址执行真实代理访问测试。

## 7. 手动重启服务

```sh
/etc/init.d/openrung restart
/etc/init.d/openrung status
logread -e openrung | tail -n 80
```

## 8. 升级或重新安装

再次执行第 2 节的一键安装命令即可。每次安装或升级都需要新的 10 分钟授权审批。设备私钥保存在 `/etc/openrung/device-auth-ed25519.pem`，不要删除，否则设备指纹会改变并需要重新绑定。

升级前如需保留配置，可先备份：

```sh
cp -p /etc/config/openrung /root/openrung.config.backup
```

## 9. 卸载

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

卸载 OpenRung 软件包不会自动删除设备授权私钥。确认不再需要该设备身份后，才可手动删除 `/etc/openrung/device-auth-ed25519.pem`。

## 10. 正式版本

- 正式 Release：<https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.3>
- GitHub 仓库：<https://github.com/mengxianbo/openwrt-openrung>
