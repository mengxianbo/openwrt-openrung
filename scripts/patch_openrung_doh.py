#!/usr/bin/env python3
"""Wire the packaged loopback DoH forwarder into every OpenRung DNS path."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")

def replace_once(path, old, new):
    file = root / path
    source = file.read_text(encoding="utf-8")
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one exact patch anchor, got {count}: {old[:100]!r}")
    file.write_text(source.replace(old, new), encoding="utf-8")

# The sing-box resolver and the Go resolver both use the exact same local
# DoH forwarder. A host:port nameserver is split into sing-box's native fields.
# Permit exactly the local loopback DoH socket as the engine's configured
# resolver. All other loopback and non-IP entries remain rejected.
replace_once("cmd/client/socket_protection_linux.go",
'''\t\tip := net.ParseIP(strings.TrimSpace(field))
\t\tif ip == nil || ip.IsUnspecified() || ip.IsLoopback() || ip.IsMulticast() || ip.IsLinkLocalUnicast() {''',
'''\t\tif strings.TrimSpace(field) == "127.0.0.1:5353" {
\t\t\tif !seen[field] {
\t\t\t\tseen[field] = true
\t\t\t\tservers = append(servers, field)
\t\t\t}
\t\t\tcontinue
\t\t}
\t\tip := net.ParseIP(strings.TrimSpace(field))
\t\tif ip == nil || ip.IsUnspecified() || ip.IsLoopback() || ip.IsMulticast() || ip.IsLinkLocalUnicast() {''')

replace_once("connectcore/engine.go",
'''input := client.SingBoxConfigInput{Relay: cand, Mode: mode.inboundMode()}''',
'''input := client.SingBoxConfigInput{
        Relay: cand, Mode: mode.inboundMode(),
        DNSServers: []string{"127.0.0.1:5353"},
    }''')

replace_once("connectcore/client/singbox_config.go",
'''import (
\t"encoding/json"
\t"errors"
\t"fmt"
\t"net"
\t"net/netip"
\t"strings"
''',
'''import (
\t"encoding/json"
\t"errors"
\t"fmt"
\t"net"
\t"net/netip"
\t"strconv"
\t"strings"
''')

replace_once("connectcore/client/singbox_config.go",
'''if input.DNSShape == DNSShapeDoHFailover {
		if err := validateDoHDNSServers(dnsServers); err != nil {''',
'''if input.DNSShape == DNSShapeDoHFailover && !(len(dnsServers) == 1 && dnsServers[0] == "127.0.0.1:5353") {
		if err := validateDoHDNSServers(dnsServers); err != nil {''')

replace_once("connectcore/client/singbox_config.go",
'''if input.DNSShape != DNSShapeDoHFailover {
		dns := map[string]any{''',
'''if input.DNSShape != DNSShapeDoHFailover || (len(dnsServers) == 1 && dnsServers[0] == "127.0.0.1:5353") {
		dns := map[string]any{''')

replace_once("connectcore/client/singbox_config.go",
'''func dnsServerObjects(servers []string) []any {
	out := make([]any, 0, len(servers))
	for i, server := range servers {
		out = append(out, map[string]any{
			"tag":    fmt.Sprintf("dns-%d", i),
			"type":   "tcp",
			"server": server,
			"detour": "proxy",
		})
	}
	return out
}''',
'''func dnsServerObjects(servers []string) []any {
	out := make([]any, 0, len(servers))
	for i, server := range servers {
		host, port, err := net.SplitHostPort(server)
		if err != nil {
			// Preserve the pinned upstream's legacy output for existing callers.
			out = append(out, map[string]any{
				"tag": fmt.Sprintf("dns-%d", i), "type": "tcp",
				"server": server, "detour": "proxy",
			})
			continue
		}
		serverPort, parseErr := strconv.Atoi(port)
		if parseErr != nil || serverPort < 1 || serverPort > 65535 {
			continue
		}
		object := map[string]any{
			"tag": fmt.Sprintf("dns-%d", i), "type": "tcp",
			"server": host, "server_port": serverPort,
		}
		if !net.ParseIP(host).IsLoopback() {
			object["detour"] = "proxy"
		}
		out = append(out, object)
	}
	return out
}''')

replace_once("connectcore/client/singbox_config_test.go",
'''func TestBuildSingBoxConfigExcludesIPv6RelayFromTUNRoute(t *testing.T) {''',
'''func TestOpenWrtDNSUsesOnlyTheLoopbackDoHForwarder(t *testing.T) {
	now := time.Date(2026, 6, 11, 12, 0, 0, 0, time.UTC)
	for _, shape := range []DNSShape{DNSShapeTCPProxied, DNSShapeDoHFailover} {
		cfg, err := BuildSingBoxConfig(SingBoxConfigInput{
			Relay: validRelay(now), DNSServers: []string{"127.0.0.1:5353"}, DNSShape: shape,
		})
		if err != nil { t.Fatalf("build DoH-only config for shape %v: %v", shape, err) }
		var decoded map[string]any
		if err := json.Unmarshal(cfg, &decoded); err != nil { t.Fatal(err) }
		servers := decoded["dns"].(map[string]any)["servers"].([]any)
		if len(servers) != 1 { t.Fatalf("shape %v emitted non-DoH DNS alternatives: %+v", shape, servers) }
		server := servers[0].(map[string]any)
		if server["type"] != "tcp" || server["server"] != "127.0.0.1" || server["server_port"] != float64(5353) {
			t.Fatalf("shape %v does not use the local DoH forwarder: %+v", shape, server)
		}
		if _, ok := server["detour"]; ok { t.Fatalf("shape %v loops local DNS through the proxy: %+v", shape, server) }
	}
}

func TestBuildSingBoxConfigExcludesIPv6RelayFromTUNRoute(t *testing.T) {''')

# check/config subcommands fetch before Engine.Start; give their Broker HTTP
# client the same marked, loopback-DoH resolver as the connection engine.
replace_once("cmd/client/headless.go",
'''\t"github.com/openrung/openrung/connectcore/discovery"
)''',
'''\t"github.com/openrung/openrung/connectcore/discovery"
\t"github.com/openrung/openrung/wsscore"
)''')

replace_once("cmd/client/headless.go",
'''configJSON, err := client.BuildSingBoxConfig(client.SingBoxConfigInput{Relay: selected, MTU: cfg.MTU})''',
'''configJSON, err := client.BuildSingBoxConfig(client.SingBoxConfigInput{
		Relay: selected, MTU: cfg.MTU, DNSServers: []string{"127.0.0.1:5353"},
	})''')

replace_once("cmd/client/headless.go",
'''func fetchRelayList(ctx context.Context, brokerURL string, limit int) (brokerapi.RelayListResponse, error) {
	if strings.TrimSpace(brokerURL) != "" {
		broker := client.BrokerClient{BaseURL: brokerURL}
		return broker.ListRelays(ctx, limit, "", "")
	}
	fetch, err := discovery.FirstReachable(ctx, brokerapi.BrokerCandidates(""), discovery.Options{
		Limit:    limit,
		Platform: connectcore.PlatformCLI,
	})
	if err != nil {
		return brokerapi.RelayListResponse{}, err
	}
	return fetch.Response, nil
}''',
'''func fetchRelayList(ctx context.Context, brokerURL string, limit int) (brokerapi.RelayListResponse, error) {
	if strings.TrimSpace(brokerURL) == "" {
		brokerURL = strings.TrimSpace(os.Getenv("OPENRUNG_BROKER_URL"))
	}
	protector := linuxSocketProtector{}
	dnsServers := []string{"127.0.0.1:5353"}
	httpClient := brokerapi.NewHTTPClientWithDialControl(
		0,
		wsscore.SocketControl(protector),
		wsscore.ProtectedResolver(protector, dnsServers),
	)
	options := discovery.Options{
		Limit: limit, Platform: connectcore.PlatformCLI, HTTPClient: httpClient,
	}
	if strings.TrimSpace(brokerURL) != "" {
		return discovery.ListRelays(ctx, brokerURL, options)
	}
	fetch, err := discovery.FirstReachable(ctx, brokerapi.BrokerCandidates(""), options)
	if err != nil {
		return brokerapi.RelayListResponse{}, err
	}
	return fetch.Response, nil
}''')
