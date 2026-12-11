(function () {
    "use strict";

    function init() {
        var map = document.querySelector("#cbi-openrung");
        var form = map ? map.closest("form") : null;
        var domain = document.querySelector('[name="cbid.openrung.main.broker_domain"]');
        var original = form ? form.querySelector('[name="openrung-domain-original"]') : null;
        if (!form || !domain || !original) return;

        var approved = false;
        var passwordName = "cbid.openrung.main._broker_domain_password";
        var dialog = document.createElement("dialog");
        dialog.setAttribute("aria-labelledby", "openrung-domain-auth-title");
        dialog.style.cssText = "max-width: min(92vw, 420px); width: 420px; border: 1px solid #888; border-radius: 8px; padding: 22px; color: inherit;";
        dialog.innerHTML =
            '<form method="dialog" style="display:grid;gap:12px">' +
            '<h3 id="openrung-domain-auth-title">验证 root 密码</h3>' +
            '<p>检测到官方服务域名发生变化。请输入当前 OpenWrt root 密码以确认修改。</p>' +
            '<label for="openrung-domain-root-password">root 密码</label>' +
            '<input id="openrung-domain-root-password" type="password" autocomplete="current-password" required style="width:100%;box-sizing:border-box" />' +
            '<p id="openrung-domain-auth-error" role="alert" style="display:none;color:#c44"></p>' +
            '<div style="display:flex;justify-content:flex-end;gap:8px">' +
            '<button type="button" id="openrung-domain-cancel">取消</button>' +
            '<button type="button" id="openrung-domain-confirm">验证并保存</button>' +
            '</div></form>';
        document.body.appendChild(dialog);

        var password = dialog.querySelector("#openrung-domain-root-password");
        var error = dialog.querySelector("#openrung-domain-auth-error");
        var pendingSubmitter = null;

        function removePasswordField() {
            var old = form.querySelector('[name="' + passwordName + '"]');
            if (old) old.remove();
        }

        dialog.querySelector("#openrung-domain-cancel").addEventListener("click", function () {
            password.value = "";
            pendingSubmitter = null;
            dialog.close();
        });

        dialog.querySelector("#openrung-domain-confirm").addEventListener("click", function () {
            if (!password.value) {
                error.textContent = "请输入 root 密码。";
                error.style.display = "block";
                password.focus();
                return;
            }
            removePasswordField();
            var hidden = document.createElement("input");
            hidden.type = "hidden";
            hidden.name = passwordName;
            hidden.value = password.value;
            form.appendChild(hidden);
            password.value = "";
            approved = true;
            dialog.close();
            if (form.requestSubmit) form.requestSubmit(pendingSubmitter || undefined);
            else form.submit();
        });

        form.addEventListener("submit", function (event) {
            if (approved) {
                approved = false;
                return;
            }
            if (domain.value.trim().toLowerCase() === original.value.trim().toLowerCase()) {
                removePasswordField();
                return;
            }
            event.preventDefault();
            pendingSubmitter = event.submitter || null;
            error.style.display = "none";
            password.value = "";
            if (!dialog.open) dialog.showModal();
            password.focus();
        }, true);
    }

    if (document.readyState === "loading")
        document.addEventListener("DOMContentLoaded", init, { once: true });
    else
        init();
})();
