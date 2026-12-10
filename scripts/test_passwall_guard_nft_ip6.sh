#!/bin/sh
# nftables ip6-family PassWall chain regression test.
set -eu
GUARD="${1:-package/openrung-client/files/openrung-passwall-guard}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"
export NFT6_TEST_STATE="$TMP/rules"
cat > "$TMP/bin/nft" <<'MOCK'
#!/bin/sh
STATE="$NFT6_TEST_STATE"
[ -f "$STATE" ] || : > "$STATE"
[ "$1" = "-a" ] && shift
if [ "$1" = "list" ] && [ "$2" = "table" ]; then
  [ "$3/$4" = "ip6/passwall" ] && exit 0
  exit 1
fi
if [ "$1" = "list" ] && [ "$2" = "chain" ]; then
  family="$3"; chain="$5"
  [ "$family/$4" = "ip6/passwall" ] || exit 1
  case "$chain" in PSW_OUTPUT_MANGLE|PSW_OUTPUT_NAT) ;; *) exit 1 ;; esac
  while IFS='|' read -r c handle rule; do
    [ "$c" = "$chain" ] && printf '%s # handle %s\n' "$rule" "$handle"
  done < "$STATE"
  exit 0
fi
if [ "$1" = "insert" ] && [ "$2" = "rule" ]; then
  [ "$3/$4" = "ip6/passwall" ] || exit 1
  chain="$5"; mark="$8"; comment="${11}"
  handle="$(($(wc -l < "$STATE") + 1))"
  printf '%s|%s|meta mark %s return comment "%s"\n' "$chain" "$handle" "$mark" "$comment" >> "$STATE"
  exit 0
fi
if [ "$1" = "delete" ] && [ "$2" = "rule" ]; then
  [ "$3/$4" = "ip6/passwall" ] || exit 1
  chain="$5"; handle="$7"
  grep -v "^$chain|$handle|" "$STATE" > "$STATE.tmp" || true
  mv "$STATE.tmp" "$STATE"
  exit 0
fi
exit 2
MOCK
chmod +x "$TMP/bin/nft"
run_guard() { PATH="$TMP/bin:/usr/bin:/bin" sh "$GUARD" "$1"; }
: > "$NFT6_TEST_STATE"
run_guard once
run_guard once
[ "$(grep -c '^PSW_OUTPUT_MANGLE|' "$NFT6_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^PSW_OUTPUT_NAT|' "$NFT6_TEST_STATE")" -eq 1 ]
grep -q 'meta mark 0x4f52 return comment "openrung-passwall-guard"' "$NFT6_TEST_STATE"
run_guard cleanup
[ ! -s "$NFT6_TEST_STATE" ]
echo "PASS: nftables ip6 PassWall bypass idempotency and owned-rule cleanup"
