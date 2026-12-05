local sys = require "luci.sys"

local m = Map("openrung", translate("OpenRung"),
    translate("开启服务后自动发现并连接可用节点；失败自动重试、断线自动恢复。可选接管 OpenWrt 原生 dnsmasq 上游 DNS，不修改 PassWall、防火墙、NAT 或策略路由。"))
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
dns_primary.description = translate("作为 OpenRung DNS 转发器的主上游；系统 DNS 接管关闭时，仅供 OpenRung 内部查询使用。")

local system_dns = s:option(Flag, "system_dns", translate("接管 OpenWrt 原生 DNS"))
system_dns.rmempty = false
system_dns.default = "0"
system_dns.description = translate("仅将默认 dnsmasq 的外部上游查询转交给 OpenRung；本地域名和 DHCP 保持原样。启用后，OpenRung 首次成功连接节点时才将 dnsmasq 上游切换到 127.0.0.1:44027，避免启动阶段 DNS 引导循环；DNS 经 44025 SOCKS5 代理以 TCP 转发。OpenRung 启动、断线或重连时先恢复原 dnsmasq 上游，避免 DNS 引导循环；连接成功后重新接管。手动查询 44027 时若代理不可用会返回 SERVFAIL，不会直连回退。停止/禁用服务也会恢复原配置。")

local dns_endpoint = s:option(DummyValue, "_dns_endpoint", translate("系统 DNS 入口"))
dns_endpoint.rawhtml = false
function dns_endpoint.cfgvalue() return "127.0.0.1:44027（UDP / TCP）" end
dns_endpoint.description = translate("独立 DNS 端口；不占用 44025 代理入口，也不改变 44026 内部节点入口。")

local dns_secondary = s:option(Value, "dns_secondary", translate("OpenRung 独立 DNS 备用服务器"))
dns_secondary.datatype = "ipaddr"
dns_secondary.rmempty = false
dns_secondary.default = "8.8.8.8"
dns_secondary.description = translate("主 DNS 连接失败时尝试备用服务器；查询仍通过 OpenRung SOCKS5 代理，不进行公网直连回退。")

local status = s:option(DummyValue, "_status", translate("运行状态"))
status.rawhtml = false
function status.cfgvalue()
    local listening = sys.call("awk 'NR > 1 && toupper($2) == \"0100007F:ABF9\" && $4 == \"0A\" { found=1 } END { exit(found ? 0 : 1) }' /proc/net/tcp >/dev/null 2>&1") == 0
    local process = sys.call("pidof openrung-client.bin >/dev/null 2>&1") == 0
    local recent = sys.exec("logread -e openrung 2>/dev/null | tail -n 4")
    if listening then
        local system_dns = sys.exec("uci -q get openrung.main.system_dns 2>/dev/null")
        local dns_upstream = sys.exec("uci -q get dhcp.@dnsmasq[0].server 2>/dev/null")
        local dns_state = ""
        if system_dns and system_dns:match("1") then
            if dns_upstream and dns_upstream:find("127.0.0.1#44027", 1, true) then
                dns_state = translate("；系统 DNS 已接入 OpenRung（127.0.0.1:44027）")
            else
                dns_state = translate("；系统 DNS 已启用但当前未接管（节点未连接，使用原 DNS）")
            end
        end
        return translate("HTTP / SOCKS5 混合代理已监听：127.0.0.1:44025") .. dns_state
    end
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
