#!/usr/bin/env python3
"""Add optional, fail-open Cloudflare Broker IP pinning to the pinned OpenRung client."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
path = root / "brokerapi/transport.go"
if not path.is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")

def replace_once(old, new):
    global source
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"transport.go: expected exactly one patch anchor, found {count}: {old[:100]!r}")
    source = source.replace(old, new)

source = path.read_text(encoding="utf-8")
replace_once('''	"net/http"
	"strings"''', '''	"net/http"
	"os"
	"strings"''')
replace_once('''	azureSNI          bool
}''', '''	azureSNI          bool
	brokerIPs         []net.IP
}''')
replace_once('''func (d *echDialer) dialTLSContext(ctx context.Context, network, address string) (net.Conn, error) {
	host, _, err := net.SplitHostPort(address)''', '''func (d *echDialer) dialTLSContext(ctx context.Context, network, address string) (net.Conn, error) {
	if isCloudflareBrokerAddress(address) && len(d.brokerIPs) != 0 {
		// Each candidate gets a complete ECH/retry/plain-TLS handshake against
		// one fixed IP. The original hostname remains in address, so TLS SNI,
		// ECH policy, HTTP Host and certificate verification are unchanged.
		for _, candidateIP := range d.brokerIPs {
			candidate := *d
			candidate.brokerIPs = nil
			originalDial := d.networkDial
			candidate.networkDial = func(dialCtx context.Context, dialNetwork, dialAddress string) (net.Conn, error) {
				if isCloudflareBrokerAddress(dialAddress) {
					_, port, splitErr := net.SplitHostPort(dialAddress)
					if splitErr != nil {
						return nil, splitErr
					}
					dialAddress = net.JoinHostPort(candidateIP.String(), port)
				}
				return originalDial(dialCtx, dialNetwork, dialAddress)
			}
			conn, err := candidate.dialTLSContextOriginal(ctx, network, address)
			if err == nil {
				return conn, nil
			}
			if ctx.Err() != nil {
				return nil, ctx.Err()
			}
		}
		// No custom address completed TLS: restore the exact original DNS path.
		fallback := *d
		fallback.brokerIPs = nil
		return fallback.dialTLSContextOriginal(ctx, network, address)
	}
	return d.dialTLSContextOriginal(ctx, network, address)
}

func (d *echDialer) dialTLSContextOriginal(ctx context.Context, network, address string) (net.Conn, error) {
	host, _, err := net.SplitHostPort(address)''')
replace_once('''		dialer := &echDialer{
		azureSNI:          azureSNI,
		networkDial:       transport.DialContext,
		baseTLSConfig:     transport.TLSClientConfig,
		state:             state,
		echTimeout:        echTimeout,
		tlsHandshakeLimit: transport.TLSHandshakeTimeout,
	}''', '''		dialer := &echDialer{
		azureSNI:          azureSNI,
		networkDial:       transport.DialContext,
		baseTLSConfig:     transport.TLSClientConfig,
		state:             state,
		echTimeout:        echTimeout,
		tlsHandshakeLimit: transport.TLSHandshakeTimeout,
		brokerIPs:         configuredBrokerIPs(),
	}''')
# If source indentation differs, the exact anchor above deliberately aborts.
source += '''
// configuredBrokerIPs reads optional OpenWrt-provided IP literals. Invalid,
// duplicate, unspecified and multicast values are ignored so a bad setting
// can never prevent the original DNS-based Broker connection.
func configuredBrokerIPs() []net.IP {
	raw := os.Getenv("OPENRUNG_BROKER_IPS")
	fields := strings.FieldsFunc(raw, func(r rune) bool {
		return r == ',' || r == ';' || r == ' ' || r == '\\t' || r == '\\n' || r == '\\r'
	})
	seen := make(map[string]bool)
	ips := make([]net.IP, 0, len(fields))
	for _, field := range fields {
		ip := net.ParseIP(strings.TrimSpace(field))
		if ip == nil || ip.IsUnspecified() || ip.IsMulticast() {
			continue
		}
		key := ip.String()
		if !seen[key] {
			seen[key] = true
			ips = append(ips, ip)
		}
	}
	return ips
}
'''
path.write_text(source, encoding="utf-8")
