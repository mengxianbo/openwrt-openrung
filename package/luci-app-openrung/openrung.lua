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

local identity_id = s:option(DummyValue, "_identity_id", translate("当前设备身份"))
identity_id.rawhtml = false
function identity_id.cfgvalue()
    local value = sys.exec("cat /root/.config/openrung/client-id 2>/dev/null")
    value = (value or ""):gsub("%s+$", "")
    return value ~= "" and value or translate("尚未生成")
end
identity_id.description = translate("这是当前设备的 client-id。安装私钥不会显示。")

local identity_confirm = s:option(Value, "_identity_confirm", translate("身份更换确认"))
identity_confirm.rmempty = true
identity_confirm.placeholder = "输入 REGENERATE"
identity_confirm.description = translate("如需更换身份，请输入 REGENERATE，再点击下方按钮。操作会生成新 client-id 和安装密钥，并向 Broker 重新注册。")
function identity_confirm.cfgvalue()
    return ""
end
function identity_confirm.write(self, section, value)
    -- Confirmation token is transient and must never be saved to UCI.
end

local regenerate_identity = s:option(Button, "_regenerate_identity", translate("设备身份管理"))
regenerate_identity.inputtitle = translate("重新生成新身份")
regenerate_identity.inputstyle = "reset"
regenerate_identity.description = translate("仅更换本设备身份，不影响其他设备。需要 Broker 在线完成新注册；失败时自动恢复旧身份。")
function regenerate_identity.write(self, section)
    local confirmation = http.formvalue("cbid.openrung.main._identity_confirm")
    if confirmation ~= "REGENERATE" then
        self:add_error(section, "invalid", translate("确认内容不正确。请输入 REGENERATE 后再操作。"))
        return
    end
    sys.call("/usr/libexec/openrung-identity-reset >/dev/null 2>&1 &")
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
