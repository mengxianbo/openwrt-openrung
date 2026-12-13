#!/usr/bin/env python3
"""Add the signed, credential-redacted relay directory CLI to upstream OpenRung."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "upstream")
main = root / "cmd/client/main.go"
if not main.is_file():
    raise SystemExit(f"not an OpenRung source tree: {root}")
source = main.read_text(encoding="utf-8")
anchor = '\tcase "check":\n\t\treturn runCheck(args[1:])\n'
if source.count(anchor) != 1:
    raise SystemExit("main.go list-command patch anchor is missing or ambiguous")
source = source.replace(anchor, anchor + '\tcase "list":\n\t\treturn runList(args[1:])\n')
main.write_text(source, encoding="utf-8")

# The upstream interactive ranker intentionally probes only its first eight
# candidates. LuCI must show a measured TCP-connect latency for every relay in
# the signed directory (the protocol caps this page at 20), so add a bounded
# directory-only method without changing connect-ladder ranking policy.
directory = root / "connectcore/directory.go"
directory_source = directory.read_text(encoding="utf-8")
if "func (s *Engine) RankedDirectoryAll(" in directory_source:
    raise SystemExit("RankedDirectoryAll already exists; refusing duplicate patch")
directory_source += r'''

// RankedDirectoryAll returns every usable signed directory relay with an
// individual client-side TCP connect measurement. DirectoryRelayLimit bounds
// the broker page at 20, so this fan-out remains bounded. A nil ProbeMS means
// the TCP probe timed out or failed; callers must display that as unavailable.
func (s *Engine) DirectoryNotAfter(ctx context.Context, brokerURL string) (time.Time, error) {
    resp, err := s.fetchDirectory(ctx, brokerURL)
    if err != nil { return time.Time{}, err }
    return resp.NotAfter, nil
}

func (s *Engine) RankedDirectoryAll(ctx context.Context, brokerURL string) ([]DirectoryRelay, error) {
    resp, err := s.fetchDirectory(ctx, brokerURL)
    if err != nil {
        return nil, err
    }
    candidates := usableRelays(resp)
    if len(candidates) == 1 {
        probeCtx, cancel := context.WithTimeout(ctx, RelayRankProbeTimeout)
        defer cancel()
        ms, probeErr := s.relayDialer()(probeCtx, candidates[0].PublicHost, candidates[0].PublicPort)
        var measured *int64
        if probeErr == nil { measured = &ms }
        return []DirectoryRelay{{Relay: candidates[0], ProbeMS: measured}}, nil
    }
    ranked := rankByTCPLatency(ctx, candidates, len(candidates), RelayRankProbeTimeout, RelayRankBucketMS, s.relayDialer())
    out := make([]DirectoryRelay, 0, len(ranked))
    for _, item := range ranked {
        out = append(out, DirectoryRelay{Relay: item.relay, ProbeMS: item.probeMS})
    }
    return out, nil
}
'''
directory.write_text(directory_source, encoding="utf-8")

tag = chr(96)
go = r'''package main

import (
    "context"
    "encoding/json"
    "flag"
    "fmt"
    "os"
    "sort"
    "time"

    "github.com/openrung/openrung/connectcore"
)

type directoryEntry struct {
    ID string TAGjson:"id"TAG
    Label string TAGjson:"label,omitempty"TAG
    Host string TAGjson:"host"TAG
    Port int TAGjson:"port"TAG
    City string TAGjson:"city,omitempty"TAG
    Country string TAGjson:"country,omitempty"TAG
    CountryCode string TAGjson:"country_code,omitempty"TAG
    NodeClass string TAGjson:"node_class,omitempty"TAG
    Transport string TAGjson:"transport,omitempty"TAG
    ExpiresAt string TAGjson:"expires_at"TAG
    ProbeMS *int64 TAGjson:"probe_ms,omitempty"TAG
}

type directoryListOutput struct {
    Count int TAGjson:"count"TAG
    FetchedAt string TAGjson:"fetched_at"TAG
    NotAfterUnix int64 TAGjson:"not_after_unix"TAG
    Relays []directoryEntry TAGjson:"relays"TAG
}

func buildDirectoryOutput(relays []connectcore.DirectoryRelay, notAfter time.Time, now time.Time) directoryListOutput {
    out := directoryListOutput{FetchedAt: now.UTC().Format(time.RFC3339), NotAfterUnix: notAfter.Unix(), Relays: make([]directoryEntry, 0, len(relays))}
    sort.SliceStable(relays, func(i, j int) bool {
        if relays[i].ProbeMS == nil { return false }
        if relays[j].ProbeMS == nil { return true }
        return *relays[i].ProbeMS < *relays[j].ProbeMS
    })
    for _, item := range relays {
        r := item.Relay
        out.Relays = append(out.Relays, directoryEntry{
            ID: r.ID, Label: r.Label, Host: r.PublicHost, Port: r.PublicPort,
            City: r.City, Country: r.Country, CountryCode: r.CountryCode,
            NodeClass: r.NodeClass, Transport: r.Transport,
            ExpiresAt: r.ExpiresAt.UTC().Format(time.RFC3339), ProbeMS: item.ProbeMS,
        })
    }
    out.Count = len(out.Relays)
    return out
}

func runList(args []string) error {
    fs := flag.NewFlagSet("list", flag.ContinueOnError)
    brokerURL := fs.String("broker", "", "broker base URL override; empty races the built-in HTTPS fronts")
    if err := fs.Parse(args); err != nil { return err }

    // Reuse the service's Linux SO_MARK and physical-DNS protection. Never
    // fall back to an unprotected broker fetch or latency probe.
    host := newEngineHost(nil, "", false)
    if host.initErr != nil {
        return fmt.Errorf("initialize direct-WAN socket protection: %w", host.initErr)
    }
    ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
    defer cancel()
    notAfter, err := host.engine.DirectoryNotAfter(ctx, *brokerURL)
    if err != nil { return fmt.Errorf("fetch signed relay directory: %w", err) }
    relays, err := host.engine.RankedDirectoryAll(ctx, *brokerURL)
    if err != nil { return fmt.Errorf("probe signed relay directory: %w", err) }
    encoder := json.NewEncoder(os.Stdout)
    encoder.SetEscapeHTML(true)
    if err := encoder.Encode(buildDirectoryOutput(relays, notAfter, time.Now())); err != nil {
        return fmt.Errorf("encode relay directory: %w", err)
    }
    return nil
}
'''.replace("TAG", tag)

test = r'''package main

import (
    "encoding/json"
    "strings"
    "testing"
    "time"

    "github.com/openrung/openrung/brokerapi"
    "github.com/openrung/openrung/connectcore"
)

func TestDirectoryOutputDoesNotExposeRelayCredentials(t *testing.T) {
    latency := int64(23)
    got := buildDirectoryOutput([]connectcore.DirectoryRelay{{
        Relay: brokerapi.RelayDescriptor{
            ID: "relay_test", Label: "Test", PublicHost: "192.0.2.1", PublicPort: 443,
            RelayGeoLocation: brokerapi.RelayGeoLocation{City: "Test City", Country: "Testland", CountryCode: "TL"},
            ClientID: "must-never-leak", RealityPublicKey: "must-never-leak-either",
            ExpiresAt: time.Date(2030, 1, 2, 3, 4, 5, 0, time.UTC),
        },
        ProbeMS: &latency,
    }}, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC), time.Date(2029, 1, 1, 0, 0, 0, 0, time.UTC))

    data, err := json.Marshal(got)
    if err != nil { t.Fatal(err) }
    encoded := string(data)
    for _, secret := range []string{"must-never-leak", "client_id", "reality_public_key"} {
        if strings.Contains(encoded, secret) { t.Fatalf("directory output leaked %q: %s", secret, encoded) }
    }
    for _, field := range []string{"relay_test", "Test City", "country_code", "probe_ms", "not_after_unix"} {
        if !strings.Contains(encoded, field) { t.Fatalf("directory output missing %q: %s", field, encoded) }
    }
    if got.Count != 1 || len(got.Relays) != 1 { t.Fatalf("unexpected count: %+v", got) }
}
'''

for name, body in {
    "cmd/client/directory_list.go": go,
    "cmd/client/directory_list_test.go": test,
}.items():
    path = root / name
    if path.exists():
        raise SystemExit(f"refusing to overwrite upstream file: {name}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(body, encoding="utf-8")

print("OpenRung signed relay directory CLI patch applied.")
