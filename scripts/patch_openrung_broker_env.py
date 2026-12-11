#!/usr/bin/env python3
"""Inject OpenWrt's configured Broker primary into the pinned OpenRung headless engine."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
path = root / "cmd/client/headless.go"
if not path.is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")
source = path.read_text(encoding="utf-8")
old = '''	if err := engine.ConnectTarget(cfg.BrokerURL, cfg.target()); err != nil {
		return err
	}'''
new = '''	// OpenWrt may supply a custom Broker hostname through procd. The
	// connectcore BrokerCandidates policy tries this genuine override first,
	// then retains every official front as the ordered fallback set.
	brokerURL := strings.TrimSpace(cfg.BrokerURL)
	if brokerURL == "" {
		brokerURL = strings.TrimSpace(os.Getenv("OPENRUNG_BROKER_URL"))
	}
	if err := engine.ConnectTarget(brokerURL, cfg.target()); err != nil {
		return err
	}'''
count = source.count(old)
if count != 1:
    raise SystemExit(f"{path}: expected one ConnectTarget anchor, found {count}")
path.write_text(source.replace(old, new), encoding="utf-8")
print("OpenWrt custom Broker primary wired into headless connect.")
