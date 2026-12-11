package main

import (
	"encoding/binary"
	"testing"
	"time"
)

func testAResponse() []byte {
	q := makeQuery("example.com", 1)
	b := append([]byte(nil), q...)
	binary.BigEndian.PutUint16(b[2:4], 0x8180)
	binary.BigEndian.PutUint16(b[6:8], 1)
	// Compressed owner name, A/IN, TTL=60, RDLENGTH=4, 192.0.2.1.
	b = append(b, 0xc0, 0x0c, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, 192, 0, 2, 1)
	return b
}

func readAnswerTTL(t *testing.T, packet []byte) uint32 {
	t.Helper()
	p := 12
	p = skipName(packet, p)
	if p < 0 || p+4 > len(packet) { t.Fatal("invalid question") }
	p += 4
	p = skipName(packet, p)
	if p < 0 || p+10 > len(packet) { t.Fatal("invalid answer") }
	return binary.BigEndian.Uint32(packet[p+4:p+8])
}

func TestDoHWireQueryAndQuestionKey(t *testing.T) {
	q := makeQuery("Example.COM", 1)
	if len(q) < 17 { t.Fatal("DNS wire query is too short") }
	if got := binary.BigEndian.Uint16(q[4:6]); got != 1 { t.Fatalf("QDCOUNT=%d", got) }
	if got := questionKey(q); got != questionKey(makeQuery("Example.COM", 1)) {
		t.Fatalf("transaction ID should not affect cache key: %q", got)
	}
	if got := questionKey(q); got == questionKey(makeQuery("example.com", 1)) {
		t.Fatalf("cache key must preserve exact QNAME casing for DNS 0x20 checks")
	}
}

func TestTTLCacheExpiresAndReturnsRemainingTTL(t *testing.T) {
	packet := testAResponse()
	if got := minTTL(packet); got != 60 { t.Fatalf("minTTL=%d, want 60", got) }
	cache := cacheStore{items: make(map[string]entry)}
	cache.put("example.com/1/1", packet, 60)
	got, ok := cache.get("example.com/1/1")
	if !ok { t.Fatal("fresh cache entry missed") }
	if ttl := readAnswerTTL(t, got); ttl > 60 { t.Fatalf("cached TTL increased: %d", ttl) }
	ageDNSPacket(got, 7*time.Second)
	if ttl := readAnswerTTL(t, got); ttl != 53 { t.Fatalf("aged TTL=%d, want 53", ttl) }
	cache.put("expired", packet, 1)
	cache.mu.Lock()
	v := cache.items["expired"]
	v.expires = time.Now().Add(-time.Second)
	cache.items["expired"] = v
	cache.mu.Unlock()
	if _, ok := cache.get("expired"); ok { t.Fatal("expired cache entry was returned") }
}

func TestDoHURLRequiresHTTPS(t *testing.T) {
	for _, raw := range []string{"http://dns.example/dns-query", "https://user:pass@dns.example/dns-query", "https://dns.example:8443/dns-query"} {
		if _, err := newResolver(raw); err == nil { t.Fatalf("accepted invalid DoH URL %q", raw) }
	}
}
