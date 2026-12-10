#!/usr/bin/env python3
"""Add optional, fail-open Cloudflare Broker IP pinning to the pinned OpenRung client."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
path = root / "brokerapi/transport.go"
if not path.is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")

# Runtime override for the official Broker hostname; independent fronts remain.
def patch_file_once(file_path, old, new):
    content = file_path.read_text(encoding="utf-8")
    if content.count(old) != 1:
        raise SystemExit(f"{file_path}: expected exactly one patch anchor")
    file_path.write_text(content.replace(old, new), encoding="utf-8")

types_path = root / "brokerapi/types.go"
patch_file_once(types_path, '\t"net/http"', '\t"net"\n\t"net/http"\n\t"os"')
patch_file_once(types_path, '\tDefaultBrokerURL = "https://" + cloudflareBrokerHost + "/"\n', "")
patch_file_once(types_path, '\tDefaultHealthTimeout    = 4 * time.Second\n\tDefaultSpeedTestTimeout = 60 * time.Second\n)\n\n// Platform selects', """\tDefaultHealthTimeout    = 4 * time.Second
\tDefaultSpeedTestTimeout = 60 * time.Second
)

// DefaultBrokerURL is evaluated once at process start; invalid or empty
// OPENRUNG_BROKER_DOMAIN preserves the pinned upstream hostname.
var DefaultBrokerURL = configuredDefaultBrokerURL()

func configuredDefaultBrokerURL() string {
    host := strings.TrimSuffix(strings.TrimSpace(os.Getenv("OPENRUNG_BROKER_DOMAIN")), ".")
    if !validBrokerHostname(host) {
        host = cloudflareBrokerHost
    }
    return "https://" + strings.ToLower(host) + "/"
}

func validBrokerHostname(host string) bool {
    if len(host) < 3 || len(host) > 253 || net.ParseIP(host) != nil || !strings.Contains(host, ".") {
        return false
    }
    for _, label := range strings.Split(host, ".") {
        if len(label) == 0 || len(label) > 63 || label[0] == '-' || label[len(label)-1] == '-' {
            return false
        }
        for _, r := range label {
            if !((r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-') {
                return false
            }
        }
    }
    return true
}

// Platform selects""")
patch_file_once(types_path, '''\tif override {
\t\tadd(primary)
\t}''', '''\t// A configured IP pin belongs to the primary official Broker hostname.
\t// OpenWrt passes an empty primary for the default configuration, so use
\t// DefaultBrokerURL explicitly; adding the empty primary would silently
\t// leave CloudFront first and never exercise the pinned address.
\tif override {
\t\tadd(primary)
\t} else if len(configuredBrokerIPs()) != 0 {
\t\tadd(DefaultBrokerURL)
\t}''')
config_path = root / "connectcore/config.go"
config_text = config_path.read_text(encoding="utf-8")
config_text = config_text.replace("\tDefaultBrokerURL = brokerapi.DefaultBrokerURL\n", "")
config_text = config_text.replace("\tTelemetryBrokerURL = DefaultBrokerURL\n", "")
config_text = config_text.replace("const (\n", "var (\n\tDefaultBrokerURL = brokerapi.DefaultBrokerURL\n\tTelemetryBrokerURL = DefaultBrokerURL\n)\n\nconst (\n", 1)
config_path.write_text(config_text, encoding="utf-8")

def replace_once(old, new):
    global source
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"transport.go: expected exactly one patch anchor, found {count}: {old[:100]!r}")
    source = source.replace(old, new)

source = path.read_text(encoding="utf-8")
replace_once('''func isCloudflareBrokerAddress(address string) bool {
\thost, port, err := net.SplitHostPort(address)
\tif err != nil {
\t\treturn false
\t}
\thost = strings.TrimSuffix(host, ".")
\treturn port == "443" && strings.EqualFold(host, cloudflareBrokerHost)
}''', '''func isCloudflareBrokerAddress(address string) bool {
\thost, port, err := net.SplitHostPort(address)
\tif err != nil {
\t\treturn false
\t}
\thost = strings.TrimSuffix(host, ".")
\treturn port == "443" && strings.EqualFold(host, cloudflareBrokerHost)
}

func isConfiguredBrokerAddress(address string) bool {
\thost, port, err := net.SplitHostPort(address)
\tif err != nil {
\t\treturn false
\t}
\tparsed, parseErr := url.Parse(DefaultBrokerURL)
\tif parseErr != nil || parsed.Hostname() == "" {
\t\treturn false
\t}
\treturn port == "443" && strings.EqualFold(strings.TrimSuffix(host, "."), parsed.Hostname())
}''')
replace_once('''	"net/http"
	"strings"''', '''	"net/http"
	"net/url"
	"os"
	"strings"''')
replace_once('''	azureSNI          bool
}''', '''	azureSNI          bool
	brokerIPs         []net.IP
}''')
replace_once('''func (d *echDialer) dialTLSContext(ctx context.Context, network, address string) (net.Conn, error) {
	host, _, err := net.SplitHostPort(address)''', '''func (d *echDialer) dialTLSContext(ctx context.Context, network, address string) (net.Conn, error) {
	if isConfiguredBrokerAddress(address) && len(d.brokerIPs) != 0 {
		// Each candidate gets a complete ECH/retry/plain-TLS handshake against
		// one fixed IP. The original hostname remains in address, so TLS SNI,
		// ECH policy, HTTP Host and certificate verification are unchanged.
		for _, candidateIP := range d.brokerIPs {
			candidate := *d
			candidate.brokerIPs = nil
			originalDial := d.networkDial
			candidate.networkDial = func(dialCtx context.Context, dialNetwork, dialAddress string) (net.Conn, error) {
				if isConfiguredBrokerAddress(dialAddress) {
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
replace_once('''	dialer := &echDialer{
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

test_path = root / "brokerapi/transport_ip_override_test.go"
if test_path.exists():
    raise SystemExit("refusing to overwrite brokerapi/transport_ip_override_test.go")
test_path.write_text(r'''// SPDX-License-Identifier: GPL-3.0-or-later

package brokerapi

import (
	"context"
	"errors"
	"net"
	"reflect"
	"testing"
)

func TestBrokerIPPinningFallsBackToOriginalDNSAfterAllCandidatesFail(t *testing.T) {
	var calls []string
	dial := func(_ context.Context, _, address string) (net.Conn, error) {
		calls = append(calls, address)
		return nil, errors.New("simulated unreachable address")
	}
	d := &echDialer{
		networkDial: dial,
		state:       newECHConfigState(nil),
		echTimeout:  1,
		brokerIPs:   []net.IP{net.ParseIP("1.1.1.1"), net.ParseIP("2.2.2.2")},
	}
	_, err := d.dialTLSContext(context.Background(), "tcp", "broker.openrung.org:443")
	if err == nil {
		t.Fatal("expected all attempts to fail")
	}
	want := []string{
		"1.1.1.1:443", "1.1.1.1:443",
		"2.2.2.2:443", "2.2.2.2:443",
		"broker.openrung.org:443", "broker.openrung.org:443",
	}
	if !reflect.DeepEqual(calls, want) {
		t.Fatalf("dial order = %#v, want %#v", calls, want)
	}
}

func TestConfiguredBrokerIPsIgnoresInvalidAndDuplicateValues(t *testing.T) {
	t.Setenv("OPENRUNG_BROKER_IPS", "1.1.1.1,not-an-ip,1.1.1.1,0.0.0.0,224.0.0.1,2.2.2.2")
	got := configuredBrokerIPs()
	if len(got) != 2 || !got[0].Equal(net.ParseIP("1.1.1.1")) || !got[1].Equal(net.ParseIP("2.2.2.2")) {
		t.Fatalf("configuredBrokerIPs() = %v", got)
	}
}

func TestBrokerIPPinningOnlyMatchesConfiguredBrokerHTTPS(t *testing.T) {
	old := DefaultBrokerURL
	DefaultBrokerURL = "https://broker.custom.example/"
	defer func() { DefaultBrokerURL = old }()
	cases := map[string]bool{
		"broker.custom.example:443": true,
		"broker.custom.example.:443": true,
		"BROKER.CUSTOM.EXAMPLE:443": true,
		"broker.custom.example:80": false,
		"other.example:443": false,
		"relay.openrung.org:443": false,
	}
	for address, want := range cases {
		if got := isConfiguredBrokerAddress(address); got != want {
			t.Errorf("isConfiguredBrokerAddress(%q) = %v, want %v", address, got, want)
		}
	}
}

func TestBrokerCandidatesPrioritizeOfficialHostWhenIPPinIsConfigured(t *testing.T) {
	old := DefaultBrokerURL
	DefaultBrokerURL = "https://broker.openrung.org/"
	defer func() { DefaultBrokerURL = old }()
	t.Setenv("OPENRUNG_BROKER_IPS", "104.29.125.90")
	candidates := BrokerCandidates(DefaultBrokerURL)
	if len(candidates.URLs) < 3 {
		t.Fatalf("expected official Broker and independent fallback fronts, got %#v", candidates.URLs)
	}
	if candidates.URLs[0] != DefaultBrokerURL {
		t.Fatalf("first candidate = %q, want pinned official Broker %q", candidates.URLs[0], DefaultBrokerURL)
	}
	if candidates.URLs[1] != CloudFrontBrokerURL || candidates.URLs[2] != AzureBrokerURL {
		t.Fatalf("fallback order changed: %#v", candidates.URLs)
	}
}

func TestBrokerCandidatesKeepDefaultOrderWithoutIPPin(t *testing.T) {
	old := DefaultBrokerURL
	DefaultBrokerURL = "https://broker.openrung.org/"
	defer func() { DefaultBrokerURL = old }()
	t.Setenv("OPENRUNG_BROKER_IPS", "")
	candidates := BrokerCandidates(DefaultBrokerURL)
	if candidates.URLs[0] != CloudFrontBrokerURL || candidates.URLs[1] != AzureBrokerURL || candidates.URLs[2] != DefaultBrokerURL {
		t.Fatalf("default fallback order changed without pin: %#v", candidates.URLs)
	}
}

func TestBrokerCandidatesUseOfficialHostFirstForDefaultIPPin(t *testing.T) {
	old := DefaultBrokerURL
	DefaultBrokerURL = "https://" + cloudflareBrokerHost + "/"
	defer func() { DefaultBrokerURL = old }()
	t.Setenv("OPENRUNG_BROKER_IPS", "104.29.125.90")
	candidates := BrokerCandidates("")
	if len(candidates.URLs) < 3 {
		t.Fatalf("expected official Broker and independent fallback fronts, got %#v", candidates.URLs)
	}
	if candidates.URLs[0] != DefaultBrokerURL {
		t.Fatalf("first candidate = %q, want pinned official Broker %q", candidates.URLs[0], DefaultBrokerURL)
	}
	if candidates.URLs[1] != CloudFrontBrokerURL || candidates.URLs[2] != AzureBrokerURL {
		t.Fatalf("fallback order changed: %#v", candidates.URLs)
	}
}
func TestCustomBrokerHostnameDoesNotEnableCloudflareECH(t *testing.T) {
	old := DefaultBrokerURL
	DefaultBrokerURL = "https://broker.custom.example/"
	defer func() { DefaultBrokerURL = old }()
	if isCloudflareBrokerAddress("broker.custom.example:443") {
		t.Fatal("ordinary custom Broker hostname must not be classified as Cloudflare ECH")
	}
	if !isCloudflareBrokerAddress(cloudflareBrokerHost + ":443") {
		t.Fatal("the original Cloudflare Broker hostname must retain Cloudflare ECH classification")
	}
}
''', encoding="utf-8")

domain_test_path = root / "brokerapi/broker_domain_override_test.go"
if domain_test_path.exists():
    raise SystemExit("refusing to overwrite brokerapi/broker_domain_override_test.go")
domain_test_path.write_text(r'''// SPDX-License-Identifier: GPL-3.0-or-later

package brokerapi

import "testing"

func TestConfiguredDefaultBrokerURLUsesValidatedRuntimeHostname(t *testing.T) {
    t.Setenv("OPENRUNG_BROKER_DOMAIN", "Broker.Example.NET")
    if got := configuredDefaultBrokerURL(); got != "https://broker.example.net/" {
        t.Fatalf("configured URL = %q", got)
    }
}

func TestConfiguredDefaultBrokerURLFallsBackForInvalidHostname(t *testing.T) {
    for _, invalid := range []string{
        "", "https://broker.example.net", "broker.example.net:443",
        "127.0.0.1", "bad..example.net", "-bad.example.net",
        "bad-.example.net", "bad host.example.net", "a/../b",
    } {
        t.Setenv("OPENRUNG_BROKER_DOMAIN", invalid)
        if got := configuredDefaultBrokerURL(); got != DefaultBrokerURLFallbackForTest() {
            t.Errorf("invalid hostname %q produced %q", invalid, got)
        }
    }
}

func DefaultBrokerURLFallbackForTest() string {
    return "https://" + cloudflareBrokerHost + "/"
}
''', encoding="utf-8")

