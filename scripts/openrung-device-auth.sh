#!/bin/sh
# OpenRung one-time, device-key-bound GitHub authorization client.
set -eu
REPO="mengxianbo/openwrt-openrung"
API="https://api.github.com/repos/$REPO"
DEVICE_DIR="/etc/openrung"
KEY="$DEVICE_DIR/device-auth-ed25519.pem"
TMP="/tmp/openrung-auth.$$"
umask 077
mkdir -p "$TMP" "$DEVICE_DIR"
chmod 700 "$DEVICE_DIR"
trap 'rm -rf "$TMP"; unset TOKEN 2>/dev/null || true' EXIT HUP INT TERM

say(){ printf '%s\n' "[OpenRung 授权] $*"; }
die(){ printf '%s\n' "[OpenRung 授权] 错误：$*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "私有仓库授权需要 curl；为避免令牌暴露，不使用会把令牌放入进程参数的 wget/uclient-fetch。"
command -v openssl >/dev/null 2>&1 || die "缺少 openssl（需支持 Ed25519）；请先安装 openssl-util。"
command -v jsonfilter >/dev/null 2>&1 || die "缺少 OpenWrt jsonfilter。"
command -v sha256sum >/dev/null 2>&1 || die "缺少 sha256sum。"
command -v base64 >/dev/null 2>&1 || die "缺少 base64。"

TOKEN="$(cat)"
[ -n "$TOKEN" ] || die "没有收到 GitHub 辅助账号令牌。"

api_get(){
  url="$1"; out="$2"
  printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$TOKEN" |
    curl --config - -fsS --connect-timeout 15 --retry 2 "$url" -o "$out" ||
    die "GitHub API 请求失败：$url"
}
api_post(){
  url="$1"; data="$2"; out="$3"
  printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\nheader = "Content-Type: application/json"\n' "$TOKEN" |
    curl --config - -fsS --connect-timeout 15 --retry 1 -X POST --data-binary "$data" "$url" -o "$out" ||
    die "GitHub API 写入失败：$url"
}

if [ ! -s "$KEY" ]; then
  say "首次使用：生成本设备专属 Ed25519 密钥。"
  openssl genpkey -algorithm ED25519 -out "$KEY" || die "无法生成设备密钥。"
  chmod 600 "$KEY"
fi
openssl pkey -in "$KEY" -noout >/dev/null 2>&1 || die "设备私钥无法读取。"
openssl pkey -in "$KEY" -pubout -outform DER -out "$TMP/device-public.der" || die "无法导出设备公钥。"
PUB_B64="$(base64 < "$TMP/device-public.der" | tr -d '\r\n')"
FINGERPRINT="$(sha256sum "$TMP/device-public.der" | awk '{print $1}')"
[ -n "$PUB_B64" ] && [ "${#FINGERPRINT}" -eq 64 ] || die "设备公钥指纹生成失败。"

UUID="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || true)"
case "$UUID" in ????????-????-????-????-????????????) ;; *) UUID="$(date +%s)-$$-$(dd if=/dev/urandom bs=8 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')" ;; esac
NONCE="$(dd if=/dev/urandom bs=32 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')"
[ "${#NONCE}" -eq 64 ] || die "无法生成随机授权 nonce。"

BODY="OPENRUNG-AUTH-V1
request_id=$UUID
nonce=$NONCE
device_fingerprint=$FINGERPRINT
device_public_key=$PUB_B64"
BODY_ESCAPED="$(printf '%s' "$BODY" | sed ':a;N;$!ba;s/\n/\\n/g')"
JSON="{\"title\":\"OpenRung device authorization: $UUID\",\"body\":\"$BODY_ESCAPED\"}"
api_post "$API/issues" "$JSON" "$TMP/issue.json"
ISSUE_NO="$(jsonfilter -i "$TMP/issue.json" -e '@.number' 2>/dev/null || true)"
ISSUE_URL="$(jsonfilter -i "$TMP/issue.json" -e '@.html_url' 2>/dev/null || true)"
case "$ISSUE_NO" in ''|*[!0-9]*) die "GitHub 未返回有效授权请求编号。响应：$(cat "$TMP/issue.json")";; esac
say "授权请求已创建：$ISSUE_URL"
say "请在 GitHub 手机客户端打开该请求，由主账号评论 APPROVE 或 REJECT。"
say "等待期间安装器不会下载或安装任何 OpenRung 软件包。"

get_comment_field(){
  file="$1"; index="$2"; field="$3"
  jsonfilter -i "$file" -e "@[$index].$field" 2>/dev/null || true
}
find_receipt(){
  wanted="$1"
  api_get "$API/issues/$ISSUE_NO/comments?per_page=100" "$TMP/comments.json"
  i=0
  while [ "$i" -lt 100 ]; do
    author="$(get_comment_field "$TMP/comments.json" "$i" user.id)"
    [ -n "$author" ] || break
    body="$(get_comment_field "$TMP/comments.json" "$i" body)"
    if [ "$author" = "41898282" ] &&
       printf '%s\n' "$body" | grep -Fqx 'OPENRUNG-AUTH-RECEIPT-V1' &&
       printf '%s\n' "$body" | grep -Fqx "request_id=$UUID" &&
       printf '%s\n' "$body" | grep -Fqx "nonce=$NONCE" &&
       printf '%s\n' "$body" | grep -Fqx "device_fingerprint=$FINGERPRINT" &&
       printf '%s\n' "$body" | grep -Fqx "status=$wanted"; then
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

COUNT=0
while [ "$COUNT" -lt 120 ]; do
  if find_receipt REJECTED; then die "主账号已拒绝本次安装授权。"; fi
  if find_receipt APPROVED; then break; fi
  sleep 5
  COUNT=$((COUNT + 1))
done
[ "$COUNT" -lt 120 ] || die "等待授权超过 10 分钟，默认禁止安装。"

CHALLENGE="$TMP/consume-challenge"
printf 'OPENRUNG-AUTH-CONSUME-V1\nrequest_id=%s\nnonce=%s\ndevice_fingerprint=%s\n' "$UUID" "$NONCE" "$FINGERPRINT" > "$CHALLENGE"
openssl pkeyutl -sign -inkey "$KEY" -rawin -in "$CHALLENGE" -out "$TMP/signature.bin" ||
  die "无法使用本设备私钥签署一次性消费挑战。"
SIGNATURE="$(base64 < "$TMP/signature.bin" | tr -d '\r\n')"
[ -n "$SIGNATURE" ] || die "生成设备签名失败。"
COMMENT="CONSUME $NONCE $SIGNATURE"
COMMENT_JSON="{\"body\":\"$COMMENT\"}"
api_post "$API/issues/$ISSUE_NO/comments" "$COMMENT_JSON" "$TMP/consume.json"

COUNT=0
while [ "$COUNT" -lt 24 ]; do
  if find_receipt CONSUMED; then
    say "设备绑定和一次性授权消费均已由 GitHub Actions 确认。"
    unset TOKEN
    exit 0
  fi
  sleep 5
  COUNT=$((COUNT + 1))
done
die "未收到一次性消费回执；拒绝继续安装。"
