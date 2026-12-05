#!/usr/bin/env python3
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
p = root / "cmd/client/headless.go"
s = p.read_text()
anchor = '\t"io"\n\t"os"\n\t"os/signal"'
if s.count(anchor) != 1:
    raise SystemExit("headless.go import anchor mismatch")
s = s.replace(anchor, '\t"io"\n\t"net"\n\t"os"\n\t"os/signal"')
start = s.index("func runHeadlessConnect(cfg connectConfig) error {")
end = s.index("\n}\n\n// consoleSink", start) + 2
fn = r'''func runHeadlessConnect(cfg connectConfig) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	for _, warning := range legacyFlagWarnings(cfg) { fmt.Fprintln(os.Stderr, "warning:", warning) }
	sink := newConsoleSink(os.Stdout)
	host := newEngineHost(sink, cfg.SingBoxPath, cfg.SingBoxExternal)
	engine := host.engine
	engine.PunchEnabled = cfg.PunchEnabled
	engine.PunchURL = cfg.PunchURL
	engine.PunchInsecure = cfg.PunchInsecure
	engine.TunnelMTU = cfg.MTU
	if err := engine.SetMode(cfg.mode()); err != nil { return err }
	bridge, err := startFixedProxyBridge("127.0.0.1:44025", func() (int, bool) {
		state := engine.State()
		info, ok := engine.ActiveConnectionInfo()
		if !ok || state.Status != connectcore.StatusConnected || info.ProxyPort < 1 { return 0, false }
		return info.ProxyPort, true
	})
	if err != nil { return fmt.Errorf("start fixed proxy 127.0.0.1:44025: %w", err) }
	defer bridge.Close()
	engine.Start()
	defer engine.Stop()
	fmt.Fprintln(os.Stdout, "HTTP/SOCKS5 proxy listening at 127.0.0.1:44025")
	for {
		if ctx.Err() != nil { return nil }
		if err := engine.ConnectTarget(cfg.BrokerURL, cfg.target()); err != nil {
			fmt.Fprintln(os.Stderr, "connect start failed; retrying:", err)
			if !waitFixedProxyRetry(ctx) { return nil }
			continue
		}
		select {
		case <-ctx.Done(): return nil
		case state := <-sink.terminal:
			if state.LastError != nil { fmt.Fprintln(os.Stderr, "node unavailable; local proxy rejects requests:", *state.LastError) }
			if !waitFixedProxyRetry(ctx) { return nil }
		}
	}
}

func waitFixedProxyRetry(ctx context.Context) bool {
	timer := time.NewTimer(5 * time.Second)
	defer timer.Stop()
	select { case <-ctx.Done(): return false; case <-timer.C: return true }
}'''
s = s[:start] + fn + s[end:]
p.write_text(s)

bridge = root / "cmd/client/fixed_proxy_bridge.go"
if bridge.exists(): raise SystemExit("fixed_proxy_bridge.go already exists")
bridge.write_text(r'''package main

import (
	"io"
	"net"
	"sync"
	"time"
)

type fixedProxyBridge struct {
	ln net.Listener
	backend func() (int, bool)
	done chan struct{}
	wg sync.WaitGroup
}

func startFixedProxyBridge(addr string, backend func() (int, bool)) (*fixedProxyBridge, error) {
	ln, err := net.Listen("tcp", addr)
	if err != nil { return nil, err }
	b := &fixedProxyBridge{ln: ln, backend: backend, done: make(chan struct{})}
	b.wg.Add(1)
	go b.accept()
	return b, nil
}

func (b *fixedProxyBridge) Close() error {
	close(b.done)
	err := b.ln.Close()
	b.wg.Wait()
	return err
}

func (b *fixedProxyBridge) accept() {
	defer b.wg.Done()
	for {
		c, err := b.ln.Accept()
		if err != nil { select { case <-b.done: return; default: return } }
		b.wg.Add(1)
		go func() { defer b.wg.Done(); b.handle(c) }()
	}
}

func (b *fixedProxyBridge) handle(client net.Conn) {
	defer client.Close()
	port, ok := b.backend()
	if !ok || port < 1 || port > 65535 { return }
	upstream, err := net.DialTimeout("tcp", net.JoinHostPort("127.0.0.1", strconv.Itoa(port)), 2*time.Second)
	if err != nil { return }
	defer upstream.Close()
	done := make(chan struct{}, 2)
	go func() { _, _ = io.Copy(upstream, client); done <- struct{}{} }()
	go func() { _, _ = io.Copy(client, upstream); done <- struct{}{} }()
	<-done
}
''')
s2 = bridge.read_text().replace('"sync"\n', '"sync"\n\t"strconv"\n')
bridge.write_text(s2)

test = root / "cmd/client/fixed_proxy_bridge_test.go"
if test.exists(): raise SystemExit("fixed_proxy_bridge_test.go already exists")
test.write_text(r'''package main

import (
	"io"
	"net"
	"testing"
	"time"
)

func TestFixedProxyRejectsWithoutNode(t *testing.T) {
	b, err := startFixedProxyBridge("127.0.0.1:0", func() (int, bool) { return 0, false })
	if err != nil { t.Fatal(err) }
	defer b.Close()
	c, err := net.Dial("tcp", b.ln.Addr().String())
	if err != nil { t.Fatal(err) }
	defer c.Close()
	_ = c.SetReadDeadline(time.Now().Add(time.Second))
	var buf [1]byte
	n, err := c.Read(buf[:])
	if n != 0 || err == nil { t.Fatalf("expected closed connection, n=%d err=%v", n, err) }
}

func TestFixedProxyForwardsWhenNodeActive(t *testing.T) {
	up, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil { t.Fatal(err) }
	defer up.Close()
	port := up.Addr().(*net.TCPAddr).Port
	go func() { c, e := up.Accept(); if e == nil { defer c.Close(); _, _ = io.Copy(c, c) } }()
	b, err := startFixedProxyBridge("127.0.0.1:0", func() (int, bool) { return port, true })
	if err != nil { t.Fatal(err) }
	defer b.Close()
	c, err := net.Dial("tcp", b.ln.Addr().String())
	if err != nil { t.Fatal(err) }
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(time.Second))
	_, _ = c.Write([]byte("proxy"))
	buf := make([]byte, 5)
	if _, err := io.ReadFull(c, buf); err != nil { t.Fatal(err) }
	if string(buf) != "proxy" { t.Fatalf("got %q", buf) }
}
''')
print("fixed proxy bridge patch applied")
