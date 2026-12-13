#!/usr/bin/env python3
"""Synchronize intentional Linux socket-routing, proxy-log, DNS-cache, and fake-IP deltas.

Every VLESS proxy outbound receives routing_mark=0x4f52 and enables TCP Fast Open.
OpenWrt mixed-proxy configs default to warn logging; TUN configs keep info. TCP DNS configs use
the bounded TTL-respecting cache. Fake-IP rejection is emitted only when the
config actually has a fakeip server.
"""
from pathlib import Path
import json
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
golden_dir = root / "connectcore/client/testdata/singbox"
if not golden_dir.is_dir():
    raise SystemExit(f"missing sing-box golden directory: {golden_dir}")

updated = 0
checked_vless = 0
checked_fakeip = 0

for path in sorted(golden_dir.glob("*.golden.json")):
    original = path.read_text(encoding="utf-8")
    data = json.loads(original)

    for outbound in data.get("outbounds", []):
        if outbound.get("tag") == "proxy" and outbound.get("type") == "vless":
            checked_vless += 1
            outbound["routing_mark"] = 20306
            outbound["tcp_fast_open"] = True

    # The OpenWrt proxy-mode performance patch defaults mixed inbound configs
    # to warn logging. TUN fixtures intentionally retain the upstream info
    # default. Explicit runtime LogLevel overrides are tested separately.
    inbounds = data.get("inbounds", [])
    proxy_mode = any(
        isinstance(inbound, dict) and inbound.get("type") == "mixed"
        for inbound in inbounds
    )
    if proxy_mode:
        data.setdefault("log", {})["level"] = "warn"

    dns_config = data.get("dns", {})
    dns_servers = dns_config.get("servers", [])
    if any(
        isinstance(server, dict) and server.get("type") == "tcp"
        for server in dns_servers
    ):
        dns_config["disable_cache"] = False
        dns_config["disable_expire"] = False
        dns_config["cache_capacity"] = 4096
    fakeip_enabled = any(
        isinstance(server, dict)
        and server.get("tag") == "fakeip"
        and server.get("type") == "fakeip"
        for server in dns_servers
    )
    inbounds = data.get("inbounds", [])
    tun_mode = any(
        isinstance(inbound, dict) and inbound.get("type") == "tun"
        for inbound in inbounds
    )

    if tun_mode and fakeip_enabled:
        checked_fakeip += 1
        rules = data.setdefault("route", {}).setdefault("rules", [])
        fake_ip_rule = {
            "ip_cidr": ["198.18.0.0/15", "fc00::/18"],
            "action": "reject",
            "no_drop": True,
        }
        if not any(
            isinstance(rule, dict)
            and rule.get("ip_cidr") == fake_ip_rule["ip_cidr"]
            for rule in rules
        ):
            # DNS hijack rules stay first; reject synthetic destinations before
            # user routing/bypass rules and the terminal UDP/443 reject.
            insert_at = 2 if len(rules) >= 2 else len(rules)
            rules.insert(insert_at, fake_ip_rule)

    canonical = json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True)
    if original != canonical:
        path.write_text(canonical, encoding="utf-8")
        updated += 1

if checked_vless == 0:
    raise SystemExit("no VLESS proxy outbounds found in sing-box golden fixtures")
print(
    f"Verified {checked_vless} VLESS outbounds; "
    f"applied fake-IP rejection only to {checked_fakeip} TUN fixtures "
    f"that contain an actual fakeip DNS server; updated {updated} fixture files"
)
