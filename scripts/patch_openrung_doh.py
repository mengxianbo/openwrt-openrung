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
	if strings.TrimSpace(brokerURL) == "" {
		brokerURL = strings.TrimSpace(os.Getenv("OPENRUNG_BROKER_URL"))
	}
\tif strings.TrimSpace(brokerURL) != "" {
\t\tbroker := client.BrokerClient{BaseURL: brokerURL}
\t\treturn broker.ListRelays(ctx, limit, "", "")
\t}
\tfetch, err := discovery.FirstReachable(ctx, brokerapi.BrokerCandidates(""), discovery.Options{
\t\tLimit:    limit,
\t\tPlatform: connectcore.PlatformCLI,
\t})
\tif err != nil {
\t\treturn brokerapi.RelayListResponse{}, err
\t}
\treturn fetch.Response, nil
}''',
'''func fetchRelayList(ctx context.Context, brokerURL string, limit int) (brokerapi.RelayListResponse, error) {
\tprotector := linuxSocketProtector{}
\tdnsServers := []string{"127.0.0.1:5353"}
\thttpClient := brokerapi.NewHTTPClientWithDialControl(
\t\t0,
\t\twsscore.SocketControl(protector),
\t\twsscore.ProtectedResolver(protector, dnsServers),
\t)
\toptions := discovery.Options{
\t\tLimit: limit, Platform: connectcore.PlatformCLI, HTTPClient: httpClient,
\t}
\tif strings.TrimSpace(brokerURL) != "" {
\t\treturn discovery.ListRelays(ctx, brokerURL, options)
\t}
\tfetch, err := discovery.FirstReachable(ctx, brokerapi.BrokerCandidates(""), options)
\tif err != nil {
\t\treturn brokerapi.RelayListResponse{}, err
\t}
\treturn fetch.Response, nil
}''')
