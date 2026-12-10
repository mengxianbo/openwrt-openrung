#!/bin/sh
# Legacy ip6tables PassWall guard regression test.
set -eu
GUARD="${1:-package/openrung-client/files/openrung-passwall-guard}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"
export IP6TABLES_TEST_STATE="$TMP/rules"
cat > "$TMP/bin/ip6tables" <<'MOCK'
#!/bin/sh
STATE="$IP6TABLES_TEST_STATE"
[ -f "$STATE" ] || : > "$STATE"
[ "$1" = "-t" ] || exit 2
table="$2"; op="$3"; chain="$4"; shift 4
case "$op" in
  -S)
    case "$table/$chain" in mangle/PSW_OUTPUT|nat/PSW_OUTPUT) ;; *) exit 1 ;; esac
    while IFS='|' read -r t c mark owner; do
      [ "$t" = "$table" ] && [ "$c" = "$chain" ] || continue
      printf '%s\n' "-A $chain -m mark --mark $mark -m comment --comment $owner -j RETURN"
    done < "$STATE"
    exit 0 ;;
  -I)
    [ "$1" = "1" ] || exit 2; shift
    [ "$1" = "-m" ] && [ "$2" = "mark" ] && [ "$3" = "--mark" ] || exit 2
    mark="$4"; shift 4
    [ "$1" = "-m" ] && [ "$2" = "comment" ] && [ "$3" = "--comment" ] || exit 2
    owner="$4"
    printf '%s|%s|%s|%s\n' "$table" "$chain" "$mark" "$owner" >> "$STATE"
    exit 0 ;;
  -C)
    mark="$4"; owner="$8"
    grep -Fqx "$table|$chain|$mark|$owner" "$STATE" ;;
  -D)
    mark="$4"; owner="$8"
    grep -Fvx "$table|$chain|$mark|$owner" "$STATE" > "$STATE.tmp" || true
    mv "$STATE.tmp" "$STATE" ;;
  *) exit 2 ;;
esac
MOCK
chmod +x "$TMP/bin/ip6tables"
run_guard() { PATH="$TMP/bin:/usr/bin:/bin" sh "$GUARD" "$1"; }
: > "$IP6TABLES_TEST_STATE"
run_guard once
run_guard once
[ "$(grep -c '^mangle|PSW_OUTPUT|' "$IP6TABLES_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^nat|PSW_OUTPUT|' "$IP6TABLES_TEST_STATE")" -eq 1 ]
grep -q '^mangle|PSW_OUTPUT|0x4f52/0xffffffff|openrung-passwall-guard$' "$IP6TABLES_TEST_STATE"
grep -q '^nat|PSW_OUTPUT|0x4f52/0xffffffff|openrung-passwall-guard$' "$IP6TABLES_TEST_STATE"
run_guard cleanup
[ ! -s "$IP6TABLES_TEST_STATE" ]
echo "PASS: legacy ip6tables PassWall bypass idempotency and owned-rule cleanup"
