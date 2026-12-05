#!/usr/bin/env python3
"""Add an opt-in loopback DNS forwarder for OpenWrt's native dnsmasq.

The listener accepts UDP and TCP DNS on 127.0.0.1:44027 and forwards each
query as DNS-over-TCP through OpenRung's existing local SOCKS5 endpoint
127.0.0.1:44025. It never opens a direct resolver socket.
"""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
headless = root / "cmd/client/headless.go"
if not headless.is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")

linux = r'''//go:build linux

package main

import (
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	openWrtDNSListen = "127.0.0.1:44027"
	openWrtDNSProxyDefault = "127.0.0.1:44025"
	openWrtDNSMaxConcurrent = 128
	openWrtDNSTimeout = 8 * time.Second
)

type openWrtDNSServer struct {
	udp net.PacketConn
	tcp net.Listener
	proxy string
	servers []net.IP
	sem chan struct{}
	wg sync.WaitGroup
}

func startOpenWrtDNS() (func(), error) {
	proxyPort := strings.TrimSpace(os.Getenv("OPENRUNG_PROXY_PORT"))
	if proxyPort == "" { proxyPort = "44025" }
	if _, err := strconv.Atoi(proxyPort); err != nil { return nil, fmt.Errorf("invalid OpenRung proxy port: %w", err) }
	proxy := net.JoinHostPort("127.0.0.1", proxyPort)

	primary := strings.TrimSpace(os.Getenv("OPENRUNG_DNS_PRIMARY"))
	secondary := strings.TrimSpace(os.Getenv("OPENRUNG_DNS_SECONDARY"))
	if primary == "" { primary = "1.1.1.1" }
	if secondary == "" { secondary = "8.8.8.8" }
	servers := make([]net.IP, 0, 2)
	for _, raw := range []string{primary, secondary} {
		ip := net.ParseIP(raw)
		if ip == nil || ip.IsUnspecified() || ip.IsLoopback() || ip.IsMulticast() || ip.IsLinkLocalUnicast() {
			return nil, fmt.Errorf("invalid system DNS upstream IP %q", raw)
		}
		duplicate := false
		for _, old := range servers { if old.Equal(ip) { duplicate = true } }
		if !duplicate { servers = append(servers, ip) }
	}
	if len(servers) == 0 { return nil, errors.New("no system DNS upstream configured") }

	udp, err := net.ListenPacket("udp4", openWrtDNSListen)
	if err != nil { return nil, fmt.Errorf("listen OpenWrt DNS UDP %s: %w", openWrtDNSListen, err) }
	tcp, err := net.Listen("tcp4", openWrtDNSListen)
	if err != nil { _ = udp.Close(); return nil, fmt.Errorf("listen OpenWrt DNS TCP %s: %w", openWrtDNSListen, err) }

	s := &openWrtDNSServer{udp: udp, tcp: tcp, proxy: proxy, servers: servers, sem: make(chan struct{}, openWrtDNSMaxConcurrent)}
	s.wg.Add(2)
	go s.serveUDP()
	go s.serveTCP()
	fmt.Fprintf(os.Stdout, "OpenWrt native DNS listener ready at %s (SOCKS5 %s; upstreams %s)\n",
		openWrtDNSListen, proxy, joinIPs(servers))
	return func() {
		_ = udp.Close()
		_ = tcp.Close()
		s.wg.Wait()
	}, nil
}

func joinIPs(ips []net.IP) string {
	values := make([]string, 0, len(ips))
	for _, ip := range ips { values = append(values, ip.String()) }
	return strings.Join(values, ",")
}

func (s *openWrtDNSServer) serveUDP() {
	defer s.wg.Done()
	buf := make([]byte, 65535)
	for {
		n, addr, err := s.udp.ReadFrom(buf)
		if err != nil { return }
		query := append([]byte(nil), buf[:n]...)
		select {
		case s.sem <- struct{}{}:
			s.wg.Add(1)
			go func(addr net.Addr, query []byte) {
				defer s.wg.Done()
				defer func(){ <-s.sem }()
				response, err := forwardOpenWrtDNS(query, s.proxy, s.servers)
				if err != nil { response = dnsServFail(query) }
				if len(response) > 0 { _, _ = s.udp.WriteTo(response, addr) }
			}(addr, query)
		default:
			_, _ = s.udp.WriteTo(dnsServFail(query), addr)
		}
	}
}

func (s *openWrtDNSServer) serveTCP() {
	defer s.wg.Done()
	for {
		conn, err := s.tcp.Accept()
		if err != nil { return }
		select {
		case s.sem <- struct{}{}:
			s.wg.Add(1)
			go func(c net.Conn) {
				defer s.wg.Done()
				defer func(){ <-s.sem }()
				defer c.Close()
				s.handleTCP(c)
			}(conn)
		default:
			_ = conn.Close()
		}
	}
}

func (s *openWrtDNSServer) handleTCP(conn net.Conn) {
	for {
		_ = conn.SetDeadline(time.Now().Add(openWrtDNSTimeout))
		var size [2]byte
		if _, err := io.ReadFull(conn, size[:]); err != nil { return }
		n := int(binary.BigEndian.Uint16(size[:]))
		if n < 12 { return }
		query := make([]byte, n)
		if _, err := io.ReadFull(conn, query); err != nil { return }
		response, err := forwardOpenWrtDNS(query, s.proxy, s.servers)
		if err != nil { response = dnsServFail(query) }
		if len(response) == 0 || len(response) > 65535 { return }
		binary.BigEndian.PutUint16(size[:], uint16(len(response)))
		if _, err := conn.Write(size[:]); err != nil { return }
		if _, err := conn.Write(response); err != nil { return }
	}
}

func forwardOpenWrtDNS(query []byte, proxy string, servers []net.IP) ([]byte, error) {
	if len(query) < 12 { return nil, errors.New("DNS packet shorter than header") }
	var last error
	for _, server := range servers {
		response, err := forwardDNSViaSOCKS(query, proxy, server)
		if err == nil { return response, nil }
		last = err
	}
	if last == nil { last = errors.New("no DNS upstream available") }
	return nil, last
}

func forwardDNSViaSOCKS(query []byte, proxy string, server net.IP) ([]byte, error) {
	conn, err := net.DialTimeout("tcp", proxy, 2*time.Second)
	if err != nil { return nil, fmt.Errorf("connect OpenRung SOCKS5: %w", err) }
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(openWrtDNSTimeout))

	if _, err := conn.Write([]byte{5, 1, 0}); err != nil { return nil, err }
	var method [2]byte
	if _, err := io.ReadFull(conn, method[:]); err != nil { return nil, err }
	if method[0] != 5 || method[1] != 0 { return nil, errors.New("OpenRung SOCKS5 does not accept no-auth method") }

	var request []byte
	if v4 := server.To4(); v4 != nil {
		request = append([]byte{5, 1, 0, 1}, v4...)
	} else if v6 := server.To16(); v6 != nil {
		request = append([]byte{5, 1, 0, 4}, v6...)
	} else { return nil, errors.New("invalid DNS upstream IP") }
	request = append(request, 0, 53)
	if _, err := conn.Write(request); err != nil { return nil, err }

	var reply [4]byte
	if _, err := io.ReadFull(conn, reply[:]); err != nil { return nil, err }
	if reply[0] != 5 || reply[1] != 0 { return nil, fmt.Errorf("SOCKS5 CONNECT rejected with code %d", reply[1]) }
	var tail int
	switch reply[3] {
	case 1: tail = 4 + 2
	case 4: tail = 16 + 2
	case 3:
		var l [1]byte
		if _, err := io.ReadFull(conn, l[:]); err != nil { return nil, err }
		tail = int(l[0]) + 2
	default: return nil, errors.New("invalid SOCKS5 bind address type")
	}
	discard := make([]byte, tail)
	if _, err := io.ReadFull(conn, discard); err != nil { return nil, err }

	var size [2]byte
	binary.BigEndian.PutUint16(size[:], uint16(len(query)))
	if _, err := conn.Write(size[:]); err != nil { return nil, err }
	if _, err := conn.Write(query); err != nil { return nil, err }
	if _, err := io.ReadFull(conn, size[:]); err != nil { return nil, err }
	n := int(binary.BigEndian.Uint16(size[:]))
	if n < 12 { return nil, errors.New("upstream returned invalid DNS response length") }
	response := make([]byte, n)
	if _, err := io.ReadFull(conn, response); err != nil { return nil, err }
	if response[0] != query[0] || response[1] != query[1] { return nil, errors.New("upstream DNS transaction ID mismatch") }
	if response[2]&0x80 == 0 { return nil, errors.New("upstream returned a non-response DNS packet") }
	if response[3]&0x0f == 2 { return nil, errors.New("upstream DNS returned SERVFAIL") }
	return response, nil
}

func dnsServFail(query []byte) []byte {
	if len(query) < 12 { return nil }
	// Preserve only the DNS header and complete question section. In
	// particular, do not leave an EDNS OPT record behind after clearing ARCOUNT.
	offset := 12
	questions := int(binary.BigEndian.Uint16(query[4:6]))
	for i := 0; i < questions; i++ {
		for {
			if offset >= len(query) { return nil }
			label := int(query[offset])
			offset++
			if label == 0 { break }
			if label&0xc0 == 0xc0 {
				if offset >= len(query) { return nil }
				offset++
				break
			}
			if label&0xc0 != 0 || offset+label > len(query) { return nil }
			offset += label
		}
		if offset+4 > len(query) { return nil }
		offset += 4
	}
	response := append([]byte(nil), query[:offset]...)
	flags := binary.BigEndian.Uint16(response[2:4])
	flags |= 0x8082 // QR, RA and SERVFAIL
	flags &^= 0x0600 // clear AA and TC
	binary.BigEndian.PutUint16(response[2:4], flags)
	for i := 6; i < 12; i++ { response[i] = 0 }
	return response
}
'''
other = r'''//go:build !linux

package main

func startOpenWrtDNS() (func(), error) { return func(){}, nil }
'''
test = r'''//go:build linux

package main

import (
	"encoding/binary"
	"net"
	"testing"
)

func TestDNSServFailPreservesTransactionIDAndQuestion(t *testing.T) {
	query := []byte{0x12, 0x34, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0,
		7, 'e', 'x', 'a', 'm', 'p', 'l', 'e', 3, 'c', 'o', 'm', 0, 0, 1, 0, 1}
	got := dnsServFail(query)
	if got == nil || got[0] != 0x12 || got[1] != 0x34 { t.Fatalf("transaction ID not preserved: %x", got) }
	flags := binary.BigEndian.Uint16(got[2:4])
	if flags&0x8000 == 0 || flags&0x0080 == 0 || flags&0x000f != 2 { t.Fatalf("not a DNS SERVFAIL response: %#x", flags) }
	if string(got[12:]) != string(query[12:]) { t.Fatal("question section changed") }
	if binary.BigEndian.Uint16(got[6:8]) != 0 { t.Fatal("answer count must be zero") }
}

func TestOpenWrtDNSListenerUsesLoopbackAndFixedPort(t *testing.T) {
	if openWrtDNSListen != "127.0.0.1:44027" { t.Fatalf("unexpected DNS bind address: %s", openWrtDNSListen) }
	host, port, err := net.SplitHostPort(openWrtDNSListen)
	if err != nil || host != "127.0.0.1" || port != "44027" { t.Fatalf("DNS listener must be loopback-only: %s", openWrtDNSListen) }
}

func TestForwardOpenWrtDNSFailsClosedWithoutSOCKS(t *testing.T) {
	query := []byte{0, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0}
	_, err := forwardOpenWrtDNS(query, "127.0.0.1:1", []net.IP{net.ParseIP("1.1.1.1")})
	if err == nil { t.Fatal("DNS must not fall back to direct network when SOCKS5 is unavailable") }
}
'''

for name, data in [
    ("cmd/client/openwrt_dns_linux.go", linux),
    ("cmd/client/openwrt_dns_other.go", other),
    ("cmd/client/openwrt_dns_linux_test.go", test),
]:
    path = root / name
    if path.exists():
        raise SystemExit(f"refusing to overwrite upstream file: {name}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(data, encoding="utf-8")

source = headless.read_text(encoding="utf-8")
import_anchor = '''	"os"
	"os/signal"'''
import_replacement = '''	"os"
	"os/exec"
	"os/signal"'''
if source.count(import_anchor) != 1:
    raise SystemExit(f"headless.go: expected one os import anchor, found {source.count(import_anchor)}")
source = source.replace(import_anchor, import_replacement, 1)

state_anchor = '''	s.mu.Unlock()
	if changed {
		line := "status: " + string(state.Status)'''
state_replacement = '''	s.mu.Unlock()
	if changed && os.Getenv("OPENRUNG_SYSTEM_DNS") == "1" {
		action := ""
		if state.Status == connectcore.StatusConnected {
			action = "dns_ready"
		} else if state.Status == connectcore.StatusPreparing || state.Status == connectcore.StatusConnecting ||
			state.Status == connectcore.StatusDisconnecting || state.Status == connectcore.StatusDisconnected ||
			state.Status == connectcore.StatusFailed {
			action = "dns_restore"
		}
		if action != "" {
			if err := exec.Command("/etc/init.d/openrung", action).Run(); err != nil {
				fmt.Fprintf(os.Stderr, "system DNS %s hook failed: %v\\n", action, err)
			}
		}
	}
	if changed {
		line := "status: " + string(state.Status)'''
if source.count(state_anchor) != 1:
    raise SystemExit(f"headless.go: expected one state callback anchor, found {source.count(state_anchor)}")
source = source.replace(state_anchor, state_replacement, 1)
anchor = '''\tsink := newConsoleSink(os.Stdout)
\thost := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
\tif host.initErr != nil {
\t\treturn fmt.Errorf("initialize direct-WAN socket protection: %w", host.initErr)
\t}
\tengine := host.engine'''
replacement = '''\tsink := newConsoleSink(os.Stdout)
\t// Restore the original resolver before every client start/restart so relay
\t// discovery never depends on the relay it is currently trying to find.
\tif os.Getenv("OPENRUNG_SYSTEM_DNS") == "1" {
\t\tif err := exec.Command("/etc/init.d/openrung", "dns_restore").Run(); err != nil {
\t\t\treturn fmt.Errorf("restore bootstrap DNS before OpenRung discovery: %w", err)
\t\t}
\t}
\t// The loopback DNS bridge starts before the engine; dnsmasq is switched
\t// only after the relay is connected and the SOCKS5 endpoint is listening.
\tvar stopSystemDNS func()
\tif os.Getenv("OPENRUNG_SYSTEM_DNS") == "1" {
\t\tvar dnsErr error
\t\tstopSystemDNS, dnsErr = startOpenWrtDNS()
\t\tif dnsErr != nil {
\t\t\treturn fmt.Errorf("start OpenWrt system DNS bridge: %w", dnsErr)
\t\t}
\t\tdefer stopSystemDNS()
\t}
\thost := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
\tif host.initErr != nil {
\t\treturn fmt.Errorf("initialize direct-WAN socket protection: %w", host.initErr)
\t}
\tengine := host.engine'''
if source.count(anchor) != 1:
    raise SystemExit(f"headless.go: expected one startup anchor, found {source.count(anchor)}")
headless.write_text(source.replace(anchor, replacement, 1), encoding="utf-8")
print("OpenWrt system DNS bridge patch and regression tests applied")
