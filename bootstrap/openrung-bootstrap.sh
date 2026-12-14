#!/bin/sh
# OpenRung public bootstrap: GitHub App Device Flow -> fetch private installer.
# This file contains no App secret, private key, package, or installation logic.
set -eu
umask 077
REPO="mengxianbo/openwrt-openrung"
REPOSITORY_ID="1466166265"
APP_CLIENT_ID="REPLACE_WITH_GITHUB_APP_CLIENT_ID"
REF="${OPENRUNG_REF:-main}"
API="https://api.github.com/repos/$REPO"
TMP="/tmp/openrung-bootstrap.$$"
INSTALLER="$TMP/install.sh"
AUTH_HELPER="/tmp/openrung-device-auth.sh"
TOKEN=""
mkdir -p "$TMP"
chmod 700 "$TMP"
cleanup(){ rm -rf "$TMP"; rm -f "$AUTH_HELPER"; unset TOKEN DEVICE_CODE 2>/dev/null || true; }
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
say(){ printf '%s\n' "[OpenRung Bootstrap] $*"; }
die(){ printf '%s\n' "[OpenRung Bootstrap] 错误：$*" >&2; exit 1; }
for c in curl jsonfilter base64; do command -v "$c" >/dev/null 2>&1 || die "缺少依赖：$c"; done
[ "$(id -u)" = 0 ] || die "请使用 root 用户运行。"
case "$REPOSITORY_ID:$APP_CLIENT_ID" in *REPLACE_*) die "GitHub App 尚未配置；请等待正式启用通知。";; esac
case "$REF" in *[!A-Za-z0-9._/-]*|'') die "无效的仓库 ref。";; esac

say "正在向 GitHub 申请设备授权码……"
curl -fsS --connect-timeout 15 -X POST \
  -H 'Accept: application/json' \
  --data-urlencode "client_id=$APP_CLIENT_ID" \
  https://github.com/login/device/code -o "$TMP/device.json" ||
  die "无法申请 GitHub Device Flow 授权码。"
DEVICE_CODE="$(jsonfilter -i "$TMP/device.json" -e '@.device_code' 2>/dev/null || true)"
USER_CODE="$(jsonfilter -i "$TMP/device.json" -e '@.user_code' 2>/dev/null || true)"
VERIFY_URL="$(jsonfilter -i "$TMP/device.json" -e '@.verification_uri' 2>/dev/null || true)"
INTERVAL="$(jsonfilter -i "$TMP/device.json" -e '@.interval' 2>/dev/null || echo 5)"
EXPIRES="$(jsonfilter -i "$TMP/device.json" -e '@.expires_in' 2>/dev/null || echo 900)"
[ -n "$DEVICE_CODE" ] && [ -n "$USER_CODE" ] && [ -n "$VERIFY_URL" ] || die "GitHub 未返回完整设备授权信息。"
case "$INTERVAL:$EXPIRES" in *[!0-9:]*|:*) die "GitHub 返回的轮询参数无效。";; esac
say "请在手机或电脑打开：$VERIFY_URL"
say "使用 GitHub 账号 jianxianapp 登录并输入验证码：$USER_CODE"
say "验证码有效期约 15 分钟；不要把验证码发给任何人。"

ELAPSED=0
while [ "$ELAPSED" -lt "$EXPIRES" ]; do
  sleep "$INTERVAL"
  ELAPSED=$((ELAPSED + INTERVAL))
  printf 'url = "https://github.com/login/oauth/access_token"\nrequest = "POST"\nheader = "Accept: application/json"\ndata-urlencode = "client_id=%s"\ndata-urlencode = "device_code=%s"\ndata-urlencode = "grant_type=urn:ietf:params:oauth:grant-type:device_code"\ndata-urlencode = "repository_id=%s"\n' "$APP_CLIENT_ID" "$DEVICE_CODE" "$REPOSITORY_ID" |
    curl --config - -sS --connect-timeout 15 -o "$TMP/token.json" ||
    die "GitHub Device Flow 轮询失败。"
  TOKEN="$(jsonfilter -i "$TMP/token.json" -e '@.access_token' 2>/dev/null || true)"
  [ -n "$TOKEN" ] && break
  ERR="$(jsonfilter -i "$TMP/token.json" -e '@.error' 2>/dev/null || true)"
  case "$ERR" in
    authorization_pending) ;;
    slow_down)
      INTERVAL="$(jsonfilter -i "$TMP/token.json" -e '@.interval' 2>/dev/null || echo $((INTERVAL + 5)))"
      ;;
    access_denied) die "用户拒绝了 GitHub App 授权。";;
    expired_token|token_expired) die "设备验证码已过期，请重新运行 Bootstrap。";;
    *) die "GitHub Device Flow 返回异常：${ERR:-未知错误}";;
  esac
done
[ -n "$TOKEN" ] || die "等待 GitHub 授权超时。"

# Enforce the dedicated helper account; never accept the repository owner here.
printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\n' "$TOKEN" |
  curl --config - -fsS https://api.github.com/user -o "$TMP/user.json" ||
  die "无法验证 GitHub 登录身份。"
USER_ID="$(jsonfilter -i "$TMP/user.json" -e '@.id' 2>/dev/null || true)"
[ "$USER_ID" = "180074037" ] || die "登录账号不是授权辅助账号 jianxianapp，拒绝继续。"

# Verify the token can see exactly the intended private repository before fetching code.
printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\n' "$TOKEN" |
  curl --config - -fsS "$API" -o "$TMP/repo.json" ||
  die "当前 GitHub App 授权无法访问 OpenRung 私有仓库。"
FETCH_URL="$API/contents/install.sh?ref=$REF"
printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github.raw+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$TOKEN" |
  curl --config - -fsS -L "$FETCH_URL" -o "$INSTALLER" ||
  die "无法下载私有安装器。"
FETCH_URL="$API/contents/scripts/openrung-device-auth.sh?ref=$REF"
printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github.raw+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$TOKEN" |
  curl --config - -fsS -L "$FETCH_URL" -o "$AUTH_HELPER" ||
  die "无法下载私有授权客户端。"
[ -s "$INSTALLER" ] && [ -s "$AUTH_HELPER" ] || die "私有安装文件为空。"
chmod 700 "$INSTALLER" "$AUTH_HELPER"
say "GitHub 身份和私有仓库读取权限已验证，启动私有安装器。"
# Token is passed only over stdin; it is never placed in argv or persisted.
printf '%s' "$TOKEN" | sh "$INSTALLER"
