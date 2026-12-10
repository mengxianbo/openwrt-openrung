#!/bin/sh
# Legacy iptables PassWall guard regression test.
set -eu

GUARD="${1:-package/openrung-client/files/openrung-passwall-guard}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"
export IPTABLES_TEST_STATE="$TMP/iptables-rules"

cat > "$TMP/bin/iptables" <<'MOCK'
#!/bin/sh
STATE="$IPTABLES_TEST_STATE"
[ -f "$STATE" ] || : > "$STATE"
[ "$1" = "-t" ] || exit 2
table="$2"
op="$3"
chain="$4"
shift 4

case "$op" in
    -S)
        case "$table/$chain" in
            mangle/PSW_OUTPUT|nat/PSW_OUTPUT) ;;
            *) exit 1 ;;
        esac
        while IFS='|' read -r t c mark owner; do
            [ "$t" = "$table" ] && [ "$c" = "$chain" ] || continue
            if [ -n "$owner" ]; then
                printf '%s\n' "-A $chain -m mark --mark $mark -m comment --comment $owner -j RETURN"
            else
                printf '%s\n' "-A $chain -m mark --mark $mark -j RETURN"
            fi
        done < "$STATE"
        exit 0
        ;;
    -I)
        [ "$1" = "1" ] || exit 2
        shift
        [ "$1" = "-m" ] && [ "$2" = "mark" ] && [ "$3" = "--mark" ] || exit 2
        mark="$4"
        shift 4
        owner=""
        if [ "$1" = "-m" ] && [ "$2" = "comment" ] && [ "$3" = "--comment" ]; then
            owner="$4"
        fi
        printf '%s|%s|%s|%s\n' "$table" "$chain" "$mark" "$owner" >> "$STATE"
        exit 0
        ;;
    -C)
        [ "$1" = "-m" ] && [ "$2" = "mark" ] && [ "$3" = "--mark" ] || exit 1
        mark="$4"
        owner="$8"
        grep -Fqx "$table|$chain|$mark|$owner" "$STATE"
        ;;
    -D)
        [ "$1" = "-m" ] && [ "$2" = "mark" ] && [ "$3" = "--mark" ] || exit 1
        mark="$4"
        owner="$8"
        grep -Fvx "$table|$chain|$mark|$owner" "$STATE" > "$STATE.tmp" || true
        mv "$STATE.tmp" "$STATE"
        ;;
    *) exit 2 ;;
esac
MOCK
chmod 0755 "$TMP/bin/iptables"

run_guard() {
    PATH="$TMP/bin:/usr/bin:/bin" sh "$GUARD" "$1"
}

: > "$IPTABLES_TEST_STATE"
run_guard once
run_guard once
[ "$(grep -c '^mangle|PSW_OUTPUT|' "$IPTABLES_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^nat|PSW_OUTPUT|' "$IPTABLES_TEST_STATE")" -eq 1 ]
grep -q '^mangle|PSW_OUTPUT|0x4f52/0xffffffff|openrung-passwall-guard$' "$IPTABLES_TEST_STATE"
grep -q '^nat|PSW_OUTPUT|0x4f52/0xffffffff|openrung-passwall-guard$' "$IPTABLES_TEST_STATE"

run_guard cleanup
[ ! -s "$IPTABLES_TEST_STATE" ]

# A pre-existing manually managed mark bypass must not be duplicated or removed.
printf '%s\n' 'mangle|PSW_OUTPUT|0x00004f52|manual-rule' > "$IPTABLES_TEST_STATE"
run_guard once
[ "$(grep -c '^mangle|PSW_OUTPUT|' "$IPTABLES_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^nat|PSW_OUTPUT|' "$IPTABLES_TEST_STATE")" -eq 1 ]
run_guard cleanup
grep -Fqx 'mangle|PSW_OUTPUT|0x00004f52|manual-rule' "$IPTABLES_TEST_STATE"
! grep -q '^nat|PSW_OUTPUT|' "$IPTABLES_TEST_STATE"

echo "PASS: legacy iptables idempotency, manual-rule preservation, and owned-rule cleanup"
