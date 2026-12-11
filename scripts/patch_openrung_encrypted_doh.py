#!/usr/bin/env python3
"""Apply the fail-closed HTTPS DNS patch to the pinned OpenRung source tree."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
if not (root / "wsscore/client.go").is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")

def replace_once(path, old, new):
    file = root / path
    source = file.read_text(encoding="utf-8")
    count = source.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected exactly one patch anchor, found {count}: {old[:100]!r}")
    file.write_text(source.replace(old, new), encoding="utf-8")

def write_new(path, content):
    file = root / path
    if file.exists():
        raise SystemExit(f"refusing to overwrite upstream file: {path}")
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(content, encoding="utf-8")

# Keep the existing resolver on non-Linux platforms. OpenWrt's Linux build
# selects the DoH implementation, while Android/iOS retain their native DNS
# behavior and physical-network LinkProperties semantics.
replace_once("wsscore/client.go",
'''func newNetworkDialer(timeout time.Duration, protector SocketProtector, phases *dialPhases, nameservers []string) *net.Dialer {''',
'''// ProtectedDoHResolver is the HTTPS-only resolver used by the OpenWrt Linux
// client for its pre-tunnel control-plane bootstrap. Other platforms retain
// their native protected DNS resolver semantics.
func ProtectedDoHResolver(protector SocketProtector, nameservers []string) *net.Resolver {
\treturn platformDoHResolver(protector, nameservers)
}

func newNetworkDialer(timeout time.Duration, protector SocketProtector, phases *dialPhases, nameservers []string) *net.Dialer {''')

write_new("wsscore/resolver_other.go", r'''//go:build !linux || android

package wsscore

import "net"

func platformDoHResolver(protector SocketProtector, nameservers []string) *net.Resolver {
	return ProtectedResolver(protector, nameservers)
}
''')

write_new("wsscore/resolver_doh_linux.go", r'''//go:build linux && !android

package wsscore

import (
	"bytes"
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/miekg/dns"
)

const (
	dohQueryTimeout = 8 * time.Second
	dohAttemptTimeout = 2 * time.Second
	dohMaxResponse  = 65535
	dohCacheMaxTTL  = time.Hour
)

type dohProvider struct {
	ip       string
	host     string
	endpoint string
	client   *http.Client
}

type dohCacheEntry struct {
	message  *dns.Msg
	expires  time.Time
	inserted time.Time
}

type protectedDoH struct {
	providers []dohProvider
	cacheMu   sync.Mutex
	cache     map[string]dohCacheEntry
}

func platformDoHResolver(protector SocketProtector, nameservers []string) *net.Resolver {
	if protector == nil || len(nameservers) == 0 {
		// Preserve the platform resolver for non-OpenWrt callers that have not
		// configured protected DNS. The OpenWrt host setup rejects this state
		// before the engine starts, so its path cannot silently downgrade.
		return nil
	}
	doh, err := newProtectedDoH(protector, nameservers)
	if err != nil {
		// Returning nil would silently select the platform resolver. A resolver
		// that cannot be safely constructed must instead be a hard failure.
		return &net.Resolver{PreferGo: true, StrictErrors: true, Dial: func(context.Context, string, string) (net.Conn, error) {
			return nil, fmt.Errorf("protected DoH resolver initialization failed: %w", err)
		}}
	}
	return doh.resolver()
}

func (d *protectedDoH) resolver() *net.Resolver {
	return &net.Resolver{
		PreferGo: true,
		StrictErrors: true,
		Dial: func(ctx context.Context, network, _ string) (net.Conn, error) {
			if !strings.HasPrefix(network, "udp") && !strings.HasPrefix(network, "tcp") {
				return nil, fmt.Errorf("unsupported DNS transport %q", network)
			}
			return &dohConn{ctx: ctx, network: network, doh: d}, nil
		},
	}
}

func newProtectedDoH(protector SocketProtector, nameservers []string) (*protectedDoH, error) {
	if protector == nil {
		return nil, errors.New("socket protector is required for DoH")
	}
	// The only permitted bootstrap resolvers are the fixed, authenticated
	// HTTPS bootstrap endpoints used below. Reject arbitrary DNS IPs instead
	// of silently accepting a caller-supplied plaintext resolver.
	if len(nameservers) == 0 {
		return nil, errors.New("no authenticated DoH endpoint: bootstrap resolver list is empty")
	}
	for _, server := range nameservers {
		ip := net.ParseIP(strings.TrimSpace(server))
		if ip == nil || (!ip.Equal(net.ParseIP("1.1.1.1")) && !ip.Equal(net.ParseIP("8.8.8.8"))) {
			return nil, fmt.Errorf("no authenticated DoH endpoint: untrusted bootstrap IP %q", server)
		}
	}
	primary := strings.TrimSpace(os.Getenv("OPENRUNG_DOH_PRIMARY"))
	secondary := strings.TrimSpace(os.Getenv("OPENRUNG_DOH_SECONDARY"))
	if primary == "" { primary = "https://cloudflare-dns.com/dns-query" }
	if secondary == "" { secondary = "https://dns.google/dns-query" }
	if primary == secondary { return nil, errors.New("primary and secondary DoH URLs must differ") }
	result := &protectedDoH{cache: make(map[string]dohCacheEntry)}
	for _, raw := range []string{primary, secondary} {
		u, err := url.Parse(raw)
		if err != nil || u.Scheme != "https" || u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" || u.Port() != "" {
			return nil, fmt.Errorf("invalid HTTPS DoH URL %q", raw)
		}
		host := strings.ToLower(u.Hostname())
		if net.ParseIP(host) == nil {
			if err := validateDoHHostname(host); err != nil { return nil, fmt.Errorf("invalid DoH hostname %q: %w", host, err) }
		}
		path := u.EscapedPath()
		if path == "" { path = "/dns-query" }
		endpoint := "https://" + host + path
		addresses, err := resolveDoHBootstrap(host, protector)
		if err != nil { return nil, fmt.Errorf("bootstrap DoH endpoint %s: %w", host, err) }
		if len(addresses) == 0 { return nil, fmt.Errorf("bootstrap DoH endpoint %s returned no IP addresses", host) }
		dialer := &net.Dialer{Timeout:dohQueryTimeout, KeepAlive:30*time.Second, Control:SocketControl(protector)}
		ips := append([]net.IP(nil), addresses...)
		transport := &http.Transport{
			Proxy:nil,
			DialContext:func(ctx context.Context, network, _ string)(net.Conn,error) {
				var last error
				for _, ip := range ips {
					conn, dialErr := dialer.DialContext(ctx, "tcp", net.JoinHostPort(ip.String(), "443"))
					if dialErr == nil { return conn, nil }
					last = dialErr
				}
				return nil, fmt.Errorf("protected DoH endpoint dial failed: %w", last)
			},
			TLSClientConfig:&tls.Config{ServerName:host, MinVersion:tls.VersionTLS12},
			ForceAttemptHTTP2:true, MaxIdleConns:4, MaxIdleConnsPerHost:2,
			IdleConnTimeout:30*time.Second, TLSHandshakeTimeout:dohQueryTimeout,
			ResponseHeaderTimeout:dohQueryTimeout, ExpectContinueTimeout:time.Second,
		}
		result.providers = append(result.providers, dohProvider{
			ip:addresses[0].String(), host:host, endpoint:endpoint,
			client:&http.Client{Transport:transport,Timeout:dohQueryTimeout,CheckRedirect:func(*http.Request,[]*http.Request)error{return http.ErrUseLastResponse}},
		})
	}
	return result,nil
}

func validateDoHHostname(host string) error {
	if len(host)>253 || !strings.Contains(host,".") || strings.HasPrefix(host,".") || strings.HasSuffix(host,".") { return errors.New("hostname must be a fully-qualified DNS name") }
	for _, label := range strings.Split(host,".") {
		if len(label)==0 || len(label)>63 || label[0]=='-' || label[len(label)-1]=='-' { return errors.New("invalid DNS label") }
		for _, ch := range label { if !(ch>='a'&&ch<='z') && !(ch>='0'&&ch<='9') && ch!='-' { return errors.New("invalid DNS label character") } }
	}
	return nil
}

// Resolve custom DoH endpoint names only through a pinned HTTPS bootstrap.
// The bootstrap request is itself protected by SO_MARK and verifies the
// Cloudflare TLS hostname; it never invokes the system resolver.
func resolveDoHBootstrap(host string, protector SocketProtector) ([]net.IP,error) {
	if ip:=net.ParseIP(host); ip!=nil { return []net.IP{ip},nil }
	var addresses []net.IP
	for _, qtype := range []uint16{dns.TypeA,dns.TypeAAAA} {
		query:=new(dns.Msg); query.SetQuestion(dns.Fqdn(host),qtype)
		wire,err:=query.Pack(); if err!=nil{return nil,err}
		ctx,cancel:=context.WithTimeout(context.Background(),dohQueryTimeout)
		dialer:=&net.Dialer{Timeout:dohQueryTimeout,Control:SocketControl(protector)}
		transport:=&http.Transport{Proxy:nil,
			DialContext:func(ctx context.Context,network,_ string)(net.Conn,error){return dialer.DialContext(ctx,"tcp","1.1.1.1:443")},
			TLSClientConfig:&tls.Config{ServerName:"cloudflare-dns.com",MinVersion:tls.VersionTLS12},
			TLSHandshakeTimeout:dohQueryTimeout,ResponseHeaderTimeout:dohQueryTimeout}
		client:=&http.Client{Transport:transport,Timeout:dohQueryTimeout}
		req,err:=http.NewRequestWithContext(ctx,http.MethodPost,"https://cloudflare-dns.com/dns-query",bytes.NewReader(wire))
		if err!=nil{cancel();transport.CloseIdleConnections();return nil,err}
		req.Header.Set("Content-Type","application/dns-message");req.Header.Set("Accept","application/dns-message")
		resp,err:=client.Do(req)
		if err!=nil{cancel();transport.CloseIdleConnections();return nil,err}
		body,readErr:=io.ReadAll(io.LimitReader(resp.Body,dohMaxResponse+1));closeErr:=resp.Body.Close()
		cancel();transport.CloseIdleConnections()
		if readErr!=nil{return nil,readErr};if closeErr!=nil{return nil,closeErr}
		if resp.StatusCode!=http.StatusOK || len(body)==0 || len(body)>dohMaxResponse || !strings.HasPrefix(strings.ToLower(resp.Header.Get("Content-Type")),"application/dns-message") { return nil,errors.New("invalid HTTPS bootstrap DNS response") }
		var answer dns.Msg;if err:=answer.Unpack(body);err!=nil{return nil,err}
		if answer.Rcode!=dns.RcodeSuccess{return nil,fmt.Errorf("bootstrap DNS returned %s",dns.RcodeToString[answer.Rcode])}
		for _,rr:=range answer.Answer { switch record:=rr.(type) { case *dns.A: addresses=append(addresses,record.A); case *dns.AAAA: addresses=append(addresses,record.AAAA) } }
	}
	return addresses,nil
}

func (d *protectedDoH) exchange(ctx context.Context, query []byte) ([]byte, error) {
	var request dns.Msg
	if err := request.Unpack(query); err != nil {
		return nil, fmt.Errorf("decode DNS query: %w", err)
	}
	cacheKey := dohQuestionKey(&request)
	if cached := d.cached(cacheKey, request.Id); cached != nil {
		return cached, nil
	}
	start := 0 // Primary first; remaining providers are fallback only.
	var lastErr error
	for offset := 0; offset < len(d.providers); offset++ {
		provider := d.providers[(start+offset)%len(d.providers)]
		attemptTimeout := dohQueryTimeout
		if len(d.providers) > 1 {
			attemptTimeout = dohAttemptTimeout
		}
		queryCtx, cancel := context.WithTimeout(ctx, attemptTimeout)
		req, err := http.NewRequestWithContext(queryCtx, http.MethodPost, provider.endpoint, bytes.NewReader(query))
		if err != nil {
			cancel()
			return nil, err
		}
		req.Header.Set("Content-Type", "application/dns-message")
		req.Header.Set("Accept", "application/dns-message")
		resp, err := provider.client.Do(req)
		if err != nil {
			cancel()
			providerErr := fmt.Errorf("DoH provider %s: %w", provider.host, err)
			if IsSocketProtectionFailed(providerErr) {
				return nil, providerErr
			}
			lastErr = providerErr
			continue
		}
		body, readErr := io.ReadAll(io.LimitReader(resp.Body, dohMaxResponse+1))
		closeErr := resp.Body.Close()
		cancel()
		if readErr != nil {
			lastErr = fmt.Errorf("read DoH response from %s: %w", provider.host, readErr)
			continue
		}
		if closeErr != nil {
			lastErr = fmt.Errorf("close DoH response from %s: %w", provider.host, closeErr)
			continue
		}
		if resp.StatusCode != http.StatusOK {
			lastErr = fmt.Errorf("DoH provider %s returned HTTP %s", provider.host, resp.Status)
			continue
		}
		if len(body) == 0 || len(body) > dohMaxResponse {
			lastErr = fmt.Errorf("DoH provider %s returned invalid DNS message size %d", provider.host, len(body))
			continue
		}
		mediaType := strings.ToLower(strings.TrimSpace(strings.Split(resp.Header.Get("Content-Type"), ";")[0]))
		if mediaType != "application/dns-message" {
			lastErr = fmt.Errorf("DoH provider %s returned unexpected content type %q", provider.host, mediaType)
			continue
		}
		var answer dns.Msg
		if err := answer.Unpack(body); err != nil {
			lastErr = fmt.Errorf("decode DoH response from %s: %w", provider.host, err)
			continue
		}
		if answer.Id != request.Id || !answer.Response || !dohQuestionsMatch(&request, &answer) {
			lastErr = fmt.Errorf("DoH provider %s returned mismatched DNS response", provider.host)
			continue
		}
		if answer.Rcode != dns.RcodeSuccess && answer.Rcode != dns.RcodeNameError {
			lastErr = fmt.Errorf("DoH provider %s returned DNS RCODE %s", provider.host, dns.RcodeToString[answer.Rcode])
			continue
		}
		d.store(cacheKey, &answer)
		return body, nil
	}
	if lastErr == nil {
		lastErr = errors.New("all configured DoH providers failed")
	}
	return nil, lastErr
}

func dohQuestionsMatch(query, response *dns.Msg) bool {
	if len(query.Question) != 1 || len(response.Question) != 1 {
		return false
	}
	q, r := query.Question[0], response.Question[0]
	return strings.EqualFold(dns.Fqdn(q.Name), dns.Fqdn(r.Name)) && q.Qtype == r.Qtype && q.Qclass == r.Qclass
}

func dohQuestionKey(message *dns.Msg) string {
	if len(message.Question) == 0 {
		return ""
	}
	q := message.Question[0]
	flags := 0
	if message.RecursionDesired { flags |= 1 }
	if message.CheckingDisabled { flags |= 2 }
	if message.AuthenticatedData { flags |= 4 }
	if opt := message.IsEdns0(); opt != nil && opt.Do() { flags |= 8 }
	return strings.ToLower(dns.Fqdn(q.Name)) + "|" + strconv.Itoa(int(q.Qtype)) + "|" + strconv.Itoa(int(q.Qclass)) + "|" + strconv.Itoa(flags)
}

func (d *protectedDoH) cached(key string, id uint16) []byte {
	if key == "" {
		return nil
	}
	now := time.Now()
	d.cacheMu.Lock()
	entry, ok := d.cache[key]
	if !ok || !now.Before(entry.expires) {
		delete(d.cache, key)
		d.cacheMu.Unlock()
		return nil
	}
	message := entry.message.Copy()
	elapsed := uint32(now.Sub(entry.inserted) / time.Second)
	d.cacheMu.Unlock()
	message.Id = id
	adjust := func(records []dns.RR) {
		for _, record := range records {
			h := record.Header()
			if h.Ttl > elapsed {
				h.Ttl -= elapsed
			} else {
				h.Ttl = 0
			}
		}
	}
	adjust(message.Answer)
	adjust(message.Ns)
	adjust(message.Extra)
	wire, err := message.Pack()
	if err != nil {
		return nil
	}
	return wire
}

func (d *protectedDoH) store(key string, message *dns.Msg) {
	if key == "" || message.Rcode != dns.RcodeSuccess || len(message.Answer) == 0 {
		return
	}
	minTTL := uint32(dohCacheMaxTTL / time.Second)
	for _, section := range [][]dns.RR{message.Answer, message.Ns, message.Extra} {
		for _, record := range section {
			if record.Header().Rrtype == dns.TypeOPT {
				continue
			}
			ttl := record.Header().Ttl
			if ttl < minTTL {
				minTTL = ttl
			}
		}
	}
	if minTTL == 0 {
		return
	}
	if minTTL > uint32(dohCacheMaxTTL/time.Second) {
		minTTL = uint32(dohCacheMaxTTL / time.Second)
	}
	now := time.Now()
	d.cacheMu.Lock()
	if len(d.cache) >= 1024 {
		for oldKey, oldEntry := range d.cache {
			if !now.Before(oldEntry.expires) {
				delete(d.cache, oldKey)
			}
		}
		if len(d.cache) >= 1024 {
			for oldKey := range d.cache {
				delete(d.cache, oldKey)
				break
			}
		}
	}
	d.cache[key] = dohCacheEntry{message: message.Copy(), inserted: now, expires: now.Add(time.Duration(minTTL) * time.Second)}
	d.cacheMu.Unlock()
}

type dohConn struct {
	ctx     context.Context
	network string
	doh     *protectedDoH
	mu      sync.Mutex
	pending []byte
	offset  int
	tcpWriteBuffer []byte
	tcpMode bool
	closed  bool
	deadline time.Time
}

func (c *dohConn) Write(p []byte) (int, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.closed {
		return 0, net.ErrClosed
	}
	query := p
	if strings.HasPrefix(c.network, "tcp") {
		c.tcpMode = true
		c.tcpWriteBuffer = append(c.tcpWriteBuffer, p...)
		if len(c.tcpWriteBuffer) < 2 {
			return len(p), nil
		}
		frameLen := int(c.tcpWriteBuffer[0])<<8 | int(c.tcpWriteBuffer[1])
		if frameLen > 0 && frameLen <= 65535 && len(c.tcpWriteBuffer) >= frameLen+2 {
			framedQuery := c.tcpWriteBuffer[2 : frameLen+2]
			var framedCheck dns.Msg
			if framedCheck.Unpack(framedQuery) == nil {
				query = append([]byte(nil), framedQuery...)
				c.tcpWriteBuffer = append([]byte(nil), c.tcpWriteBuffer[frameLen+2:]...)
			} else {
				var rawCheck dns.Msg
				if rawCheck.Unpack(c.tcpWriteBuffer) != nil {
					return 0, fmt.Errorf("decode TCP DNS payload (frame length %d): invalid framed and raw DNS messages", frameLen)
				}
				query = append([]byte(nil), c.tcpWriteBuffer...)
				c.tcpWriteBuffer = nil
			}
		} else {
			var rawCheck dns.Msg
			if rawCheck.Unpack(c.tcpWriteBuffer) == nil {
				query = append([]byte(nil), c.tcpWriteBuffer...)
				c.tcpWriteBuffer = nil
			} else if frameLen > 0 && frameLen <= 65535 && len(c.tcpWriteBuffer) < frameLen+2 {
				return len(p), nil
			} else {
				return 0, errors.New("invalid TCP DNS frame length")
			}
		}
	} else {
		var rawCheck dns.Msg
		if rawCheck.Unpack(p) != nil && len(p) >= 14 {
			frameLen := int(p[0])<<8 | int(p[1])
			if frameLen > 0 && frameLen == len(p)-2 {
				var framedCheck dns.Msg
				if framedCheck.Unpack(p[2:]) == nil {
					c.tcpMode = true
					query = p[2:]
				}
			}
		}
	}
	ctx := c.ctx
	cancel := func() {}
	if !c.deadline.IsZero() {
		var deadlineCancel context.CancelFunc
		ctx, deadlineCancel = context.WithDeadline(ctx, c.deadline)
		cancel = deadlineCancel
	}
	response, err := c.doh.exchange(ctx, query)
	cancel()
	if err != nil {
		if IsSocketProtectionFailed(err) {
			return 0, &net.DNSError{Err: ErrSocketProtectionFailed.Error()}
		}
		return 0, err
	}
	if c.tcpMode || strings.HasPrefix(c.network, "tcp") {
		if len(response) > 65535 {
			return 0, errors.New("TCP DNS response exceeds frame limit")
		}
		framed := make([]byte, len(response)+2)
		framed[0], framed[1] = byte(len(response)>>8), byte(len(response))
		copy(framed[2:], response)
		c.pending = framed
	} else {
		c.pending = response
	}
	c.offset = 0
	return len(p), nil
}

func (c *dohConn) Read(p []byte) (int, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.closed {
		return 0, net.ErrClosed
	}
	if c.offset >= len(c.pending) {
		return 0, io.EOF
	}
	n := copy(p, c.pending[c.offset:])
	c.offset += n
	return n, nil
}

func (c *dohConn) Close() error {
	c.mu.Lock()
	c.closed = true
	c.pending = nil
	c.mu.Unlock()
	return nil
}

type dohAddr string
func (a dohAddr) Network() string { return "doh" }
func (a dohAddr) String() string { return string(a) }

func (c *dohConn) LocalAddr() net.Addr { return dohAddr("protected-doh") }
func (c *dohConn) RemoteAddr() net.Addr {
	if len(c.doh.providers) == 0 { return dohAddr("protected-doh") }
	return dohAddr(c.doh.providers[0].ip + ":443")
}
func (c *dohConn) SetDeadline(t time.Time) error {
	c.mu.Lock()
	c.deadline = t
	c.mu.Unlock()
	return nil
}
func (c *dohConn) SetReadDeadline(t time.Time) error { return c.SetDeadline(t) }
func (c *dohConn) SetWriteDeadline(t time.Time) error { return c.SetDeadline(t) }
var _ net.Conn = (*dohConn)(nil)

func (d *protectedDoH) closeIdleConnections() {
	for i := range d.providers {
		d.providers[i].client.CloseIdleConnections()
	}
}

''')

# The proxy-mode client must emit the existing DoH-over-proxy failover graph.
replace_once("connectcore/engine.go",
'''input := client.SingBoxConfigInput{Relay: cand, Mode: mode.inboundMode()}
\ts.applySplitTunnel(&input)''',
'''input := client.SingBoxConfigInput{Relay: cand, Mode: mode.inboundMode()}
\tif mode == ModeProxy {
\t\tinput.DNSShape = client.DNSShapeDoHFailover
\t}
\tif configured := strings.Fields(strings.ReplaceAll(os.Getenv("OPENRUNG_DNS_SERVERS"), ",", " ")); len(configured) > 0 {
\t\tinput.DNSServers = configured
\t}
\ts.applySplitTunnel(&input)''')

replace_once("connectcore/engine.go",
'''func (s *Engine) startCandidate(res *candidateResult, configInput client.SingBoxConfigInput) (*candidateResult, error) {
	res.stopGrace = s.candidateStopGrace()''',
'''func (s *Engine) startCandidate(res *candidateResult, configInput client.SingBoxConfigInput) (*candidateResult, error) {
	// Resolve a hostname relay endpoint through the protected pre-tunnel
	// resolver, then pin the resulting IP into sing-box. Otherwise its
	// route.default_domain_resolver would be the proxied DoH resolver and
	// bootstrap would loop: the proxy needs the relay before that DNS can
	// traverse the proxy. The Reality TLS server_name remains unchanged.
	relayHost := strings.Trim(configInput.Relay.PublicHost, "[]")
	if configInput.BridgeHost == "" && net.ParseIP(relayHost) == nil {
		dialer := s.protectedNetDialer(8 * time.Second)
		resolver := dialer.Resolver
		if resolver == nil {
			if s.currentProtector() != nil {
				return nil, errors.New("protected DNS resolver is unavailable; refusing plaintext DNS fallback")
			}
		} else {
			addresses, resolveErr := resolver.LookupIP(res.ctx, "ip", relayHost)
			if resolveErr != nil {
				return nil, fmt.Errorf("resolve relay endpoint through protected DNS: %w", resolveErr)
			}
			if len(addresses) == 0 {
				return nil, fmt.Errorf("protected DNS returned no addresses for relay %q", relayHost)
			}
			configInput.Relay.PublicHost = addresses[0].String()
		}
	}
	res.stopGrace = s.candidateStopGrace()''')

split_test_path = root / "connectcore/splittunnel_test.go"
split_test_source = split_test_path.read_text(encoding="utf-8")
split_test_count = split_test_source.count("client.DNSShapeTCPProxied")
if split_test_count != 3:
    raise SystemExit(f"connectcore/splittunnel_test.go: expected 3 proxy DNS shape assertions, found {split_test_count}")
split_test_source = split_test_source.replace("client.DNSShapeTCPProxied", "client.DNSShapeDoHFailover")
split_test_source = split_test_source.replace("keep the plain config", "keep the encrypted DoH config")
split_test_source = split_test_source.replace("keep the plain DNS shape", "keep the encrypted DoH shape")
split_test_path.write_text(split_test_source, encoding="utf-8")

sockets_path = root / "connectcore/sockets.go"
sockets_source = sockets_path.read_text(encoding="utf-8")
sockets_count = sockets_source.count("wsscore.ProtectedResolver(")
if sockets_count != 3:
    raise SystemExit(f"connectcore/sockets.go: expected 3 protected resolver call sites, found {sockets_count}")
sockets_path.write_text(sockets_source.replace("wsscore.ProtectedResolver(", "wsscore.ProtectedDoHResolver("), encoding="utf-8")

replace_once("wsscore/client_test.go",
'''dialer := newNetworkDialer(2*time.Second, protector, nil, []string{"127.0.0.1:53"})''',
'''dialer := newNetworkDialer(2*time.Second, protector, nil, []string{"1.1.1.1"})''')

replace_once("connectcore/mobile_liveness_test.go",
'''s.SetDNSServers([]string{"127.0.0.1"})''',
'''s.SetDNSServers([]string{"1.1.1.1"})''')

replace_once("connectcore/sockets_test.go",
'''s.SetDNSServers([]string{"127.0.0.1"})''',
'''s.SetDNSServers([]string{"1.1.1.1"})''')

replace_once("connectcore/sockets_test.go",
'''s.SetDNSServers([]string{"1.1.1.1"})
	if !s.networkAlive(context.Background(), []string{"openrung-protection-test.invalid:443"}) {
		t.Fatal("a refusal on the resolver's query socket was read as a network outage")
	}''',
'''s.SetDNSServers([]string{"1.1.1.1"})
	resolver := s.protectedNetDialer(2 * time.Second).Resolver
	if resolver == nil {
		t.Fatal("protected DoH resolver was not installed")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_, dnsErr := resolver.LookupIP(ctx, "ip", "openrung-protection-test.invalid")
	if !wsscore.IsSocketProtectionFailed(dnsErr) {
		t.Fatalf("DoH resolver did not preserve the local socket-protection refusal: %#v", dnsErr)
	}
	if !s.networkAlive(ctx, []string{"openrung-protection-test.invalid:443"}) {
		t.Fatal("a refusal on the resolver's query socket was read as a network outage")
	}''')

write_new("wsscore/resolver_doh_linux_test.go", r'''//go:build linux && !android

package wsscore

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"syscall"
	"testing"
	"time"

	"github.com/miekg/dns"
)

type dohRecordingProtector struct { calls atomic.Int32 }
func (p *dohRecordingProtector) Protect(fd int32) bool {
	if fd < 0 { return false }
	p.calls.Add(1)
	return true
}

type dohKernelMarkProtector struct { mark atomic.Int32 }
func (p *dohKernelMarkProtector) Protect(fd int32) bool {
	if fd < 0 { return false }
	if err := syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, 36, 0x4f52); err != nil { return false }
	mark, err := syscall.GetsockoptInt(int(fd), syscall.SOL_SOCKET, 36)
	if err != nil { return false }
	p.mark.Store(int32(mark))
	return mark == 0x4f52
}

type dohRefusingProtector struct{}
func (*dohRefusingProtector) Protect(int32) bool { return false }

func TestProtectedDoHProtectionRefusalSurvivesResolver(t *testing.T) {
	resolver := ProtectedDoHResolver(&dohRefusingProtector{}, []string{"1.1.1.1"})
	if resolver == nil { t.Fatal("protected DoH resolver is nil") }
	ctx, cancel := context.WithTimeout(t.Context(), 2*time.Second)
	defer cancel()
	_, err := resolver.LookupIP(ctx, "ip", "protection-refusal.example.")
	if err == nil || !IsSocketProtectionFailed(err) {
		t.Fatalf("DoH socket protection refusal was lost across net.Resolver: %v", err)
	}
}

func TestProtectedDoHRejectsUnknownBootstrapIP(t *testing.T) {
	p := &dohRecordingProtector{}
	r := ProtectedDoHResolver(p, []string{"9.9.9.9"})
	if r == nil || !r.PreferGo || r.Dial == nil { t.Fatal("resolver must fail closed, not return nil") }
	if _, err := r.Dial(t.Context(), "udp", "192.0.2.1:53"); err == nil || !strings.Contains(err.Error(), "no authenticated DoH endpoint") {
		t.Fatalf("unknown DNS IP did not fail closed: %v", err)
	}
	if p.calls.Load() != 0 { t.Fatal("unknown provider unexpectedly opened a socket") }
}

func TestProtectedDoHFallsBackWhenPrimaryFails(t *testing.T) {
	var primaryCalls, secondaryCalls atomic.Int32
	primary := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		primaryCalls.Add(1)
		http.Error(w, "primary unavailable", http.StatusServiceUnavailable)
	}))
	defer primary.Close()
	secondary := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		secondaryCalls.Add(1)
		wire, err := io.ReadAll(r.Body); if err != nil { t.Error(err); return }
		var query dns.Msg
		if err := query.Unpack(wire); err != nil { t.Error(err); return }
		answer := new(dns.Msg); answer.SetReply(&query)
		answer.Answer = append(answer.Answer, &dns.A{Hdr:dns.RR_Header{Name:query.Question[0].Name, Rrtype:dns.TypeA, Class:dns.ClassINET, Ttl:30}, A:net.ParseIP("192.0.2.45").To4()})
		body, err := answer.Pack(); if err != nil { t.Error(err); return }
		w.Header().Set("Content-Type", "application/dns-message")
		_, _ = w.Write(body)
	}))
	defer secondary.Close()
	doh := &protectedDoH{providers: []dohProvider{
		{host:"primary", endpoint:primary.URL, client:primary.Client()},
		{host:"secondary", endpoint:secondary.URL, client:secondary.Client()},
	}, cache:make(map[string]dohCacheEntry)}
	query := new(dns.Msg); query.SetQuestion("fallback.example.", dns.TypeA)
	wire, err := query.Pack(); if err != nil { t.Fatal(err) }
	response, err := doh.exchange(t.Context(), wire)
	if err != nil { t.Fatal(err) }
	var answer dns.Msg
	if err := answer.Unpack(response); err != nil { t.Fatal(err) }
	if len(answer.Answer) != 1 { t.Fatalf("secondary answer count=%d",len(answer.Answer)) }
	if primaryCalls.Load()!=1 || secondaryCalls.Load()!=1 { t.Fatalf("primary=%d secondary=%d",primaryCalls.Load(),secondaryCalls.Load()) }
}

func TestProtectedDoHPOSTUsesProtectedTLSAndCachesByTTL(t *testing.T) {
	var requests atomic.Int32
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests.Add(1)
		if r.Method != http.MethodPost || r.URL.Path != "/dns-query" { t.Errorf("unexpected DoH request: %s %s", r.Method, r.URL.Path) }
		if r.Header.Get("Content-Type") != "application/dns-message" { t.Errorf("missing DNS media type") }
		wire, err := io.ReadAll(r.Body); if err != nil { t.Error(err); return }
		var query dns.Msg
		if err := query.Unpack(wire); err != nil { t.Error(err); return }
		answer := new(dns.Msg); answer.SetReply(&query)
		answer.Answer = append(answer.Answer, &dns.A{Hdr:dns.RR_Header{Name:query.Question[0].Name, Rrtype:dns.TypeA, Class:dns.ClassINET, Ttl:60}, A:net.ParseIP("192.0.2.44").To4()})
		body, err := answer.Pack(); if err != nil { t.Error(err); return }
		w.Header().Set("Content-Type", "application/dns-message")
		_, _ = w.Write(body)
	}))
	defer server.Close()

	cert, err := x509.ParseCertificate(server.Certificate().Raw)
	if err != nil { t.Fatal(err) }
	roots := x509.NewCertPool(); roots.AddCert(cert)
	protector := &dohKernelMarkProtector{}
	dialer := &net.Dialer{Timeout: 2*time.Second, Control: SocketControl(protector)}
	transport := &http.Transport{
		Proxy:nil,
		DialContext:func(ctx context.Context, network, _ string)(net.Conn,error){ return dialer.DialContext(ctx, network, server.Listener.Addr().String()) },
		TLSClientConfig:&tls.Config{RootCAs:roots, ServerName:cert.DNSNames[0], MinVersion:tls.VersionTLS12},
	}
	provider := dohProvider{ip:"127.0.0.1", host:cert.DNSNames[0], endpoint:"https://"+cert.DNSNames[0]+"/dns-query", client:&http.Client{Transport:transport, Timeout:3*time.Second}}
	doh := &protectedDoH{providers:[]dohProvider{provider}, cache:make(map[string]dohCacheEntry)}
	query := new(dns.Msg); query.SetQuestion("doh-cache-test.example.", dns.TypeA)
	wire, err := query.Pack(); if err != nil { t.Fatal(err) }

	for i:=0;i<2;i++ {
		conn:=&dohConn{ctx:t.Context(),network:"udp",doh:doh}
		if _,err:=conn.Write(wire); err!=nil { t.Fatal(err) }
		buf:=make([]byte,4096); n,err:=conn.Read(buf); if err!=nil { t.Fatal(err) }
		var response dns.Msg
		if err:=response.Unpack(buf[:n]); err!=nil { t.Fatal(err) }
		if len(response.Answer)!=1 { t.Fatalf("answer count=%d",len(response.Answer)) }
		_ = conn.Close()
	}
	if got:=requests.Load(); got!=1 { t.Fatalf("DoH requests=%d, want one cached request",got) }
	if got:=protector.mark.Load(); got!=0x4f52 { t.Fatalf("DoH HTTPS socket SO_MARK=%#x, want 0x4f52",got) }
}

func TestProtectedDoHResolverEndToEnd(t *testing.T) {
	var requests atomic.Int32
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests.Add(1)
		wire, err := io.ReadAll(r.Body)
		if err != nil { t.Error(err); return }
		var query dns.Msg
		if err := query.Unpack(wire); err != nil { t.Error(err); return }
		answer := new(dns.Msg)
		answer.SetReply(&query)
		for _, question := range query.Question {
			switch question.Qtype {
			case dns.TypeA:
				answer.Answer = append(answer.Answer, &dns.A{Hdr:dns.RR_Header{Name:question.Name, Rrtype:dns.TypeA, Class:dns.ClassINET, Ttl:60}, A:net.ParseIP("192.0.2.44").To4()})
			case dns.TypeAAAA:
				answer.Answer = append(answer.Answer, &dns.AAAA{Hdr:dns.RR_Header{Name:question.Name, Rrtype:dns.TypeAAAA, Class:dns.ClassINET, Ttl:60}, AAAA:net.ParseIP("2001:db8::44")})
			}
		}
		body, err := answer.Pack()
		if err != nil { t.Error(err); return }
		w.Header().Set("Content-Type", "application/dns-message")
		_, _ = w.Write(body)
	}))
	defer server.Close()

	cert, err := x509.ParseCertificate(server.Certificate().Raw)
	if err != nil { t.Fatal(err) }
	roots := x509.NewCertPool()
	roots.AddCert(cert)
	protector := &dohKernelMarkProtector{}
	dialer := &net.Dialer{Timeout: 2*time.Second, Control: SocketControl(protector)}
	transport := &http.Transport{
		Proxy: nil,
		DialContext: func(ctx context.Context, network, _ string) (net.Conn, error) {
			return dialer.DialContext(ctx, "tcp", server.Listener.Addr().String())
		},
		TLSClientConfig: &tls.Config{RootCAs: roots, ServerName: cert.DNSNames[0], MinVersion: tls.VersionTLS12},
	}
	provider := dohProvider{
		ip: "127.0.0.1", host: cert.DNSNames[0],
		endpoint: "https://" + cert.DNSNames[0] + "/dns-query",
		client: &http.Client{Transport: transport, Timeout: 4*time.Second},
	}
	doh := &protectedDoH{providers: []dohProvider{provider}, cache: make(map[string]dohCacheEntry)}
	resolver := doh.resolver()
	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
	defer cancel()
	ips, err := resolver.LookupIP(ctx, "ip", "doh-resolver-test.example.")
	if err != nil { t.Fatalf("net.Resolver DoH lookup failed: %v", err) }
	found := false
	for _, ip := range ips { if ip.Equal(net.ParseIP("192.0.2.44")) { found = true } }
	if !found { t.Fatalf("DoH resolver returned %v, missing expected A record", ips) }
	if requests.Load() == 0 { t.Fatal("DoH HTTP endpoint was not called") }
	if got := protector.mark.Load(); got != 0x4f52 { t.Fatalf("DoH resolver socket SO_MARK=%#x, want 0x4f52", got) }
}

func TestProtectedDoHRejectsInvalidTLSCertificate(t *testing.T) {
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		t.Error("hostname-mismatched DoH certificate must prevent HTTP request")
	}))
	defer server.Close()
	cert, err := x509.ParseCertificate(server.Certificate().Raw)
	if err != nil { t.Fatal(err) }
	roots := x509.NewCertPool()
	roots.AddCert(cert)
	transport := &http.Transport{TLSClientConfig: &tls.Config{
		RootCAs: roots, ServerName: "wrong.example", MinVersion: tls.VersionTLS12,
	}}
	provider := dohProvider{
		ip: "127.0.0.1", host: "wrong.example", endpoint: server.URL,
		client: &http.Client{Transport: transport, Timeout: 3*time.Second},
	}
	doh := &protectedDoH{providers: []dohProvider{provider}, cache: make(map[string]dohCacheEntry)}
	query := new(dns.Msg)
	query.SetQuestion("tls-fail.example.", dns.TypeA)
	wire, err := query.Pack()
	if err != nil { t.Fatal(err) }
	if _, err := doh.exchange(t.Context(), wire); err == nil {
		t.Fatal("DoH accepted a trusted certificate with the wrong hostname")
	}
}
''')

# Linux direct bootstrap resolver uses only configured Cloudflare/Google IPs;
# no UDP/TCP port 53 is emitted by the client resolver.
replace_once("wsscore/client.go",
'''func IsSocketProtectionFailed(err error) bool {
	if errors.Is(err, ErrSocketProtectionFailed) {
		return true
	}
	var dnsErr *net.DNSError
	return errors.As(err, &dnsErr) && strings.Contains(dnsErr.Err, ErrSocketProtectionFailed.Error())
}''',
'''func IsSocketProtectionFailed(err error) bool {
	if err == nil {
		return false
	}
	if errors.Is(err, ErrSocketProtectionFailed) || strings.Contains(err.Error(), ErrSocketProtectionFailed.Error()) {
		return true
	}
	var dnsErr *net.DNSError
	return errors.As(err, &dnsErr) && strings.Contains(dnsErr.Err, ErrSocketProtectionFailed.Error())
}''')

replace_once("wsscore/client.go",
'''Resolver: ProtectedResolver(protector, nameservers)''',
'''Resolver: ProtectedDoHResolver(protector, nameservers)''')

# Nested Go modules keep independent checksum files. The root module's
# go.sum is not consulted when connectcore or wsscore is tested directly.
checksum_lines = [
    "github.com/miekg/dns v1.1.72 h1:vhmr+TF2A3tuoGNkLDFK9zi36F2LS+hKTRW0Uf8kbzI=",
    "github.com/miekg/dns v1.1.72/go.mod h1:+EuEPhdHOsfk6Wk5TT2CzssZdqkmFhf8r+aVyDEToIs=",
    "golang.org/x/mod v0.31.0 h1:HaW9xtz0+kOcWKwli0ZXy79Ix+UW/vOfmWI5QVd2tgI=",
    "golang.org/x/mod v0.31.0/go.mod h1:43JraMp9cGx1Rx3AqioxrbrhNsLl2l/iNAvuBkrezpg=",
    "golang.org/x/net v0.48.0 h1:zyQRTTrjc33Lhh0fBgT/H3oZq9WuvRR5gPC70xpDiQU=",
    "golang.org/x/net v0.48.0/go.mod h1:+ndRgGjkh8FGtu1w1FGbEC31if4VrNVMuKTgcAAnQRY=",
    "golang.org/x/sync v0.19.0 h1:vV+1eWNmZ5geRlYjzm2adRgW2/mcpevXNg50YZtPCE4=",
    "golang.org/x/sync v0.19.0/go.mod h1:9KTHXmSnoGruLpwFjVSX0lNNA75CykiMECbovNTZqGI=",
    "golang.org/x/sys v0.39.0 h1:CvCKL8MeisomCi6qNZ+wbb0DN9E5AATixKsvNtMoMFk=",
    "golang.org/x/sys v0.39.0/go.mod h1:OgkHotnGiDImocRcuBABYBEXf8A9a87e/uXjp9XT3ks=",
    "golang.org/x/tools v0.40.0 h1:yLkxfA+Qnul4cs9QA3KnlFu0lVmd8JJfoq+E41uSutA=",
    "golang.org/x/tools v0.40.0/go.mod h1:Ik/tzLRlbscWpqqMRjyWYDisX8bG13FrdXp3o4Sr9lc=",
]
for module_path in ("connectcore/go.sum", "wsscore/go.sum"):
    checksum_path = root / module_path
    existing = checksum_path.read_text(encoding="utf-8") if checksum_path.exists() else ""
    for checksum in checksum_lines:
        if checksum not in existing.splitlines():
            existing = existing.rstrip("\n") + "\n" + checksum + "\n"
    checksum_path.write_text(existing.lstrip("\n"), encoding="utf-8")

replace_once("wsscore/VERSION", "0.7.0", "0.7.1")
replace_once("connectcore/go.mod",
'''github.com/openrung/openrung/wsscore v0.7.0''',
'''github.com/openrung/openrung/wsscore v0.7.1''')
replace_once("go.mod",
'''github.com/openrung/openrung/wsscore v0.7.0''',
'''github.com/openrung/openrung/wsscore v0.7.1''')

replace_once("wsscore/go.mod",
'''require (
\tgithub.com/gorilla/websocket v1.5.3
\tgithub.com/hashicorp/yamux v0.1.2
)''',
'''require (
\tgithub.com/gorilla/websocket v1.5.3
\tgithub.com/hashicorp/yamux v0.1.2
\tgithub.com/miekg/dns v1.1.72
)''')
