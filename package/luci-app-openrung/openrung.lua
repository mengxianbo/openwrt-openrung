local sys = require "luci.sys"
local http = require "luci.http"

local m = Map("openrung", translate("OpenRung"),
    translate("开启服务后自动发现并连接可用节点；支持手动重新连接和按国家/地区指定连接。不修改系统 DNS、PassWall、防火墙、NAT 或默认路由。"))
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

-- The Broker IP is independent and intentionally does not require a password.
local broker_ip = s:option(Value, "broker_ip", translate("Broker 优选回源 IP"))
broker_ip.datatype = "ipaddr"
broker_ip.rmempty = true
broker_ip.description = translate("仅填写一个 IPv4 或 IPv6 地址，仅用于当前官方 Broker 域名的 HTTPS 443 连接。可直接修改或清空；清空后恢复原始 DNS。")

-- The official hostname is a critical service entry point. Do not change it
-- unless OpenRung has explicitly announced an official hostname rotation.
local broker_domain = s:option(Value, "broker_domain", translate("官方 Broker 域名"))
broker_domain.rmempty = false
broker_domain.placeholder = "broker.openrung.org"
broker_domain.description = translate("重要警告：此域名是 OpenRung 官方服务的关键入口。错误修改会导致客户端无法发现节点、重连或访问服务。除非收到 OpenRung 官方明确通知更换域名，否则请勿修改。仅填写纯域名，不要填写 https://、端口或路径。保存后会自动重启 OpenRung 服务。")
function broker_domain.validate(self, value, section)
    value = (value or ""):lower():gsub("%.$", "")
    if value ~= "" then
        if #value > 253 or not value:find("%.") or value:find("[^a-z0-9%.%-]") then
            return nil, translate("请输入有效的完整域名，不要填写协议、端口、路径或 IP 地址。")
        end
        for label in value:gmatch("[^.]+") do
            if #label < 1 or #label > 63 or label:match("^-") or label:match("-$") then
                return nil, translate("域名标签格式无效。")
            end
        end
        if value:find("%.%.") or value:match("^%.") or value:match("%.$") or value:match("^%d+%.%d+%.%d+%.%d+$") then
            return nil, translate("域名格式无效，且此处不允许填写 IP 地址。")
        end
    end

    local current = self.map.uci:get("openrung", section, "broker_domain") or ""
    if current ~= value then
        if http.getenv("REQUEST_METHOD") ~= "POST" then
            return nil, translate("官方 Broker 域名只能通过受保护的 POST 请求修改。")
        end
        local password = http.formvalue("cbid.openrung.main.broker_domain_password")
        local root_hash = sys.user.getpasswd("root")
        if not root_hash or not password or password == "" or not sys.user.checkpasswd("root", password) then
            return nil, translate("root 密码验证失败，官方 Broker 域名未修改。")
        end
    end
    return value
end

function broker_domain.write(self, section, value)
    local current = self.map.uci:get("openrung", section, "broker_domain") or ""
    value = value or ""
    if current == value then return end
    self.map.uci:set("openrung", section, "broker_domain", value)
    self.map.uci:commit("openrung")
    sys.call("/etc/init.d/openrung restart >/dev/null 2>&1 &")
end

local broker_domain_password = s:option(Value, "broker_domain_password", translate("root 密码（仅修改官方域名时需要）"))
broker_domain_password.password = true
broker_domain_password.rmempty = true
function broker_domain_password.cfgvalue()
    return ""
end
function broker_domain_password.write()
    -- Never persist the submitted password to UCI or any configuration file.
end
broker_domain_password.description = translate("密码仅用于本次 LuCI 表单验证，不会保存。Broker IP 修改不需要密码。")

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
