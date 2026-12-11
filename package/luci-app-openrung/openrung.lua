local sys = require "luci.sys"

local m = Map("openrung", translate("OpenRung"),
    translate("开启服务后自动发现并连接可用节点；支持手动重新连接和按国家/地区指定连接。不修改系统 DNS、PassWall、防火墙、NAT 或默认路由。"))
m.template = "openrung/map"
m.hidden = { ["openrung-domain-original"] = m.uci:get("openrung", "main", "broker_domain") or "broker.openrung.org" }
local s = m:section(NamedSection, "main", "openrung", translate("服务设置"))
s.addremove = false

local enabled = s:option(Flag, "enabled", translate("启用服务"))
enabled.rmempty = false
enabled.default = "1"
enabled.description = translate("后台自动发现、连接和切换可用节点，无需手动选择。")

local broker_domain = s:option(Value, "broker_domain", translate("官方服务域名"))
broker_domain.rmempty = false
broker_domain.default = "broker.openrung.org"
broker_domain.placeholder = "broker.openrung.org"
broker_domain.description = translate("仅填写域名，不含 https://、端口或路径。域名发生变化时，保存前必须重新验证 root 密码；保存后重启服务生效，无需重新编译。")
function broker_domain.validate(self, value)
    if type(value) ~= "string" or #value > 253 or value == "" then
        return nil, translate("请输入有效的官方服务域名。")
    end
    local host = value:lower()
    if not host:find("%.") or host:sub(1, 1) == "." or host:sub(-1) == "." or host:find("..", 1, true)
        or host:find("[^a-z0-9.-]") then
        return nil, translate("只允许填写 DNS 主机名，不能包含协议、端口、路径或特殊字符。")
    end
    for label in host:gmatch("[^.]+") do
        if #label == 0 or #label > 63
            or (not label:match("^[a-z0-9][a-z0-9%-]*[a-z0-9]$") and not label:match("^[a-z0-9]$")) then
            return nil, translate("官方服务域名格式无效。")
        end
    end
    local current = m.uci:get("openrung", "main", "broker_domain") or "broker.openrung.org"
    if host ~= current then
        local password = m:formvalue("cbid.openrung.main._broker_domain_password")
        if type(password) ~= "string" or password == "" or not sys.user.checkpasswd("root", password) then
            return nil, translate("官方服务域名已更改或 root 密码错误，未保存任何更改。")
        end
    end
    return host
end

local function validate_doh_url(value)
    if not value or value == "" or #value > 2048 then
        return nil, translate("请输入完整的 HTTPS DoH URL。")
    end
    if value:match("^https://[^/]+/[^%s?#]*$") == nil then
        return nil, translate("DoH 地址必须使用 https://，并且不能包含空格。")
    end
    local authority = value:match("^https://([^/]+)")
    if not authority or authority:find("@", 1, true) or authority:find("#", 1, true)
        or authority:find("?", 1, true) or authority:find(":", 1, true) then
        return nil, translate("DoH 地址不能包含用户信息、端口、查询参数或片段。")
    end
    local host = authority:lower()
    if #host > 253 or not host:find("%.") or host:sub(1,1) == "." or host:sub(-1) == "." then
        return nil, translate("DoH 主机名无效。")
    end
    for label in host:gmatch("[^.]+") do
        if #label > 63 or not label:match("^[a-z0-9][a-z0-9%-]*[a-z0-9]$") and not label:match("^[a-z0-9]$") then
            return nil, translate("DoH 主机名格式无效。")
        end
    end
    return value
end

local doh_primary = s:option(Value, "doh_primary", translate("主 DoH 地址"))
doh_primary.rmempty = false
doh_primary.default = "https://cloudflare-dns.com/dns-query"
doh_primary:value("https://cloudflare-dns.com/dns-query", "Cloudflare")
doh_primary.description = translate("填写完整 HTTPS DoH URL；保存后重启服务生效，无需重新编译插件。")
function doh_primary.validate(self, value) return validate_doh_url(value) end

local doh_secondary = s:option(Value, "doh_secondary", translate("备用 DoH 地址"))
doh_secondary.rmempty = false
doh_secondary.default = "https://dns.google/dns-query"
doh_secondary:value("https://dns.google/dns-query", "Google")
doh_secondary.description = translate("主 DoH 失败时自动切换到备用地址；不得填写普通 DNS 地址。")
function doh_secondary.validate(self, value) return validate_doh_url(value) end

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
