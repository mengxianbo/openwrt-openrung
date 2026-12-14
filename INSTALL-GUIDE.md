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

## 2. 一键安装 / 升级（GitHub App Device Flow）

> **当前仍为 Draft PR 测试方案。** GitHub App 尚未由仓库所有者创建、配置和安装；公开 Bootstrap 也尚未发布到独立公开仓库。此阶段不要在生产设备运行，不要输入任何 PAT。

最终入口将是独立公开仓库中的 Bootstrap 脚本。Bootstrap 只负责：
1. 请求 GitHub App Device Flow 验证码。
2. 引导用户使用专用辅助账号 `jianxianapp` 完成 GitHub 授权。
3. 将 Device Flow 令牌限制到 OpenRung 仓库 ID `1466166265`，并校验登录用户 ID 为 `180074037`。
4. 使用短期用户访问令牌读取私有仓库中的 `install.sh` 和设备授权客户端。
5. 将令牌通过标准输入交给私有安装器，不写入命令行参数、UCI 或永久文件。

GitHub App 用户访问令牌的权限是 App 权限与授权用户权限的交集；Device Flow 支持通过 `repository_id` 进一步限制到单一仓库。默认用户令牌有效期为 8 小时。本项目不请求 `offline_access`，不保存 refresh token；每次安装重新授权。详见 [GitHub 官方 Device Flow 文档](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app)。

**正式启用前必须完成的 GitHub App 设置：**
- App 归属：主账号 `mengxianbo`。
- 启用 Device Flow。
- Repository permissions：`Contents: Read-only`、`Issues: Read and write`、`Metadata: Read-only`。
- 不授予 Actions、Administration、Contents write、Pull requests write 等权限。
- 仅安装到 `mengxianbo/openwrt-openrung` 这一个私有仓库。
- 用户授权必须由 `jianxianapp` 完成；Bootstrap 会校验账号 ID，不接受其他账号。
- 公开 Bootstrap 仅包含 GitHub App Client ID（公开标识，不是密钥），不得包含 App 私钥、Client Secret、PAT 或任何长期凭证。

仓库所有者创建 App 后，需要把 App 的 Client ID 配置到公开 Bootstrap。Client ID 尚未提供，因此当前脚本不能实际完成 Device Flow。

## 3. 手机审批流程


1. 设备使用 Device Flow 获得的短期 GitHub App 用户令牌创建私有仓库授权 Issue，并显示请求链接。
2. 使用 GitHub 手机客户端打开该 Issue。
3. 确认是自己的设备请求后，由主账号评论 `APPROVE` 或 `REJECT`。
4. 设备收到主账号审批回执后，使用本机 Ed25519 私钥签署一次性消费挑战。
5. GitHub Actions 验证辅助账号身份、主账号审批身份、设备公钥指纹、设备签名、随机 nonce 和请求有效期；成功后生成 `CONSUMED` 回执。
6. 只有设备收到并验证机器人回执，才会继续下载和安装 OpenRung 9.9.9.3。

授权请求有效期为 10 分钟，一次性使用并绑定本机密钥。拒绝、超时、签名验证失败、GitHub API 不可用或回执不完整时，均默认禁止安装。重新安装或升级时需要重新审批；同一设备继续使用原有设备密钥。GitHub App 用户令牌不持久保存，过期或退出后重新执行 Device Flow。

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
