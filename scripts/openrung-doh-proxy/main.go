// OpenRung's local DNS-over-HTTPS forwarder.
// It accepts DNS wire messages on loopback and forwards them as RFC 8484 POSTs.
// All outbound sockets carry SO_MARK=0x4f52; hostname bootstrap is itself DoH.
package main

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/binary"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"syscall"
	"time"
)

const (
	directMark = 0x4f52
	maxDNSSize = 65535
	cacheLimit = 4096
)

type entry struct { packet []byte; stored time.Time; expires time.Time }
type cacheStore struct { mu sync.Mutex; items map[string]entry }

func (c *cacheStore) get(key string) ([]byte, bool) {
	c.mu.Lock(); defer c.mu.Unlock()
	v, ok := c.items[key]
	if !ok { return nil, false }
	if !time.Now().Before(v.expires) { delete(c.items,key); return nil,false }
	packet := append([]byte(nil),v.packet...)
	ageDNSPacket(packet, time.Since(v.stored))
	return packet,true
}
func (c *cacheStore) put(key string, packet []byte, ttl uint32) {
	if ttl == 0 || ttl > 86400 { return }
	c.mu.Lock(); defer c.mu.Unlock()
	if len(c.items) >= cacheLimit { for k := range c.items { delete(c.items,k); break } }
	now := time.Now()
	c.items[key] = entry{packet:append([]byte(nil),packet...),stored:now,expires:now.Add(time.Duration(ttl)*time.Second)}
}

type resolver struct {
	endpoint *url.URL
	client *http.Client
	bootstrap *http.Client
	cache cacheStore
}

func markedDialer() *net.Dialer {
	return &net.Dialer{Timeout:8*time.Second,KeepAlive:30*time.Second,Control:func(_, _ string, raw syscall.RawConn) error {
		var setErr error
		if err:=raw.Control(func(fd uintptr){ setErr=syscall.SetsockoptInt(int(fd),syscall.SOL_SOCKET,36,directMark) }); err!=nil { return err }
		return setErr
	}}
}

func makeHTTPClient(serverName string, fixedIP net.IP) *http.Client {
	d := markedDialer()
	tr := &http.Transport{
		Proxy:nil,
		TLSClientConfig:&tls.Config{MinVersion:tls.VersionTLS12,ServerName:serverName},
		DialContext:func(ctx context.Context, network, address string)(net.Conn,error){
			host,port,err:=net.SplitHostPort(address); if err!=nil{return nil,err}
			if fixedIP!=nil { host=fixedIP.String() }
			return d.DialContext(ctx,network,net.JoinHostPort(host,port))
		},
		TLSHandshakeTimeout:8*time.Second,ResponseHeaderTimeout:8*time.Second,
		IdleConnTimeout:60*time.Second,MaxIdleConns:16,MaxIdleConnsPerHost:8,
	}
	return &http.Client{Transport:tr,Timeout:12*time.Second}
}

func newResolver(raw string)(*resolver,error) {
	u,err:=url.Parse(raw); if err!=nil{return nil,err}
	if u.Scheme!="https" || u.Hostname()=="" || (u.Port()!=""&&u.Port()!="443") || u.User!=nil || u.Fragment!="" { return nil,errors.New("DoH URL must be an HTTPS URL without credentials or fragment") }
	if u.Path=="" { u.Path="/dns-query" }
	// The bootstrap resolver is Cloudflare DoH reached by pinned IP. It is
	// used only to resolve a custom endpoint hostname; never as plaintext DNS.
	bootstrapIP:=net.ParseIP("1.1.1.1")
	bootstrap:=makeHTTPClient("cloudflare-dns.com",bootstrapIP)
	var targetIP net.IP
	if ip:=net.ParseIP(u.Hostname()); ip!=nil { targetIP=ip } else {
		q:=makeQuery(u.Hostname(),1)
		req,err:=http.NewRequest("POST","https://cloudflare-dns.com/dns-query",bytes.NewReader(q)); if err!=nil{return nil,err}
		req.Header.Set("Content-Type","application/dns-message"); req.Header.Set("Accept","application/dns-message")
		resp,err:=bootstrap.Do(req); if err!=nil{return nil,fmt.Errorf("encrypted DoH bootstrap: %w",err)}
		body,readErr:=io.ReadAll(io.LimitReader(resp.Body,maxDNSSize+1)); resp.Body.Close()
		if readErr!=nil{return nil,readErr}; if resp.StatusCode!=200||len(body)>maxDNSSize{return nil,fmt.Errorf("DoH bootstrap HTTP status/size: %d/%d",resp.StatusCode,len(body))}
		targetIP=firstA(body); if targetIP==nil{return nil,errors.New("DoH bootstrap returned no IPv4 address")}
	}
	return &resolver{endpoint:u,client:makeHTTPClient(u.Hostname(),targetIP),bootstrap:bootstrap,cache:cacheStore{items:make(map[string]entry)}},nil
}

func makeQuery(name string, typ uint16) []byte {
	b:=make([]byte,12); binary.BigEndian.PutUint16(b[0:2],uint16(time.Now().UnixNano())); binary.BigEndian.PutUint16(b[2:4],0x0100); binary.BigEndian.PutUint16(b[4:6],1)
	for _,part:=range strings.Split(strings.TrimSuffix(name,"."),"."){ if len(part)==0||len(part)>63{return nil}; b=append(b,byte(len(part))); b=append(b,part...) }
	b=append(b,0,byte(typ>>8),byte(typ),0,1); return b
}
func questionKey(q []byte) string {
	if len(q)<17{return ""}
	n:=12; for n<len(q)&&q[n]!=0 { l:=int(q[n]); if l>63||n+1+l>len(q){return ""}; n+=1+l }
	if n+5>len(q){return ""}
	// Keep flags, EDNS options, DNSSEC bits, and the exact question casing
	// in the key; only the transaction ID is request-specific. This preserves
	// the QNAME bytes for DNS 0x20 case-randomization checks on cache hits.
	key:=append([]byte(nil),q...)
	key[0],key[1]=0,0
	return string(key)
}
func firstA(msg []byte) net.IP {
	if len(msg)<12{return nil}; qd:=int(binary.BigEndian.Uint16(msg[4:6])); an:=int(binary.BigEndian.Uint16(msg[6:8])); p:=12
	for i:=0;i<qd;i++ { p=skipName(msg,p); if p<0||p+4>len(msg){return nil}; p+=4 }
	for i:=0;i<an;i++ { p=skipName(msg,p); if p<0||p+10>len(msg){return nil}; typ:=binary.BigEndian.Uint16(msg[p:p+2]); l:=int(binary.BigEndian.Uint16(msg[p+8:p+10])); p+=10; if p+l>len(msg){return nil}; if typ==1&&l==4{return net.IP(append([]byte(nil),msg[p:p+4]...))}; p+=l }
	return nil
}
func skipName(b []byte,p int) int {
	for steps:=0;steps<128&&p<len(b);steps++ { x:=int(b[p]); if x==0{return p+1}; if x&0xc0==0xc0 { if p+1>=len(b){return -1}; return p+2 }; if x&0xc0!=0||p+1+x>len(b){return -1}; p+=1+x }; return -1
}
func ageDNSPacket(msg []byte, age time.Duration) {
	if len(msg) < 12 { return }
	seconds := uint32(age / time.Second)
	qd := int(binary.BigEndian.Uint16(msg[4:6]))
	counts := []int{
		int(binary.BigEndian.Uint16(msg[6:8])),
		int(binary.BigEndian.Uint16(msg[8:10])),
		int(binary.BigEndian.Uint16(msg[10:12])),
	}
	p := 12
	for i:=0; i<qd; i++ {
		p=skipName(msg,p); if p<0||p+4>len(msg){return}; p+=4
	}
	for _, count := range counts {
		for i:=0; i<count; i++ {
			p=skipName(msg,p); if p<0||p+10>len(msg){return}
			ttlOffset:=p+4
			ttl:=binary.BigEndian.Uint32(msg[ttlOffset:ttlOffset+4])
			if ttl>seconds { ttl-=seconds } else { ttl=0 }
			binary.BigEndian.PutUint32(msg[ttlOffset:ttlOffset+4],ttl)
			rdlen:=int(binary.BigEndian.Uint16(msg[p+8:p+10]))
			p+=10; if p+rdlen>len(msg){return}; p+=rdlen
		}
	}
}

func minTTL(msg []byte) uint32 {
	if len(msg)<12{return 0}; qd:=int(binary.BigEndian.Uint16(msg[4:6])); an:=int(binary.BigEndian.Uint16(msg[6:8])); ns:=int(binary.BigEndian.Uint16(msg[8:10])); ar:=int(binary.BigEndian.Uint16(msg[10:12])); p:=12
	for i:=0;i<qd;i++ { p=skipName(msg,p); if p<0||p+4>len(msg){return 0}; p+=4 }
	var ttl uint32=86400; found:=false
	for i:=0;i<an+ns+ar;i++ { p=skipName(msg,p); if p<0||p+10>len(msg){return 0}; t:=binary.BigEndian.Uint32(msg[p+4:p+8]); l:=int(binary.BigEndian.Uint16(msg[p+8:p+10])); p+=10; if p+l>len(msg){return 0}; if i<an {if t<ttl{ttl=t}; found=true}; p+=l }
	if !found{return 0}; return ttl
}
func (r *resolver) query(ctx context.Context, q []byte)([]byte,error) {
	if len(q)<12||len(q)>maxDNSSize{return nil,errors.New("invalid DNS packet")}
	key:=questionKey(q); if key==""{return nil,errors.New("invalid DNS question")}
	if hit,ok:=r.cache.get(key);ok { copy(hit[:2],q[:2]); return hit,nil }
	req,err:=http.NewRequestWithContext(ctx,"POST",r.endpoint.String(),bytes.NewReader(q)); if err!=nil{return nil,err}
	req.Header.Set("Content-Type","application/dns-message"); req.Header.Set("Accept","application/dns-message")
	resp,err:=r.client.Do(req); if err!=nil{return nil,err}
	body,err:=io.ReadAll(io.LimitReader(resp.Body,maxDNSSize+1)); resp.Body.Close()
	if err!=nil{return nil,err}; if resp.StatusCode!=http.StatusOK{return nil,fmt.Errorf("DoH HTTP status %d",resp.StatusCode)}
	if len(body)<12||len(body)>maxDNSSize||!strings.EqualFold(resp.Header.Get("Content-Type"),"application/dns-message"){return nil,errors.New("invalid DoH response")}
	copy(body[:2],q[:2])
	flags := binary.BigEndian.Uint16(body[2:4])
	rcode := flags & 0x000f
	if flags&0x8000 != 0 && (rcode == 0 || rcode == 3) {
		r.cache.put(key, body, minTTL(body))
	}
	return body,nil
}

func (r *resolver) serveUDP(pc net.PacketConn) {
	buf:=make([]byte,maxDNSSize)
	for { n,a,e:=pc.ReadFrom(buf); if e!=nil{return}; q:=append([]byte(nil),buf[:n]...)
		go func(addr net.Addr,q []byte){ctx,cancel:=context.WithTimeout(context.Background(),13*time.Second); defer cancel(); ans,err:=r.query(ctx,q); if err==nil{_,_=pc.WriteTo(ans,addr)} }(a,q)
	}
}
func (r *resolver) serveTCP(ln net.Listener) {
	for { c,e:=ln.Accept(); if e!=nil{return}; go func(c net.Conn){defer c.Close(); _=c.SetDeadline(time.Now().Add(15*time.Second)); var h [2]byte; if _,e:=io.ReadFull(c,h[:]);e!=nil{return}; n:=int(binary.BigEndian.Uint16(h[:])); if n<12||n>maxDNSSize{return}; q:=make([]byte,n); if _,e:=io.ReadFull(c,q);e!=nil{return}; ctx,cancel:=context.WithTimeout(context.Background(),13*time.Second); defer cancel(); ans,e:=r.query(ctx,q); if e!=nil{return}; binary.BigEndian.PutUint16(h[:],uint16(len(ans))); _,_=c.Write(h[:]); _,_=c.Write(ans) }(c) }
}
func main() {
	listen:=flag.String("listen","127.0.0.1:5353","loopback DNS listener")
	flag.Parse()
	raw:=os.Getenv("OPENRUNG_DOH_URL"); if raw==""{raw="https://cloudflare-dns.com/dns-query"}
	r,err:=newResolver(raw); if err!=nil{fmt.Fprintln(os.Stderr,err);os.Exit(1)}
	udp,err:=net.ListenPacket("udp",*listen);if err!=nil{fmt.Fprintln(os.Stderr,err);os.Exit(1)}
	tcp,err:=net.Listen("tcp",*listen);if err!=nil{udp.Close();fmt.Fprintln(os.Stderr,err);os.Exit(1)}
	fmt.Fprintln(os.Stderr,"OpenRung DoH listener ready at",*listen,"using",r.endpoint.Host)
	go r.serveUDP(udp);r.serveTCP(tcp)
}
