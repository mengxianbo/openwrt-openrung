# OpenRung Universal 5.6.5 发布与安装说明

> **正式版已发布并核实。** GitHub Release `openrung-universal-v5.6.5` 已发布，三个附件均已上传；下方下载地址和校验值对应本次正式 Release。

## 1. 发布信息

- Release 标题：OpenRung Universal 5.6.5
- Tag：`openrung-universal-v5.6.5`
- 客户端包版本：`5.6.5-r1`
- LuCI 包版本：`5.6.5-r1`
- 目标固件：官方 OpenWrt 24.10.8
- CPU 架构：x86_64 / amd64
- 包格式与包管理器：IPK / opkg
- SDK：官方 OpenWrt 24.10.8 x86_64 SDK（GCC 13.3.0 / musl）
- 上游生产源码基线：OpenRung v1.2.6+515
- 上游固定提交：`9240c6aa1224dc39f998dbcd45a8f7974b1973c1`

本版本仅提供 OpenWrt 24.10.8 x86_64 目标包，不是跨架构通用安装包，也不包含 ARM、ARM64、APK 或其他固件版本构建。

## 2. 发布附件

Release 页面：
https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5

预期附件文件名：

- `openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk`
- `luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk`
- `SHA256SUMS`

正式 Release 已核实（2026-12-11 发布），附件状态均为 uploaded。以下 SHA-256 与 Release 附件一致：

| 文件 | SHA-256 |
|---|---|
| `openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk` | `596afe5027bf66218f7f96a8335034de375f597c74bfb812bc4a5ce64e2d7050` |
| `luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk` | `2e9248976e29fa55452ac28eb4a4188d634f672a2a0e94be3908b4fcedc319a1` |
| `SHA256SUMS` | `ba61b146264e20e27336587ee3787e700e20383acb3924d2c0f31068968cbd8b` |

附件必须来自上述 5.6.5 Release，不要把旧版本或 GitHub Actions 的临时 Artifact 当作正式 Release 附件。

## 3. 适配环境与边界

### 支持目标

| 项目 | 要求 |
|---|---|
| 固件发行版 | 官方 OpenWrt |
| 固件版本 | 24.10.8 |
| CPU | x86_64 / amd64 |
| 包管理器 | opkg |
| 包格式 | IPK |
| 客户端包架构 | x86_64 |
| LuCI 包架构 | all |
| 权限 | root |

主路由、旁路由、PVE LXC、x86_64 实体机在满足上述固件版本、CPU ABI 和 opkg 条件时，使用同一组 IPK。部署角色本身不产生不同的软件包。

### 不属于本版本支持范围

- ARM、ARM64、ARMv7、其他非 x86_64 架构
- OpenWrt 23.05、24.10.3、其他 24.10.x 小版本、25.12
- ImmortalWrt、iStoreOS、LEDE、KWRT、X-WRT 等衍生发行版
- APK / apk 包管理器系统
- 非 OpenWrt Linux 发行版

不要仅凭 CPU 是 x86_64 就判断兼容；必须同时核对固件发行版、版本、包管理器和架构。

## 4. 安装前检查

在设备 SSH 终端以 root 执行：

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
command -v opkg
```

确认结果对应官方 OpenWrt 24.10.8、`x86_64`，并且系统具有 `opkg`。不满足时停止安装，不要强制安装 IPK。

## 5. 下载与安装正式版

在目标设备执行以下命令。下载地址使用 GitHub Release 的正式附件：

```sh
cd /tmp
TAG="openrung-universal-v5.6.5"
BASE="https://github.com/mengxianbo/openwrt-openrung/releases/download/$TAG"

wget -O openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk \
  "$BASE/openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk"

wget -O luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk \
  "$BASE/luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk"

wget -O SHA256SUMS "$BASE/SHA256SUMS"

sha256sum -c SHA256SUMS

opkg install ./openrung-client_5.6.5-r1_openwrt-24.10.8_x86_64.ipk \
             ./luci-app-openrung_5.6.5-r1_openwrt-24.10.8_all.ipk
```

只有在 `sha256sum -c SHA256SUMS` 全部显示 `OK` 后才继续安装。若下载失败、校验失败或 opkg 报告依赖/架构不匹配，应停止，不要使用 `--force-depends` 或 `--force-architecture` 绕过检查。

## 6. 启动与运行检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

LuCI 页面刷新后应能看到 OpenRung 管理页面。端口监听仅代表本地 SOCKS5 服务已监听，不等于远端连接或代理访问一定成功；实际联网需要另行通过 SOCKS5 进行验证。

## 7. 生产网络行为与固定参数

- 本机 SOCKS5：`127.0.0.1:44025`，固定端口，不提供端口自定义。
- PassWall：OpenRung 自身出站连接需要绕过 PassWall，避免在 PassWall `localhost_proxy=1` 时形成代理回环。
- Socket 标记：`SO_MARK=0x4f52`（十进制 20306）。
- SO_MARK 保护失败时采用 fail-closed：拒绝建立未受保护的连接。
- 保留现有独立 DNS 处理及 DNS 缓存逻辑。
- 不主动修改用户网关、DHCP、NAT、默认路由或系统网络拓扑。
- PassWall 隔离规则仅针对 OpenRung 自身管理的规则进行维护；卸载时不应清理用户其他规则。

## 8. 升级

先备份配置，再按第 5 节下载并校验 5.6.5 的两个 IPK，然后执行安装命令：

```sh
[ -f /etc/config/openrung ] && cp -a /etc/config/openrung /root/openrung.config.backup
```

安装完成后：

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
```

升级前建议保留配置备份。不要将其他固件版本或其他架构的包覆盖安装到当前系统。

## 9. 卸载

```sh
[ -f /etc/config/openrung ] && cp -a /etc/config/openrung /root/openrung.config.backup
/etc/init.d/openrung stop
/etc/init.d/openrung disable
opkg remove luci-app-openrung openrung-client
```

确认不再需要后，再自行删除配置文件和备份。卸载前不要手动清空整套防火墙规则。

## 10. 已知验证范围

- 5.6.5 CI 构建目标：官方 OpenWrt 24.10.8 x86_64 SDK。
- GitHub Release：已成功创建并公开发布，Tag：`openrung-universal-v5.6.5`；正式附件为两个 IPK 与 `SHA256SUMS`。
- Release 地址：https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v5.6.5
- CI 检查包元数据：客户端应为 `5.6.5-r1 / x86_64`，LuCI 应为 `5.6.5-r1 / all`。
- 用户已确认此前 24.10.8 基线在其设备上的功能验收成功。
- 版本号更新和打包工作流调整本身，不代表已对每一种主路由、旁路由、PVE LXC 和实体机组合分别完成实机测试。
- SOCKS5、SO_MARK、PassWall 隔离及 DNS 的既有生产逻辑按固定上游生产基线保留；本说明不宣称对未实际测试的环境作出兼容保证。

## 11. 构建记录

- GitHub Actions 工作流：`.github/workflows/universal-5.5.5-build.yml`
- 工作分支：`performance/video-startup-5.5.5`
- 生产源码固定提交：`9240c6aa1224dc39f998dbcd45a8f7974b1973c1`
- 构建/发布工作流提交：`7139c75b4d43f046b1d2ff91f86b934f88c9c22d`

工作流名称和分支路径仍保留历史的 5.5.5 字样；实际软件包版本与目标 Release 为 5.6.5。
