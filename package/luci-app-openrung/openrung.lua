local sys = require "luci.sys"
local http = require "luci.http"
local dispatcher = require "luci.dispatcher"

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

local dns_cache = s:option(DummyValue, "_dns_cache", translate("OpenRung DNS 缓存"))
dns_cache.rawhtml = false
function dns_cache.cfgvalue()
    return translate("默认开启（4096 条缓存容量，按 DNS 响应 TTL 自动过期）")
end
dns_cache.description = translate("仅用于 OpenRung 自身 DNS 查询；超时和临时解析失败不缓存，不修改系统 DNS、dnsmasq、DHCP 或 PassWall。")

local broker_domain = s:option(Value, "broker_domain", translate("官方 Broker 域名"))
broker_domain.rmempty = false
broker_domain.readonly = false
broker_domain.default = "broker.openrung.org"
broker_domain.description = translate("默认保留官方候选入口竞速和故障切换。只有修改为新域名后才覆盖 Broker 地址；修改时必须验证 root 密码。仅填写域名，不要填写 https:// 或端口。")
function broker_domain.validate(self, value)
    if type(value) ~= "string" or #value < 1 or #value > 253 or
       value:find("[^A-Za-z0-9%.%-]") or value:find("%.%.") then
        return nil, translate("请输入有效的域名，不要包含协议、端口、路径或空格。")
    end
    for label in value:gmatch("[^.]+") do
        if #label < 1 or #label > 63 or label:match("^[%-]") or label:match("[%-]$") then
            return nil, translate("域名标签格式不正确。")
        end
    end
    if value:match("^%.") or value:match("%.$") then
        return nil, translate("域名不能以点开头或结尾。")
    end
    return value:lower()
end
function broker_domain.write(self, section, value)
    local current = self.map.uci:get("openrung", section, "broker_domain") or "broker.openrung.org"
    if value ~= current then
        local password = http.formvalue("cbid.openrung.main._broker_domain_password")
        if type(password) ~= "string" or #password == 0 or not sys.user.checkpasswd("root", password) then
            self:add_error(section, "invalid", translate("root 密码验证失败，Broker 域名未保存。"))
            return
        end
    end
    self.map.uci:set("openrung", section, "broker_domain", value)
end

local original_domain = broker_domain:cfgvalue("main") or "broker.openrung.org"
local original_domain_js = string.format("%q", original_domain)
broker_domain.template = "cbi/openrung_broker_domain"
broker_domain.onchange = [[
(function(field, original) {
    var passwordName = "cbid.openrung.main._broker_domain_password";
    if (field.value === original) {
        var stalePassword = field.form.querySelector('input[name="' + passwordName + '"]');
        if (stalePassword) stalePassword.remove();
        return;
    }
    var overlay = document.createElement("div");
    overlay.style.cssText = "position:fixed;inset:0;z-index:99999;background:rgba(0,0,0,.55);display:flex;align-items:center;justify-content:center;padding:20px";
    var panel = document.createElement("div");
    panel.style.cssText = "background:var(--content-bg,#fff);color:var(--text-color,#222);border-radius:8px;padding:22px;width:min(420px,100%);box-shadow:0 8px 32px rgba(0,0,0,.35)";
    var heading = document.createElement("h3"); heading.textContent = "验证 root 密码";
    var note = document.createElement("p"); note.textContent = "修改 Broker 官方域名需要验证 OpenWrt root 密码。密码仅用于本次服务端验证，不会保存。";
    var input = document.createElement("input"); input.type = "password"; input.autocomplete = "current-password"; input.placeholder = "请输入 root 密码"; input.style.cssText = "box-sizing:border-box;width:100%;padding:10px;margin:8px 0 16px";
    var actions = document.createElement("div"); actions.style.cssText = "display:flex;justify-content:flex-end;gap:10px";
    var cancel = document.createElement("button"); cancel.type = "button"; cancel.textContent = "取消";
    var confirm = document.createElement("button"); confirm.type = "button"; confirm.textContent = "确认验证";
    function close(restore) {
        if (restore) {
            field.value = original;
            var stalePassword = field.form.querySelector('input[name="' + passwordName + '"]');
            if (stalePassword) stalePassword.remove();
        }
        overlay.remove();
    }
    cancel.addEventListener("click", function(){ close(true); });
    confirm.addEventListener("click", function(){
        if (!input.value) { input.focus(); return; }
        var hidden = field.form.querySelector('input[name="' + passwordName + '"]');
        if (!hidden) { hidden = document.createElement("input"); hidden.type = "hidden"; hidden.name = passwordName; field.form.appendChild(hidden); }
        hidden.value = input.value;
        close(false);
    });
    input.addEventListener("keydown", function(event){ if (event.key === "Enter") confirm.click(); if (event.key === "Escape") close(true); });
    actions.appendChild(cancel); actions.appendChild(confirm);
    panel.appendChild(heading); panel.appendChild(note); panel.appendChild(input); panel.appendChild(actions);
    overlay.appendChild(panel); document.body.appendChild(overlay); input.focus();
})(this, ]] .. original_domain_js .. [[);
]]


-- The directory cache is populated only by the root-owned helper. That helper
-- invokes the upstream client's signed-directory verifier and protected
-- TCP probes; the browser never contacts the Broker directly.
local jsonc = require "luci.jsonc"
local fs = require "nixio.fs"
local function read_relay_directory()
    local raw = fs.readfile("/tmp/openrung-relays.json")
    if not raw then return nil end
    local ok, decoded = pcall(jsonc.parse, raw)
    if not ok or type(decoded) ~= "table" or type(decoded.relays) ~= "table" then
        return nil
    end
    return decoded
end
local function html_escape(value)
    return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&#39;")
end
local relay_directory = read_relay_directory()
local function relay_directory_is_fresh(data)
    return data and type(data.not_after_unix) == "number" and data.not_after_unix > os.time()
end

local refresh = s:option(Button, "_refresh_relays", translate("刷新真实节点列表"))
refresh.inputtitle = translate("从 Broker 获取并测速")
refresh.inputstyle = "reload"
refresh.description = translate("通过客户端验证 Broker 签名并逐个探测节点 TCP 建连延迟；刷新失败不会生成模拟节点或延迟。")
function refresh.write(self, section)
    sys.call("/usr/libexec/openrung-relays refresh >/dev/null 2>&1")
    http.redirect(dispatcher.build_url("admin/services/openrung"))
end

local directory_view = s:option(DummyValue, "_relay_directory", translate("真实节点与延迟"))
directory_view.rawhtml = true
function directory_view.cfgvalue()
    local data = read_relay_directory()
    local error_text = fs.readfile("/tmp/openrung-relays.error")
    local html = {}
    if error_text and error_text ~= "" then
        html[#html + 1] = '<p style="color:#c00">' .. html_escape(error_text) .. '</p>'
    end
    if not data then
        html[#html + 1] = '<p>' .. translate("尚未获取到节点目录。请查看上方刷新错误，确认客户端请求和签名验证结果。") .. '</p>'
        return table.concat(html)
    end
    if type(data.not_after_unix) ~= "number" then
        html[#html + 1] = '<p style="color:#c00">' .. translate("节点目录缺少有效的签名过期时间，不能使用。请重新刷新。") .. '</p>'
        return table.concat(html)
    end
    if data.not_after_unix <= os.time() then
        html[#html + 1] = '<p style="color:#c00">' .. translate("已获取的签名节点目录确实过期，请重新刷新。") .. '</p>'
        return table.concat(html)
    end
    html[#html + 1] = '<p>' .. html_escape(data.count or #data.relays) .. ' ' .. translate("个可用节点；更新时间：") .. html_escape(data.fetched_at or "-") .. '</p>'
    html[#html + 1] = '<div style="overflow-x:auto"><table class="table">'
    html[#html + 1] = '<tr><th>' .. translate("国家/地区") .. '</th><th>' .. translate("节点名称") .. '</th><th>Relay ID</th><th>' .. translate("TCP 建连延迟") .. '</th><th>' .. translate("目录状态") .. '</th><th>' .. translate("节点来源") .. '</th></tr>'
    for _, relay in ipairs(data.relays) do
        local place = relay.country or relay.country_code or "-"
        if relay.city and relay.city ~= "" then place = place .. " / " .. relay.city end
        local name = relay.label
        if not name or name == "" then name = relay.city or relay.country or relay.id end
        local latency = "探测失败"
        if type(relay.probe_ms) == "number" then latency = tostring(relay.probe_ms) .. " ms" end
        local source = relay.node_class == "foundation" and "Foundation" or "Volunteer"
        html[#html + 1] = '<tr><td>' .. html_escape(place) .. '</td><td>' .. html_escape(name) .. '</td><td><code>' .. html_escape(relay.id) .. '</code></td><td>' .. html_escape(latency) .. '</td><td>' .. translate("有效") .. '</td><td>' .. html_escape(source) .. '</td></tr>'
    end
    html[#html + 1] = '</table></div>'
    return table.concat(html)
end

local relay_id = s:option(ListValue, "relay_id", translate("手动选择 Relay"))
relay_id:value("", translate("自动选择（由客户端自动排名）"))
relay_id.rmempty = false
relay_id.default = ""
local configured_relay_id = nil
if relay_directory_is_fresh(relay_directory) then
    local seen = false
    for _, relay in ipairs(relay_directory.relays) do
        local place = relay.country or relay.country_code or "?"
        if relay.city and relay.city ~= "" then place = place .. " / " .. relay.city end
        local latency = type(relay.probe_ms) == "number" and (tostring(relay.probe_ms) .. " ms") or translate("探测失败")
        local name = relay.label
        if not name or name == "" then name = relay.city or relay.country or relay.id end
        relay_id:value(relay.id, string.format("%s - %s - %s", place, name, latency))
        if relay.id == m.uci:get("openrung", "main", "relay_id") then seen = true end
    end
    configured_relay_id = m.uci:get("openrung", "main", "relay_id")
    if configured_relay_id and configured_relay_id ~= "" and not seen then
        relay_id:value(configured_relay_id, translate("已保存的 Relay ID（当前目录中未找到）") .. ": " .. configured_relay_id)
    end
else
    configured_relay_id = m.uci:get("openrung", "main", "relay_id")
    if configured_relay_id and configured_relay_id ~= "" then
        relay_id:value(configured_relay_id, translate("已保存的 Relay ID（刷新目录后验证）") .. ": " .. configured_relay_id)
    end
end
relay_id.description = translate("只能选择当前已验证目录中的真实 Relay ID。选择“自动选择”会清除固定节点，恢复客户端自动排名。")
function relay_id.write(self, section, value)
    value = value or ""
    local current = self.map.uci:get("openrung", section, "relay_id") or ""
    if value ~= "" then
        if value ~= current then
            local valid = false
            local data = read_relay_directory()
            if relay_directory_is_fresh(data) then
                for _, relay in ipairs(data.relays) do
                    if relay.id == value then valid = true; break end
                end
            end
            if not valid then
                self:add_error(section, "invalid", translate("新选择的 Relay ID 不在当前经过验证的节点目录中，请先刷新节点列表。"))
                return
            end
        end
        self.map.uci:set("openrung", section, "relay_id", value)
    else
        self.map.uci:delete("openrung", section, "relay_id")
    end
    self.map.uci:delete("openrung", section, "relay_label")
    self.map.uci:delete("openrung", section, "relay_country")
end

local reconnect = s:option(Button, "_reconnect", translate("连接所选节点"))
reconnect.inputtitle = translate("连接当前选择的 Relay")
reconnect.inputstyle = "apply"
reconnect.description = translate("保存上方节点条件后，重启 OpenRung 连接进程并重新建立上游连接；本地 SOCKS5 端口保持 127.0.0.1:44025。")
function reconnect.write(self, section)
    local selected = self.map.uci:get("openrung", section, "relay_id") or ""
    if selected ~= "" then
        sys.call("/usr/libexec/openrung-relays refresh >/dev/null 2>&1")
        local data = read_relay_directory()
        local valid = false
        if relay_directory_is_fresh(data) then
            for _, relay in ipairs(data.relays) do
                if relay.id == selected then valid = true; break end
            end
        end
        if not valid then
            self:add_error(section, "invalid", translate("指定节点未通过最新 Broker 目录验证，未执行连接。请刷新节点列表后重试。"))
            return
        end
    end
    self.map.uci:commit("openrung")
    sys.call("/etc/init.d/openrung restart >/dev/null 2>&1 &")
end

local restart = s:option(Button, "_restart_service", translate("重启服务"))
restart.inputtitle = translate("重启 OpenRung 服务")
restart.inputstyle = "reload"
restart.description = translate("仅重启 OpenRung 服务以重新建立连接；不会重置或更换本设备身份。")
function restart.write(self, section)
    sys.call("/etc/init.d/openrung restart >/dev/null 2>&1 &")
end

local device_identity = s:option(DummyValue, "_device_identity", translate("本设备识别码（身份）"))
device_identity.rawhtml = false
function device_identity.cfgvalue()
    local identity = sys.exec("cat /root/.config/openrung/client-id 2>/dev/null | tr -d '\r\n'")
    if identity and identity ~= "" and identity:match("^[%w%-_]+$") then
        return identity
    end
    return translate("尚未生成（启用服务后自动生成）")
end
device_identity.description = translate("此识别码用于区分当前设备；重启服务和切换节点均保留原身份。")

local status = s:option(DummyValue, "_status", translate("运行状态"))
status.rawhtml = false
function status.cfgvalue()
    local listening = sys.call("awk 'NR > 1 && toupper($2) == \"0100007F:ABF9\" && $4 == \"0A\" { found=1 } END { exit(found ? 0 : 1) }' /proc/net/tcp >/dev/null 2>&1") == 0
    local process = sys.call("pidof openrung-client.bin >/dev/null 2>&1") == 0
    local recent = sys.exec("logread -e openrung 2>/dev/null | tail -n 4")
    if listening then return translate("本地代理已监听：127.0.0.1:44025；最近连接日志：") .. (recent or "") end
    if process then return translate("服务运行中，正在自动发现/连接节点；SOCKS5 尚未监听。") .. (recent or "") end
    if recent and recent ~= "" then return translate("服务未运行或正在等待自动重试：") .. recent end
    return translate("服务未运行。请开启服务，或执行 /etc/init.d/openrung restart。")
end


return m
