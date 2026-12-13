#!/usr/bin/env python3
"""Apply the OpenWrt Linux direct-WAN socket protection patch to upstream OpenRung."""
from pathlib import Path
import json
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
if not (root / "cmd/client/host.go").is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")

def replace_once(path, old, new):
    file = root / path
    text = file.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected exactly one patch anchor, found {count}: {old[:90]!r}")
    file.write_text(text.replace(old, new), encoding="utf-8")

def write_new(path, content):
    file = root / path
    if file.exists():
        raise SystemExit(f"refusing to overwrite upstream file: {path}")
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(content, encoding="utf-8")

replace_once("cmd/client/host.go",
'''import (
	"errors"
	"runtime"
	"time"
''',
'''import (
	"context"
	"errors"
	"runtime"
	"time"
''')
replace_once("cmd/client/host.go",
'''	"github.com/openrung/openrung/connectcore/proxyconfig"

	"openrung/internal/clientstate"
''',
'''	"github.com/openrung/openrung/connectcore/proxyconfig"
	"github.com/openrung/openrung/punchcore"

	"openrung/internal/clientstate"
''')
replace_once("cmd/client/host.go",
'''type engineHost struct {
	engine *connectcore.Engine
	store  *clientstate.Store // nil when the config directory is unavailable
}''',
'''type engineHost struct {
	engine  *connectcore.Engine
	store   *clientstate.Store // nil when the config directory is unavailable
	initErr error              // platform network-protection initialization failure
}''')
replace_once("cmd/client/host.go",
'''	engine.PunchEstablisher = enginepunch.Establish
	engine.OSProxy = osProxyAdapter{ctrl: proxymode.New()}''',
'''	engine.PunchEstablisher = func(ctx context.Context, hub punchcore.HubClient, relayID string) (*connectcore.PunchPath, punchcore.PunchResult, error) {
		return enginepunch.EstablishWithProtector(ctx, hub, relayID, engine.SocketProtector)
	}
	host.initErr = configureSocketProtection(engine)
	engine.OSProxy = osProxyAdapter{ctrl: proxymode.New()}''')

replace_once("cmd/client/headless.go",
'''	host := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
	engine := host.engine''',
'''	host := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
	if host.initErr != nil {
		return fmt.Errorf("initialize direct-WAN socket protection: %w", host.initErr)
	}
	engine := host.engine''')

replace_once("cmd/client/tui.go",
'''	host := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
	engine := host.engine''',
'''	host := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
	if host.initErr != nil {
		return host.initErr
	}
	engine := host.engine''')

replace_once("internal/enginepunch/enginepunch.go",
'''	"github.com/openrung/openrung/punchcore"

	"openrung/internal/punch"''',
'''	"github.com/openrung/openrung/punchcore"
	"github.com/openrung/openrung/wsscore"

	"openrung/internal/punch"''')
replace_once("internal/enginepunch/enginepunch.go",
'''func Establish(ctx context.Context, hub punchcore.HubClient, relayID string) (*connectcore.PunchPath, punchcore.PunchResult, error) {
	dialer := &punch.Dialer{Hub: hub, RelayID: relayID}''',
'''func Establish(ctx context.Context, hub punchcore.HubClient, relayID string) (*connectcore.PunchPath, punchcore.PunchResult, error) {
	return EstablishWithProtector(ctx, hub, relayID, nil)
}

// EstablishWithProtector protects the UDP socket before the first reflector,
// rendezvous, punch, or QUIC datagram is sent. A refusal fails closed.
func EstablishWithProtector(ctx context.Context, hub punchcore.HubClient, relayID string, protector wsscore.SocketProtector) (*connectcore.PunchPath, punchcore.PunchResult, error) {
	dialer := &punch.Dialer{Hub: hub, RelayID: relayID, SocketProtector: protector}''')

replace_once("internal/punch/session.go",
'''	" github.com/openrung/openrung/punchcore"
)'''.replace('" github.com','"github.com'),
'''	"github.com/openrung/openrung/punchcore"
	"github.com/openrung/openrung/wsscore"
)''')
replace_once("internal/punch/session.go",
'''type Dialer struct {
	Hub     punchcore.HubClient
	RelayID string
	Logger  *slog.Logger
}''',
'''type Dialer struct {
	Hub              punchcore.HubClient
	RelayID          string
	Logger           *slog.Logger
	SocketProtector  wsscore.SocketProtector
}''')
replace_once("internal/punch/session.go",
'''	sock, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4zero, Port: 0})
	if err != nil {
		res.Reason = "socket"
		return nil, res, err
	}
	established := false''',
'''	sock, err := listenPunchUDP()
	if err != nil {
		res.Reason = "socket"
		return nil, res, err
	}
	if err := protectPacketConn(sock, d.SocketProtector); err != nil {
		_ = sock.Close()
		res.Reason = "socket"
		return nil, res, fmt.Errorf("protect punch UDP socket: %w", err)
	}
	established := false''')

replace_once("internal/punch/session.go",
'''	sock, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4zero, Port: 0})
	if err != nil {
		return fail("socket")
	}
''',
'''	sock, err := listenPunchUDP()
	if err != nil {
		return fail("socket")
	}
	if err := protectPacketConnDirect(sock); err != nil {
		_ = sock.Close()
		return fail("socket protection")
	}
''')

replace_once("connectcore/client/singbox_config.go",
'''				"network":         "tcp",
				"packet_encoding": "xudp",''',
'''				"network":         "tcp",
				"routing_mark":    20306,
				"tcp_fast_open":   true,
				"packet_encoding": "xudp",''')

replace_once("connectcore/client/singbox_config_test.go",
'''\tif proxy["server_port"].(float64) != 443 {
\t\tt.Fatalf("unexpected server port: %+v", proxy["server_port"])
\t}''',
'''\tif proxy["server_port"].(float64) != 443 {
\t\tt.Fatalf("unexpected server port: %+v", proxy["server_port"])
\t}
\tif proxy["routing_mark"].(float64) != 20306 {
\t\tt.Fatalf("VLESS upstream must use routing_mark 0x4f52, got %+v", proxy["routing_mark"])
\t}
\tif proxy["tcp_fast_open"] != true {
\t\tt.Fatalf("VLESS upstream must enable TCP Fast Open, got %+v", proxy["tcp_fast_open"])
\t}''')

# The OpenWrt package runs in proxy mode. sing-box's default "info" level
# logs every flow and DNS query; use "warn" only for this headless proxy mode
# to reduce hot-path logging overhead. Keep TUN/desktop defaults unchanged.
replace_once("connectcore/client/singbox_config.go",
'''\tlogLevel := input.LogLevel
\tif logLevel == "" {
\t\tlogLevel = "info"
\t}''',
'''\tlogLevel := input.LogLevel
\tif logLevel == "" {
\t\tlogLevel = "info"
\t\tif input.Mode == ModeProxy {
\t\t\tlogLevel = "warn"
\t\t}
\t}''')

replace_once("connectcore/client/singbox_config_test.go",
'''func TestBuildSingBoxProxyModeRequiresPort(t *testing.T) {''',
'''func TestBuildSingBoxProxyModeUsesWarnLogWithoutChangingTUNDefault(t *testing.T) {
\tnow := time.Date(2026, 6, 11, 12, 0, 0, 0, time.UTC)
\tproxyConfig, err := BuildSingBoxConfig(SingBoxConfigInput{
\t\tRelay: validRelay(now), Mode: ModeProxy, ProxyListenPort: 44025,
\t})
\tif err != nil {
\t\tt.Fatalf("build proxy config: %v", err)
\t}
\tvar proxyDecoded map[string]any
\tif err := json.Unmarshal(proxyConfig, &proxyDecoded); err != nil {
\t\tt.Fatal(err)
\t}
\tif got := proxyDecoded["log"].(map[string]any)["level"]; got != "warn" {
\t\tt.Fatalf("OpenWrt proxy log level = %v, want warn", got)
\t}

\ttunConfig, err := BuildSingBoxConfig(SingBoxConfigInput{Relay: validRelay(now)})
\tif err != nil {
\t\tt.Fatalf("build TUN config: %v", err)
\t}
\tvar tunDecoded map[string]any
\tif err := json.Unmarshal(tunConfig, &tunDecoded); err != nil {
\t\tt.Fatal(err)
\t}
\tif got := tunDecoded["log"].(map[string]any)["level"]; got != "info" {
\t\tt.Fatalf("TUN default log level = %v, want info", got)
\t}
}

func TestBuildSingBoxProxyModeRequiresPort(t *testing.T) {''')

write_new("cmd/client/socket_protection_linux.go", r'''//go:build linux

package main

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"os/exec"
	"strings"
	"syscall"

	"github.com/openrung/openrung/connectcore"
)

const linuxSocketMarkOption = 36 // Linux SO_MARK
const openRungDirectMark = 0x4f52

type linuxSocketProtector struct {
	setMark func(fd int, mark int) error
}

func (p linuxSocketProtector) Protect(fd int32) bool {
	if fd < 0 {
		return false
	}
	setter := p.setMark
	if setter == nil {
		setter = func(fd int, mark int) error {
			return syscall.SetsockoptInt(fd, syscall.SOL_SOCKET, linuxSocketMarkOption, mark)
		}
	}
	return setter(int(fd), openRungDirectMark) == nil
}

// configureSocketProtection runs before Engine.Start. It resolves upstream
// DNS from both netifd (the authoritative OpenWrt interface state) and
// resolver files. It still fails closed if no non-loopback upstream is found.
func configureSocketProtection(engine *connectcore.Engine) error {
	// OpenWrt LuCI persists this list in /etc/config/openrung; procd passes it
	// here. A configured list is authoritative and never falls back to system DNS.
	configured := strings.TrimSpace(os.Getenv("OPENRUNG_DNS_SERVERS"))
	var servers []string
	var err error
	if configured != "" {
		servers, err = parseConfiguredDNSServers(configured)
		if err != nil {
			return fmt.Errorf("invalid OpenRung DNS configuration: %w", err)
		}
	} else {
		// Compatibility for non-OpenWrt launches without a managed DNS list.
		servers, err = physicalDNSServers(
			"/tmp/resolv.conf.d/resolv.conf.auto",
			"/tmp/resolv.conf.d/resolv.conf",
			"/etc/resolv.conf",
		)
		if err != nil {
			return err
		}
	}
	if len(servers) == 0 {
		return errors.New("no usable DNS server configured; refusing an unprotected DNS fallback")
	}
	engine.SocketProtector = linuxSocketProtector{}
	engine.SetDNSServers(servers)
	return nil
}

// parseConfiguredDNSServers accepts IP literals only and preserves the
// configured order used by the protected resolver for DNS failover.
func parseConfiguredDNSServers(raw string) ([]string, error) {
	fields := strings.FieldsFunc(raw, func(r rune) bool {
		return r == '\n' || r == '\r' || r == ',' || r == ';' || r == ' ' || r == '\t'
	})
	servers := make([]string, 0, len(fields))
	seen := make(map[string]bool)
	for _, field := range fields {
		ip := net.ParseIP(strings.TrimSpace(field))
		if ip == nil || ip.IsUnspecified() || ip.IsLoopback() || ip.IsMulticast() || ip.IsLinkLocalUnicast() {
			return nil, fmt.Errorf("invalid DNS IP address %q", field)
		}
		value := ip.String()
		if !seen[value] {
			seen[value] = true
			servers = append(servers, value)
		}
	}
	if len(servers) == 0 {
		return nil, errors.New("at least one DNS IP address is required")
	}
	return servers, nil
}

type netifdDump struct {
	Interfaces []struct {
		Name      string   `json:"interface"`
		Up        bool     `json:"up"`
		Device    string   `json:"device"`
		L3Device  string   `json:"l3_device"`
		DNSServer []string `json:"dns-server"`
	} `json:"interface"`
}

func netifdPhysicalDNSServers() ([]string, error) {
	output, err := exec.Command("ubus", "call", "network.interface", "dump").Output()
	if err != nil {
		return nil, fmt.Errorf("query netifd DNS state via ubus: %w", err)
	}
	var dump netifdDump
	if err := json.Unmarshal(output, &dump); err != nil {
		return nil, fmt.Errorf("decode netifd interface dump: %w", err)
	}
	var servers []string
	seen := make(map[string]bool)
	for _, iface := range dump.Interfaces {
		if !iface.Up || iface.Name == "loopback" || iface.Device == "lo" || iface.L3Device == "lo" {
			continue
		}
		for _, value := range iface.DNSServer {
			ip := net.ParseIP(value)
			if ip == nil || ip.IsLoopback() || ip.IsUnspecified() || ip.IsMulticast() || ip.IsLinkLocalUnicast() {
				continue
			}
			value = ip.String()
			if !seen[value] {
				seen[value] = true
				servers = append(servers, value)
			}
		}
	}
	return servers, nil
}

func physicalDNSServers(paths ...string) ([]string, error) {
	seen := make(map[string]bool)
	var servers []string
	var readErr error
	add := func(value string) {
		ip := net.ParseIP(value)
		if ip == nil || ip.IsLoopback() || ip.IsUnspecified() || ip.IsMulticast() || ip.IsLinkLocalUnicast() {
			return
		}
		value = ip.String()
		if !seen[value] {
			seen[value] = true
			servers = append(servers, value)
		}
	}

	// netifd reports per-interface upstream DNS even when dnsmasq has made
	// /etc/resolv.conf point at 127.0.0.1. This is the primary OpenWrt source.
	if upstream, err := netifdPhysicalDNSServers(); err != nil {
		readErr = errors.Join(readErr, err)
	} else {
		for _, value := range upstream {
			add(value)
		}
	}

	for _, path := range paths {
		f, err := os.Open(path)
		if err != nil {
			if !os.IsNotExist(err) {
				readErr = errors.Join(readErr, fmt.Errorf("%s: %w", path, err))
			}
			continue
		}
		scanner := bufio.NewScanner(f)
		for scanner.Scan() {
			fields := strings.Fields(strings.SplitN(scanner.Text(), "#", 2)[0])
			if len(fields) >= 2 && fields[0] == "nameserver" {
				add(fields[1])
			}
		}
		if err := scanner.Err(); err != nil {
			readErr = errors.Join(readErr, fmt.Errorf("%s: %w", path, err))
		}
		_ = f.Close()
	}
	if len(servers) == 0 && readErr != nil {
		return nil, fmt.Errorf("read physical DNS configuration: %w", readErr)
	}
	return servers, nil
}
''')


write_new("cmd/client/singbox_socket_mark_linux_test.go", r'''//go:build linux

package main

import (
	"context"
	"net"
	"net/netip"
	"syscall"
	"testing"
	"time"

	singdialer "github.com/sagernet/sing-box/common/dialer"
	"github.com/sagernet/sing-box/option"
	M "github.com/sagernet/sing/common/metadata"
)

// Exercises the sing-box dialer used by VLESS, then reads SO_MARK from the
// actual connected kernel socket. This is not a plain Go net.Dialer test.
func TestSingBoxVLESSDialerAppliesKernelSocketMarkIPv6(t *testing.T) {
	listener, err := net.Listen("tcp6", "[::1]:0")
	if err != nil { t.Fatalf("IPv6 loopback unavailable in test runner: %v", err) }
	defer listener.Close()
	go func() { conn, e := listener.Accept(); if e == nil { _ = conn.Close() } }()
	dialer, err := singdialer.NewDefault(context.Background(), option.DialerOptions{AbstractDialerOptions: option.AbstractDialerOptions{RoutingMark: 0x4f52}})
	if err != nil { t.Fatal(err) }
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second); defer cancel()
	target := M.SocksaddrFromNetIP(netip.MustParseAddrPort(listener.Addr().String()))
	conn, err := dialer.DialContext(ctx, "tcp", target)
	if err != nil { t.Fatalf("sing-box IPv6 VLESS dial: %v", err) }
	defer conn.Close()
	sc, ok := conn.(syscall.Conn); if !ok { t.Fatal("IPv6 connection does not expose syscall.Conn") }
	raw, err := sc.SyscallConn(); if err != nil { t.Fatal(err) }
	var mark int; var markErr error
	if err := raw.Control(func(fd uintptr) { mark, markErr = syscall.GetsockoptInt(int(fd), syscall.SOL_SOCKET, 36) }); err != nil { t.Fatal(err) }
	if markErr != nil { t.Fatal(markErr) }
	if mark != 0x4f52 { t.Fatalf("IPv6 VLESS SO_MARK=%#x, want 0x4f52", mark) }
}

func TestSingBoxVLESSDialerAppliesKernelSocketMark4F52(t *testing.T) {
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer listener.Close()
	go func() {
		conn, acceptErr := listener.Accept()
		if acceptErr == nil { _ = conn.Close() }
	}()

	dialer, err := singdialer.NewDefault(context.Background(), option.DialerOptions{AbstractDialerOptions: option.AbstractDialerOptions{RoutingMark: 0x4f52}})
	if err != nil { t.Fatalf("create sing-box dialer with routing_mark=0x4f52: %v", err) }

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	target := M.SocksaddrFromNetIP(netip.MustParseAddrPort(listener.Addr().String()))
	conn, err := dialer.DialContext(ctx, "tcp", target)
	if err != nil { t.Fatalf("sing-box protected TCP dial: %v", err) }
	defer conn.Close()

	syscallConn, ok := conn.(syscall.Conn)
	if !ok { t.Fatal("sing-box TCP connection does not expose syscall.Conn") }
	raw, err := syscallConn.SyscallConn()
	if err != nil { t.Fatal(err) }
	var mark int
	var markErr error
	if err := raw.Control(func(fd uintptr) {
		mark, markErr = syscall.GetsockoptInt(int(fd), syscall.SOL_SOCKET, 36)
	}); err != nil { t.Fatal(err) }
	if markErr != nil { t.Fatal(markErr) }
	if mark != 0x4f52 { t.Fatalf("actual sing-box VLESS socket SO_MARK=%#x, want 0x4f52", mark) }
}
''')

write_new("cmd/client/socket_protection_other.go", r'''//go:build !linux

package main

import "github.com/openrung/openrung/connectcore"

// Other platforms retain their native routing behavior. The OpenWrt package
// builds Linux, where configureSocketProtection installs SO_MARK protection.
func configureSocketProtection(_ *connectcore.Engine) error { return nil }
''')

write_new("cmd/client/socket_protection_linux_test.go", r'''//go:build linux

package main

import (
	"context"
	"net"
	"reflect"
	"testing"
	"time"

	"github.com/miekg/dns"
	"github.com/openrung/openrung/wsscore"
)

type recordingProtector struct {
	calls int
	fd    int32
}

func (p *recordingProtector) Protect(fd int32) bool {
	p.calls++
	p.fd = fd
	return true
}

func TestLinuxSocketProtectorSetsDirectMark(t *testing.T) {
	called := false
	p := linuxSocketProtector{setMark: func(fd, mark int) error {
		called = true
		if fd != 123 || mark != openRungDirectMark {
			t.Fatalf("SetSockopt(fd=%d, mark=%#x), want fd=123 mark=0x4f52", fd, mark)
		}
		return nil
	}}
	if !p.Protect(123) || !called {
		t.Fatal("SO_MARK setter was not called successfully")
	}
}

func TestProtectedTCPDialCallsProtector(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer ln.Close()
	go func() { c, e := ln.Accept(); if e == nil { _ = c.Close() } }()
	protector := &recordingProtector{}
	d := net.Dialer{Timeout: time.Second, Control: wsscore.SocketControl(protector)}
	c, err := d.Dial("tcp", ln.Addr().String())
	if err != nil { t.Fatal(err) }
	_ = c.Close()
	if protector.calls == 0 || protector.fd <= 0 {
		t.Fatal("TCP socket did not pass through the socket protector")
	}
}

func TestProtectedDNSQueryCallsProtector(t *testing.T) {
	pc, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer pc.Close()
	server := &dns.Server{PacketConn: pc, Handler: dns.HandlerFunc(func(w dns.ResponseWriter, r *dns.Msg) {
		m := new(dns.Msg)
		m.SetReply(r)
		m.Answer = append(m.Answer, &dns.A{Hdr: dns.RR_Header{Name: r.Question[0].Name, Rrtype: dns.TypeA, Class: dns.ClassINET, Ttl: 30}, A: net.ParseIP("192.0.2.10").To4()})
		_ = w.WriteMsg(m)
	})}
	go func() { _ = server.ActivateAndServe() }()
	defer server.Shutdown()

	protector := &recordingProtector{}
	resolver := wsscore.ProtectedResolver(protector, []string{pc.LocalAddr().String()})
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	ips, err := resolver.LookupHost(ctx, "openrung-protection-test.invalid")
	if err != nil { t.Fatal(err) }
	if len(ips) == 0 { t.Fatal("protected DNS lookup returned no addresses") }
	if protector.calls == 0 { t.Fatal("DNS query socket did not pass through the socket protector") }
}

func TestProtectedDNSQuerySetsKernelSocketMark4F52(t *testing.T) {
	pc, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer pc.Close()
	server := &dns.Server{PacketConn: pc, Handler: dns.HandlerFunc(func(w dns.ResponseWriter, r *dns.Msg) {
		m := new(dns.Msg); m.SetReply(r)
		m.Answer = append(m.Answer, &dns.A{Hdr: dns.RR_Header{Name:r.Question[0].Name, Rrtype:dns.TypeA, Class:dns.ClassINET, Ttl:30}, A:net.ParseIP("192.0.2.11").To4()})
		_ = w.WriteMsg(m)
	})}
	go func(){ _ = server.ActivateAndServe() }()
	defer server.Shutdown()
	var observed int
	protector := linuxSocketProtector{setMark: func(fd, mark int) error {
		if err := syscall.SetsockoptInt(fd, syscall.SOL_SOCKET, linuxSocketMarkOption, mark); err != nil { return err }
		value, err := syscall.GetsockoptInt(fd, syscall.SOL_SOCKET, linuxSocketMarkOption)
		if err == nil { observed = value }
		return err
	}}
	resolver := wsscore.ProtectedResolver(protector, []string{pc.LocalAddr().String()})
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second); defer cancel()
	if _, err := resolver.LookupHost(ctx, "dns-mark-test.invalid"); err != nil { t.Fatal(err) }
	if observed != 0x4f52 { t.Fatalf("DNS socket SO_MARK=%#x, want 0x4f52", observed) }
}

func TestProtectedIPv6DNSQuerySetsKernelSocketMark4F52(t *testing.T) {
	pc, err := net.ListenPacket("udp6", "[::1]:0")
	if err != nil { t.Fatalf("IPv6 loopback unavailable: %v", err) }
	defer pc.Close()
	server := &dns.Server{PacketConn: pc, Handler: dns.HandlerFunc(func(w dns.ResponseWriter, r *dns.Msg) {
		m := new(dns.Msg); m.SetReply(r)
		switch r.Question[0].Qtype {
		case dns.TypeAAAA:
			m.Answer = append(m.Answer, &dns.AAAA{Hdr: dns.RR_Header{Name:r.Question[0].Name, Rrtype:dns.TypeAAAA, Class:dns.ClassINET, Ttl:30}, AAAA:net.ParseIP("2001:db8::12")})
		case dns.TypeA:
			m.Answer = append(m.Answer, &dns.A{Hdr: dns.RR_Header{Name:r.Question[0].Name, Rrtype:dns.TypeA, Class:dns.ClassINET, Ttl:30}, A:net.ParseIP("192.0.2.12").To4()})
		}
		_ = w.WriteMsg(m)
	})}
	go func(){ _ = server.ActivateAndServe() }()
	defer server.Shutdown()
	var observed int
	protector := linuxSocketProtector{setMark: func(fd, mark int) error {
		if err := syscall.SetsockoptInt(fd, syscall.SOL_SOCKET, linuxSocketMarkOption, mark); err != nil { return err }
		value, err := syscall.GetsockoptInt(fd, syscall.SOL_SOCKET, linuxSocketMarkOption)
		if err == nil { observed = value }
		return err
	}}
	resolver := wsscore.ProtectedResolver(protector, []string{pc.LocalAddr().String()})
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second); defer cancel()
	if _, err := resolver.LookupHost(ctx, "dns-ipv6-mark-test.invalid"); err != nil { t.Fatal(err) }
	if observed != 0x4f52 { t.Fatalf("IPv6 DNS socket SO_MARK=%#x, want 0x4f52", observed) }
}

func TestParseConfiguredDNSServers(t *testing.T) {
	got, err := parseConfiguredDNSServers("223.5.5.5\n223.6.6.6\n119.29.29.29\n119.28.28.28")
	if err != nil { t.Fatal(err) }
	want := []string{"223.5.5.5", "223.6.6.6", "119.29.29.29", "119.28.28.28"}
	if !reflect.DeepEqual(got, want) { t.Fatalf("got %v, want %v", got, want) }
	got, err = parseConfiguredDNSServers("223.5.5.5,223.5.5.5,2001:4860:4860::8888")
	if err != nil { t.Fatal(err) }
	if !reflect.DeepEqual(got, []string{"223.5.5.5", "2001:4860:4860::8888"}) { t.Fatalf("unexpected normalized list: %v", got) }
	for _, bad := range []string{"dns.example.com", "127.0.0.1", "0.0.0.0", "224.0.0.1"} {
		if _, err := parseConfiguredDNSServers(bad); err == nil { t.Errorf("expected %q to be rejected", bad) }
	}
}
''')

replace_once("cmd/client/socket_protection_linux_test.go",
'''	"net"
	"reflect"
	"testing"''',
'''	"net"
	"reflect"
	"syscall"
	"testing"''')

replace_once("cmd/client/socket_protection_linux_test.go",
'''func TestProtectedTCPDialCallsProtector(t *testing.T) {''',
'''func TestLinuxTCPDialHasActualSocketMark4F52(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer ln.Close()
	go func() { c, e := ln.Accept(); if e == nil { _ = c.Close() } }()
	d := net.Dialer{Timeout: time.Second, Control: wsscore.SocketControl(linuxSocketProtector{})}
	c, err := d.Dial("tcp", ln.Addr().String())
	if err != nil { t.Fatalf("protected TCP dial: %v", err) }
	defer c.Close()
	sc, ok := c.(syscall.Conn)
	if !ok { t.Fatal("TCP connection does not expose syscall.Conn") }
	raw, err := sc.SyscallConn()
	if err != nil { t.Fatal(err) }
	var mark int
	var markErr error
	if err := raw.Control(func(fd uintptr) {
		mark, markErr = syscall.GetsockoptInt(int(fd), syscall.SOL_SOCKET, linuxSocketMarkOption)
	}); err != nil { t.Fatal(err) }
	if markErr != nil { t.Fatal(markErr) }
	if mark != 0x4f52 { t.Fatalf("TCP SO_MARK=%#x, want 0x4f52", mark) }
}

func TestLinuxTCPDialFailsClosedWhenMarkCannotBeSet(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer ln.Close()
	d := net.Dialer{Timeout: time.Second, Control: wsscore.SocketControl(linuxSocketProtector{
		setMark: func(int, int) error { return syscall.EPERM },
	})}
	_, err = d.Dial("tcp", ln.Addr().String())
	if err == nil || !wsscore.IsSocketProtectionFailed(err) {
		t.Fatalf("expected fail-closed socket protection error, got %v", err)
	}
}

func TestProtectedTCPDialCallsProtector(t *testing.T) {''')

write_new("internal/punch/socket_protection_other.go", r'''//go:build !linux

package punch

import (
	"net"

	"github.com/openrung/openrung/wsscore"
)

// Non-Linux clients retain their platform-native socket policy.
func protectPacketConn(net.PacketConn, wsscore.SocketProtector) error { return nil }
func listenPunchUDP() (*net.UDPConn, error) {
	return net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4zero, Port: 0})
}
func protectPacketConnDirect(net.PacketConn) error { return nil }
''')

write_new("internal/punch/socket_protection.go", r'''//go:build linux

package punch

import (
	"context"
	"errors"
	"fmt"
	"net"
	"syscall"

	"github.com/openrung/openrung/wsscore"
)

// protectPacketConn marks the already-created UDP socket before the caller can
// send a reflector, rendezvous, punch, or QUIC packet. It never retries with an
// unprotected socket.
// listenPunchUDP prefers an IPv6 dual-stack socket and falls back to IPv4
// when IPv6 is unavailable. The caller applies SO_MARK before sending packets.
func listenPunchUDP() (*net.UDPConn, error) {
	lc := net.ListenConfig{Control: func(network, address string, c syscall.RawConn) error {
		var setErr error
		if err := c.Control(func(fd uintptr) {
			setErr = syscall.SetsockoptInt(int(fd), syscall.IPPROTO_IPV6, syscall.IPV6_V6ONLY, 0)
		}); err != nil { return err }
		return setErr
	}}
	pc, err := lc.ListenPacket(context.Background(), "udp6", "[::]:0")
	if err == nil {
		udp, ok := pc.(*net.UDPConn)
		if !ok { _ = pc.Close(); return nil, errors.New("dual-stack UDP listener is not UDPConn") }
		return udp, nil
	}
	return net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4zero, Port: 0})
}

type directPunchSocketProtector struct{}
func (directPunchSocketProtector) Protect(fd int32) bool {
	return syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, 36, 0x4f52) == nil
}
func protectPacketConnDirect(pc net.PacketConn) error {
	return protectPacketConn(pc, directPunchSocketProtector{})
}

func protectPacketConn(packetConn net.PacketConn, protector wsscore.SocketProtector) error {
	if protector == nil {
		return errors.New("UDP socket protector is required on Linux; refusing an unprotected socket")
	}
	sc, ok := packetConn.(syscall.Conn)
	if !ok {
		return errors.New("UDP socket does not expose a raw descriptor")
	}
	raw, err := sc.SyscallConn()
	if err != nil {
		return fmt.Errorf("get UDP socket descriptor: %w", err)
	}
	var protectErr error
	if err := raw.Control(func(fd uintptr) {
		const maxInt32 = uintptr(1<<31 - 1)
		if fd > maxInt32 || !protector.Protect(int32(fd)) {
			protectErr = wsscore.ErrSocketProtectionFailed
		}
	}); err != nil {
		return fmt.Errorf("control UDP socket: %w", err)
	}
	if protectErr != nil {
		return protectErr
	}
	return nil
}
''')

write_new("internal/punch/socket_protection_test.go", r'''//go:build linux

package punch

import (
	"net"
	"syscall"
	"testing"
)

type testSocketProtector struct {
	calls int
	fd    int32
	ok    bool
}
func (p *testSocketProtector) Protect(fd int32) bool {
	p.calls++
	p.fd = fd
	return p.ok
}

func TestProtectPacketConnMarksUDPBeforeUse(t *testing.T) {
	conn, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer conn.Close()
	protector := &testSocketProtector{ok: true}
	if err := protectPacketConn(conn, protector); err != nil { t.Fatal(err) }
	if protector.calls != 1 || protector.fd <= 0 {
		t.Fatalf("protector calls=%d fd=%d, want one valid UDP fd", protector.calls, protector.fd)
	}
}

type kernelMarkProtector struct { mark int; err error }
func (p *kernelMarkProtector) Protect(fd int32) bool {
	if err := syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, 36, 0x4f52); err != nil { p.err = err; return false }
	mark, err := syscall.GetsockoptInt(int(fd), syscall.SOL_SOCKET, 36)
	if err != nil { p.err = err; return false }
	p.mark = mark
	return mark == 0x4f52
}

func TestListenPunchUDPUsesIPv6AndKernelMark(t *testing.T) {
	conn, err := listenPunchUDP()
	if err != nil { t.Fatal(err) }
	defer conn.Close()
	addr, ok := conn.LocalAddr().(*net.UDPAddr)
	if !ok || addr.IP.To4() != nil { t.Fatalf("punch socket is not IPv6 dual-stack: %v", conn.LocalAddr()) }
	protector := &kernelMarkProtector{}
	if err := protectPacketConn(conn, protector); err != nil { t.Fatalf("protect IPv6 punch socket: %v", err) }
	if protector.mark != 0x4f52 { t.Fatalf("IPv6 punch SO_MARK=%#x, want 0x4f52", protector.mark) }
}

func TestProtectPacketConnKernelSocketMark4F52(t *testing.T) {
	conn, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer conn.Close()
	protector := &kernelMarkProtector{}
	if err := protectPacketConn(conn, protector); err != nil { t.Fatalf("protect UDP socket: %v", err) }
	if protector.mark != 0x4f52 { t.Fatalf("UDP SO_MARK=%#x, want 0x4f52", protector.mark) }
}

func TestProtectPacketConnFailsClosed(t *testing.T) {
	if err := protectPacketConn(nil, nil); err == nil {
		t.Fatal("nil protector must fail closed on Linux")
	}
	conn, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer conn.Close()
	protector := &testSocketProtector{ok: false}
	if err := protectPacketConn(conn, protector); err == nil {
		t.Fatal("expected protection refusal to fail closed")
	}
	if protector.calls != 1 { t.Fatalf("protector called %d times, want 1", protector.calls) }
}
''')


# The engine publishes CONNECTED before its asynchronous DNS hook completes.
# Synchronize integration assertions on the actual hook calls.
replace_once("connectcore/tun_test.go", '''	waitForStatus(t, s, StatusConnected)
	servers, restores := dns.calls()
	if len(servers) != 1 || servers[0] != client.DefaultTunnelDNSAddress {''', '''	waitForStatus(t, s, StatusConnected)
	deadline := time.Now().Add(5 * time.Second)
	for {
		servers, _ := dns.calls()
		if len(servers) == 1 { break }
		if time.Now().After(deadline) { t.Fatalf("timed out waiting for tunnel DNS activation; calls=%v", servers) }
		time.Sleep(10 * time.Millisecond)
	}
	servers, restores := dns.calls()
	if len(servers) != 1 || servers[0] != client.DefaultTunnelDNSAddress {''')
replace_once("connectcore/tun_test.go", '''	waitForStatus(t, s, StatusConnected)
	servers, restores := dns.calls()
	if len(restores) != 3 || restores[2] != leftover {''', '''	waitForStatus(t, s, StatusConnected)
	deadline := time.Now().Add(5 * time.Second)
	for {
		servers, restores := dns.calls()
		if len(restores) >= 3 && len(servers) >= 1 { break }
		if time.Now().After(deadline) { t.Fatalf("timed out waiting for DNS restore and tunnel activation; sets=%v restores=%v", servers, restores) }
		time.Sleep(10 * time.Millisecond)
	}
	servers, restores := dns.calls()
	if len(restores) != 3 || restores[2] != leftover {''')
# Keep checked-in upstream golden fixtures aligned with the intentional
# sing-box VLESS routing_mark=0x4f52 addition. Fail loudly if fixture layout
# changes so the regression tests cannot silently lose coverage.
golden_dir = root / "connectcore/client/testdata/singbox"
if golden_dir.is_dir():
    updated = 0
    for golden in sorted(golden_dir.glob("*.golden.json")):
        data = json.loads(golden.read_text(encoding="utf-8"))
        changed = False
        for outbound in data.get("outbounds", []):
            if outbound.get("tag") == "proxy" and outbound.get("type") == "vless":
                if outbound.get("routing_mark") != 20306:
                    outbound["routing_mark"] = 20306
                    changed = True
        if changed:
            golden.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            updated += 1
    if updated == 0:
        raise SystemExit(f"no VLESS proxy golden fixtures updated under {golden_dir}")
    print(f"Updated {updated} sing-box VLESS golden fixtures with routing_mark=20306")

print("OpenRung Linux direct-WAN socket protection patch applied.")
