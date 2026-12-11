#!/usr/bin/env bash
# Test for render-options: settings JSON + systemd credentials -> options.json.
# Usage: render.sh <render-options binary>
set -euo pipefail
render=$1
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

printf '{"mqtt_username":"mova-local","dns":"on"}' > "$t/settings.json"
mkdir "$t/creds"
printf 's3cret\n' > "$t/creds/mqtt_password"
printf 'tok' > "$t/creds/ha_token"

CREDENTIALS_DIRECTORY=$t/creds "$render" "$t/settings.json" "$t/out.json" mqtt_password ha_token
[ "$(jq -r .mqtt_password "$t/out.json")" = s3cret ] || fail "trailing newline not dropped"
[ "$(jq -r .ha_token "$t/out.json")" = tok ] || fail "ha_token"
[ "$(jq -r .dns "$t/out.json")" = on ] || fail "settings not kept"
[ "$(jq -r .mqtt_username "$t/out.json")" = mova-local ] || fail "settings not kept"
mode=$(stat -c %a "$t/out.json" 2>/dev/null || stat -f %Lp "$t/out.json")
[ "$mode" = 600 ] || fail "mode $mode"

rm "$t/creds/ha_token"
if CREDENTIALS_DIRECTORY=$t/creds "$render" "$t/settings.json" "$t/out2.json" mqtt_password ha_token 2>/dev/null; then
  fail "missing credential accepted"
fi
[ ! -e "$t/out2.json" ] || fail "output written despite a missing credential"

: > "$t/creds/ha_token"
if CREDENTIALS_DIRECTORY=$t/creds "$render" "$t/settings.json" "$t/out3.json" mqtt_password ha_token 2>/dev/null; then
  fail "empty credential accepted"
fi
[ ! -e "$t/out3.json" ] || fail "output written despite an empty credential"
printf '\n' > "$t/creds/ha_token"
if CREDENTIALS_DIRECTORY=$t/creds "$render" "$t/settings.json" "$t/out4.json" mqtt_password ha_token 2>/dev/null; then
  fail "newline-only credential accepted"
fi
[ ! -e "$t/out4.json" ] || fail "output written despite a newline-only credential"
echo "render: ok"
