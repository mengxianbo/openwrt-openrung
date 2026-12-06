local sys = require "luci.sys"

local m = Map("openrung", translate("OpenRung"),
    translate("开启服务后自动发现并连接可用节点；支持手动重新连接和按节点 ID、标签或国家/地区指定连接。不修改系统 DNS、PassWall、防火墙、NAT 或默认路由。"))
local s = m:section(NamedSection, "main", "openrung", translate("服务设置"))
s.addremove = false

local enabled = s:option(Flag, "enabled", translate("启用服务"))
enabled.rmempty = false
enabled.default = "1"
enabled.description = translate("后台自动发现、连接和切换可用节点，无需手动选择。")

local dns_primary = s:option(Value, "dns_primary", translate("OpenRung 独立 DNS 主服务器"))
dns_primary.datatype = "ipaddr"
dns_primary.rmempty = false
dns_primary.default = "1.1.1.1"
dns_primary.description = translate("仅供 OpenRung 自身查询使用；不会修改系统 DNS、DHCP 或 PassWall。")

local dns_secondary = s:option(Value, "dns_secondary", translate("OpenRung 独立 DNS 备用服务器"))
dns_secondary.datatype = "ipaddr"
dns_secondary.rmempty = false
dns_secondary.default = "8.8.8.8"
dns_secondary.description = translate("主 DNS 失败时自动切换；主 DNS 恢复后重新优先使用主 DNS。")

local relay_id = s:option(Value, "relay_id", translate("指定节点 ID"))
relay_id.rmempty = true
relay_id.description = translate("填写 OpenRung 上游提供的完整 relay ID。设置后优先使用该节点；与标签、国家/地区条件互斥。留空表示不使用此条件。")

local relay_label = s:option(Value, "relay_label", translate("指定节点标签"))
relay_label.rmempty = true
relay_label.description = translate("按上游 relay label 过滤节点；与节点 ID、国家/地区条件互斥。")

local relay_country = s:option(Value, "relay_country", translate("指定节点国家/地区代码"))
relay_country.rmempty = true
function relay_country.validate(self, value)
    if value == "" or (#value == 2 and value:match("^[A-Za-z][A-Za-z]$")) then
        return value
    end
    return nil, translate("请输入两位 ISO 国家代码，例如 us、jp、sg。")
end
relay_country.description = translate("填写两位 ISO 国家代码，例如 us、jp、sg。与节点 ID、标签条件互斥。")

local reconnect = s:option(Button, "_reconnect", translate("手动重新连接"))
reconnect.inputtitle = translate("按当前选择重新连接")
reconnect.inputstyle = "apply"
reconnect.description = translate("保存上方节点条件后，重启 OpenRung 连接进程并重新建立上游连接；本地 SOCKS5 端口保持 127.0.0.1:44025。")
function reconnect.write(self, section)
    sys.call("/etc/init.d/openrung restart >/dev/null 2>&1 &")
end

local auto = s:option(Button, "_auto_reconnect", translate("自动选择其他可用节点"))
auto.inputtitle = translate("清除手动条件并重新自动选线")
auto.inputstyle = "reload"
auto.description = translate("清除节点 ID、标签和国家/地区限制，然后让 OpenRung 重新获取候选节点并按上游评分自动选择。自动选线不保证公网出口 IP 一定变化。")
function auto.write(self, section)
    sys.call("uci -q delete openrung.main.relay_id")
    sys.call("uci -q delete openrung.main.relay_label")
    sys.call("uci -q delete openrung.main.relay_country")
    sys.call("uci -q commit openrung")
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
