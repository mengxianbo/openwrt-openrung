#!/bin/sh
set -eu
HELPER="${1:-package/openrung-client/files/openrung-ipv6-policy}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"
export IP6_POLICY_STATE="$TMP/rules"
export IP6_POLICY_ROUTE="$TMP/route"
export OPENRUNG_IPV6_POLICY_STATE="$TMP/owned"
: > "$IP6_POLICY_STATE"
echo default > "$IP6_POLICY_ROUTE"
cat > "$TMP/bin/ip" <<'MOCK'
#!/bin/sh
[ "$1" = "-6" ] || exit 90
shift
case "$1" in
  route)
    if [ "$2" = "get" ]; then
      [ -s "$IP6_POLICY_ROUTE" ] || exit 1
      if [ -n "$IP6_POLICY_ROUTE_RESULT" ]; then echo "$IP6_POLICY_ROUTE_RESULT"; else echo "2001:4860:4860::8888 dev eth0 src 2001:db8::2"; fi
      exit 0
    fi
    [ -s "$IP6_POLICY_ROUTE" ] && cat "$IP6_POLICY_ROUTE"
    exit 0
    ;;
  rule)
    shift
    case "$1" in
      show) cat "$IP6_POLICY_STATE"; exit 0 ;;
      add)
        printf '%s\n' "1000: from all fwmark 0x4f52/0xffffffff lookup main" >> "$IP6_POLICY_STATE"
        exit 0
        ;;
      del)
        if grep -Fq '1000: from all fwmark 0x4f52/0xffffffff lookup main' "$IP6_POLICY_STATE"; then
          grep -Fv '1000: from all fwmark 0x4f52/0xffffffff lookup main' "$IP6_POLICY_STATE" > "$IP6_POLICY_STATE.tmp" || true
          mv "$IP6_POLICY_STATE.tmp" "$IP6_POLICY_STATE"
          exit 0
        fi
        exit 1
        ;;
    esac
    ;;
esac
exit 2
MOCK
chmod +x "$TMP/bin/ip"
run() { PATH="$TMP/bin:/usr/bin:/bin" sh "$HELPER" "$1"; }
run once
run once
[ "$(grep -c 'fwmark 0x4f52/0xffffffff lookup main' "$IP6_POLICY_STATE")" -eq 1 ]
run cleanup
[ ! -s "$IP6_POLICY_STATE" ]

# No IPv6 default route: defer without creating a policy rule or affecting IPv4.
: > "$IP6_POLICY_STATE"
: > "$IP6_POLICY_ROUTE"
run once
[ ! -s "$IP6_POLICY_STATE" ]

# A conflicting marked rule must fail rather than silently route through a proxy table.
echo default > "$IP6_POLICY_ROUTE"
echo '500: from all fwmark 0x4f52/0xffffffff lookup 100' > "$IP6_POLICY_STATE"
if run once; then
  echo "FAIL: conflicting IPv6 fwmark rule was accepted" >&2
  exit 1
fi

# A pre-existing identical rule is not ours and must survive cleanup.
echo '1000: from all fwmark 0x4f52/0xffffffff lookup main' > "$IP6_POLICY_STATE"
run once
run cleanup
grep -q 'fwmark 0x4f52/0xffffffff lookup main' "$IP6_POLICY_STATE"

# Reject a marked route lookup that still selects a proxy routing table.
export IP6_POLICY_ROUTE_RESULT="2001:4860:4860::8888 dev tun0 table 100"
if run once; then
  echo "FAIL: marked IPv6 route was accepted through proxy table 100" >&2
  exit 1
fi
unset IP6_POLICY_ROUTE_RESULT

echo "PASS: IPv6 fwmark route idempotency, no-IPv6 deferral, conflict detection and cleanup"
