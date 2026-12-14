# OpenWrt 24.10.8 x86_64 安装与使用说明（OpenRung Universal 9.9.9.2）

本说明只适用于官方 OpenWrt 24.10.8 r29233-443ec4032a、x86_64/amd64、opkg/IPK。

## 1. 安装前确认（可选）

```sh
cat /etc/openwrt_release
uname -m
opkg print-architecture
command -v opkg
```

必须满足：`DISTRIB_ID=OpenWrt`、`DISTRIB_RELEASE=24.10.8`、CPU `x86_64`、opkg 声明 `x86_64`。不符合时安装器会拒绝安装。

## 2. 一键安装

以 root 登录目标设备，执行以下命令：

```sh
rm -f /tmp/openrung-install.sh && wget -O /tmp/openrung-install.sh https://github.com/mengxianbo/openwrt-openrung/raw/refs/heads/main/install.sh && sh /tmp/openrung-install.sh
```

该命令会先删除本机旧安装脚本，再从仓库 main 分支重新下载当前安装脚本并执行，避免误用之前下载的旧脚本。安装器固定从 GitHub 正式标签 `openrung-universal-v9.9.9.2` 获取软件包和 SHA256 清单，按设备实际架构与包管理器选择正确文件，先校验再安装。x86_64 opkg 使用 IPK；OpenWrt 25.12 apk-tools v3 使用 APKv3。无需手动下载、解压或指定版本；不存在对应资产或摘要校验失败时会停止。

如果 `kenzo`、`small` 等可选软件源更新失败，但 `core`、`base`、`luci`、`packages` 核心官方源均更新成功，安装器会输出警告并继续安装；核心官方源更新失败时会停止。

## 3. 四种部署环境

主路由、旁路由、PVE LXC、x86_64 实体机使用同一个客户端 IPK 与 LuCI IPK。部署角色不改变 CPU ABI，不需要分别编译或下载不同包。

## 4. 固定代理端口与网络隔离

- SOCKS5：`127.0.0.1:44025`，不可配置。
- VLESS TCP、UDP 打洞 Socket：`SO_MARK=0x4f52`（十进制 20306）。
- DNS 环境变量由 `/etc/init.d/openrung` 传递。
- SO_MARK 失败时拒绝建立未保护连接。
- 只在 PassWall 的两个 OUTPUT 链添加带专属 comment 的 `meta mark 0x4f52 return` 规则，自动恢复；不修改网关、DHCP、NAT 或策略路由，也不停止 PassWall。卸载时只清理由 OpenRung 自己添加的规则。

## 5. 启动与检查

```sh
/etc/init.d/openrung enable
/etc/init.d/openrung restart
/etc/init.d/openrung status
ubus call service list '{"name":"openrung"}'
ss -lntp | grep ':44025'
logread -e openrung | tail -100
```

监听端口存在不等于远端节点连通。还需通过 `127.0.0.1:44025` 进行实际 SOCKS5 访问测试。

## 6. 升级

再次执行第 2 节的同一条一键安装命令。opkg 会对已安装包进行原位升级，配置文件 `/etc/config/openrung` 应保留。升级后重复第 5 节检查。

## 7. 卸载

```sh
cp -p /etc/config/openrung /root/openrung.config.backup
/etc/init.d/openrung stop
/etc/init.d/openrung disable
opkg remove luci-app-openrung openrung-client
```

默认保留配置备份。确认不再需要后，才手动删除 `/etc/config/openrung` 和备份文件。

## 8. 不支持的目标

本文件中的安装与检查步骤针对 OpenWrt 24.10.8 x86_64 opkg/IPK。OpenRung Universal 9.9.9.2 另提供 x86_64 APKv3，以及 ARM64、ARMv7、ARMv5 opkg/IPK；具体支持范围以 [正式 Release](https://github.com/mengxianbo/openwrt-openrung/releases/tag/openrung-universal-v9.9.9.2) 和仓库兼容清单为准。

## 9. 验收边界

CI 负责验证 Go 单元测试、TCP/UDP Socket SO_MARK、Fail Closed、IPK 结构与校验、24.10.8 rootfs 安装和升级。CI 通过仍不等于四种真实部署环境均已实机验收；需要逐台验证服务、端口和实际网络访问。
