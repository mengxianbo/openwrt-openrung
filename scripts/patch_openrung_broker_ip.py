#!/usr/bin/env python3
"""Apply one optional IPv4 pin to the exact Cloudflare Broker origin only."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
path = root / "brokerapi/transport.go"
if not path.is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")

source = path.read_text(encoding="utf-8")

def replace_once(old, new):
    global source
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"transport.go: expected one patch anchor, found {count}: {old[:90]!r}")
    source = source.replace(old, new)

replace_once('\t"net/http"\n\t"strings"', '\t"net/http"\n\t"os"\n\t"strings"')
replace_once('\tazureSNI          bool\n}', '\tazureSNI          bool\n\tbrokerIP          net.IP\n}')
replace_once(
'''func (d *echDialer) dialTLSContext(ctx context.Context, network, address string) (net.Conn, error) {
\thost, _, err := net.SplitHostPort(address)''',
'''func (d *echDialer) dialTLSContext(ctx context.Context, network, address string) (net.Conn, error) {
\tif isCloudflareBrokerAddress(address) && d.brokerIP != nil {
\t\tcandidate := *d
\t\tcandidateIP := d.brokerIP
\t\tcandidate.brokerIP = nil
\t\toriginalDial := d.networkDial
\t\tcandidate.networkDial = func(dialCtx context.Context, dialNetwork, dialAddress string) (net.Conn, error) {
\t\t\tif isCloudflareBrokerAddress(dialAddress) {
\t\t\t\t_, port, splitErr := net.SplitHostPort(dialAddress)
\t\t\t\tif splitErr != nil {
\t\t\t\t\treturn nil, splitErr
\t\t\t\t}
\t\t\t\tdialAddress = net.JoinHostPort(candidateIP.String(), port)
\t\t\t}
\t\t\treturn originalDial(dialCtx, dialNetwork, dialAddress)
\t\t}
\t\tconn, err := candidate.dialTLSContextOriginal(ctx, network, address)
\t\tif err == nil || ctx.Err() != nil {
\t\t\tif ctx.Err() != nil && err != nil {
\t\t\t\treturn nil, ctx.Err()
\t\t\t}
\t\t\treturn conn, err
\t\t}
\t\t// Custom-IP failure must not break the built-in DNS/ECH behavior.
\t\tfallback := *d
\t\tfallback.brokerIP = nil
\t\treturn fallback.dialTLSContextOriginal(ctx, network, address)
\t}
\treturn d.dialTLSContextOriginal(ctx, network, address)
}

func (d *echDialer) dialTLSContextOriginal(ctx context.Context, network, address string) (net.Conn, error) {
\thost, _, err := net.SplitHostPort(address)''')
replace_once(
'''\tdialer := &echDialer{
\t\tazureSNI:          azureSNI,
\t\tnetworkDial:       transport.DialContext,
\t\tbaseTLSConfig:     transport.TLSClientConfig,
\t\tstate:             state,
\t\techTimeout:        echTimeout,
\t\ttlsHandshakeLimit: transport.TLSHandshakeTimeout,
\t}''',
'''\tdialer := &echDialer{
\t\tazureSNI:          azureSNI,
\t\tnetworkDial:       transport.DialContext,
\t\tbaseTLSConfig:     transport.TLSClientConfig,
\t\tstate:             state,
\t\techTimeout:        echTimeout,
\t\ttlsHandshakeLimit: transport.TLSHandshakeTimeout,
\t\tbrokerIP:          configuredBrokerIP(),
\t}''')
source += '''
// configuredBrokerIP accepts one IPv4 literal. Empty or invalid values preserve DNS.
func configuredBrokerIP() net.IP {
\traw := strings.TrimSpace(os.Getenv("OPENRUNG_BROKER_IP"))
\tif raw == "" {
\t\treturn nil
\t}
\tip := net.ParseIP(raw)
\tif ip == nil || ip.To4() == nil || ip.IsUnspecified() || ip.IsMulticast() {
\t\treturn nil
\t}
\treturn ip.To4()
}
'''
path.write_text(source, encoding="utf-8")

test_path = root / "brokerapi/transport_ip_override_test.go"
if test_path.exists():
    raise SystemExit("refusing to overwrite existing Broker IP test")
test_path.write_text(r'''// SPDX-License-Identifier: GPL-3.0-or-later
package brokerapi

import (
    "context"
    "errors"
    "net"
    "reflect"
    "testing"
)

func TestBrokerIPPinningFallsBackToDNS(t *testing.T) {
    var calls []string
    dial := func(_ context.Context, _, address string) (net.Conn, error) {
        calls = append(calls, address)
        return nil, errors.New("simulated connection failure")
    }
    d := &echDialer{
        networkDial: dial,
        state: newECHConfigState(nil),
        echTimeout: 1,
        brokerIP: net.ParseIP("104.29.125.90").To4(),
    }
    _, err := d.dialTLSContext(context.Background(), "tcp", "broker.openrung.org:443")
    if err == nil { t.Fatal("expected failure") }
    want := []string{
        "104.29.125.90:443", "104.29.125.90:443",
        "broker.openrung.org:443", "broker.openrung.org:443",
    }
    if !reflect.DeepEqual(calls, want) {
        t.Fatalf("dial order = %#v, want %#v", calls, want)
    }
}

func TestConfiguredBrokerIPAcceptsOneIPv4Only(t *testing.T) {
    t.Setenv("OPENRUNG_BROKER_IP", "104.29.125.90")
    if got := configuredBrokerIP(); !got.Equal(net.ParseIP("104.29.125.90")) {
        t.Fatalf("unexpected IP: %v", got)
    }
    for _, raw := range []string{"", "not-an-ip", "::1", "0.0.0.0", "224.0.0.1"} {
        t.Setenv("OPENRUNG_BROKER_IP", raw)
        if got := configuredBrokerIP(); got != nil {
            t.Fatalf("configuredBrokerIP(%q) = %v, want nil", raw, got)
        }
    }
}

func TestBrokerIPDoesNotRewriteOtherHosts(t *testing.T) {
    var calls []string
    d := &echDialer{
        networkDial: func(_ context.Context, _, address string) (net.Conn, error) {
            calls = append(calls, address)
            return nil, errors.New("stop")
        },
        state: newECHConfigState(nil),
        brokerIP: net.ParseIP("104.29.125.90").To4(),
    }
    _, _ = d.dialTLSContext(context.Background(), "tcp", "example.com:443")
    if len(calls) != 1 || calls[0] != "example.com:443" {
        t.Fatalf("non-Broker host was rewritten: %v", calls)
    }
}
''', encoding="utf-8")
