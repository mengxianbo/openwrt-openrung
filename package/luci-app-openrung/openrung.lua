local sys = require "luci.sys"

local m = Map("openrung", translate("OpenRung"),
    translate("开启服务后自动发现并连接可用节点；支持手动重新连接和按国家/地区指定连接。不修改系统 DNS、PassWall、防火墙、NAT 或默认路由。"))
local s = m:section(NamedSection, "main", "openrung", translate("服务设置"))
s.addremove = false

local enabled = s:option(Flag, "enabled", translate("启用服务"))
enabled.rmempty = false
enabled.default = "1"
enabled.description = translate("后台自动发现、连接和切换可用节点，无需手动选择。")

local dns_primary = s:option(Value, "dns_primary", translate("OpenRung 加密 DNS 主服务器 IP"))
dns_primary.datatype = "ipaddr"
dns_primary.rmempty = false
dns_primary.default = "1.1.1.1"
dns_primary.description = translate("服务 IP：1.1.1.1（可按需修改）") .. "<br/>" ..
    translate("实际 DoH URL：") .. "<code>https://cloudflare-dns.com/dns-query</code><br/>" ..
    translate("协议：HTTPS / TLS，端口 443；TLS Server Name：cloudflare-dns.com。此 IP 是 DoH 服务连接地址，不是明文 DNS 服务器地址。仅供 OpenRung 自身使用，不修改系统 DNS、DHCP 或 PassWall。")
dns_primary.description = translate("服务 IP：填写上方 IP") .. "<br/>" ..
    translate("实际 DoH URL：") .. "<code>https://cloudflare-dns.com/dns-query</code><br/>" ..
    translate("协议：HTTPS / TLS，端口 443；TLS Server Name：cloudflare-dns.com。此 IP 是 DoH 服务连接地址，不是明文 DNS 服务器地址。仅供 OpenRung 自身使用，不修改系统 DNS、DHCP 或 PassWall。")

local dns_secondary = s:option(Value, "dns_secondary", translate("OpenRung 加密 DNS 备用服务器 IP"))
dns_secondary.datatype = "ipaddr"
dns_secondary.rmempty = false
dns_secondary.default = "8.8.8.8"
dns_secondary.description = translate("服务 IP：填写上方 IP") .. "<br/>" ..
    translate("实际 DoH URL：") .. "<code>https://dns.google/dns-query</code><br/>" ..
    translate("协议：HTTPS / TLS，端口 443；TLS Server Name：dns.google。主服务器连接失败时自动切换；主服务器恢复后重新优先使用主服务器。")

local relay_country = s:option(Value, "relay_country", translate("指定节点国家/地区代码"))
relay_country.rmempty = true
function relay_country.validate(self, value)
    if value == "" or (#value == 2 and value:match("^[A-Za-z][A-Za-z]$")) then
        return value
    end
    return nil, translate("请输入两位 ISO 国家代码，例如 us、jp、sg。")
end
relay_country.description = translate("填写两位 ISO 国家代码，例如 us、jp、sg")

local reconnect = s:option(Button, "_reconnect", translate("手动重新连接"))
reconnect.inputtitle = translate("按当前选择重新连接")
reconnect.inputstyle = "apply"
reconnect.description = translate("保存上方节点条件后，重启 OpenRung 连接进程并重新建立上游连接；本地 SOCKS5 端口保持 127.0.0.1:44025。")
function reconnect.write(self, section)
    sys.call("/etc/init.d/openrung restart >/dev/null 2>&1 &")
end

local restart = s:option(Button, "_restart_service", translate("重启服务"))
restart.inputtitle = translate("重启 OpenRung 服务")
restart.inputstyle = "reload"
restart.description = translate("重新启动 OpenRung 服务；保留当前所有配置，不清除或更改任何设置。")
function restart.write(self, section)
    sys.call("/etc/init.d/openrung restart >/dev/null 2>&1 &")
end

local status = s:option(DummyValue, "_status", translate("运行状态"))
status.rawhtml = false
function status.cfgvalue()
    local listening = sys.call("awk 'NR > 1 && toupper($2) == \"0100007F:ABF9\" && $4 == \"0A\" { found=1 } END { exit(found ? 0 : 1) }' /proc/net/tcp >/dev/null 2>&1") == 0
    local process = sys.call("pidof openrung-client.bin >/dev/null 2>&1") == 0
    local recent = sys.exec("logread -e openrung 2>/dev/null | tail -n 4")
    if listening then return translate("HTTP / SOCKS5 混合代理已监听：127.0.0.1:44025") end
    if process then return translate("服务运行中，正在自动发现/连接节点；SOCKS5 尚未监听。") .. (recent or "") end
    if recent and recent ~= "" then return translate("服务未运行或正在等待自动重试：") .. recent end
    return translate("服务未运行。请开启服务，或执行 /etc/init.d/openrung restart。")
end

local mode = s:option(DummyValue, "_mode", translate("运行模式"))
mode.rawhtml = false
function mode.cfgvalue()
    return translate("HTTP / SOCKS5 混合本地代理（同一监听端口）")
end
mode.description = translate("HTTP CONNECT 与 SOCKS5 共用本地 mixed 入站，供 PassWall 等代理客户端接入。")

local endpoint = s:option(DummyValue, "_endpoint", translate("本地代理监听地址（HTTP / SOCKS5）"))
endpoint.rawhtml = false
function endpoint.cfgvalue() return "127.0.0.1:44025" end
endpoint.description = translate("固定回环监听；HTTP 和 SOCKS5 均使用此地址，不开放 LAN 访问。PassWall 请选择 SOCKS5。")

local log = s:option(DummyValue, "_log", translate("日志查看命令"))
log.rawhtml = false
function log.cfgvalue() return "logread -e openrung" end

return m
