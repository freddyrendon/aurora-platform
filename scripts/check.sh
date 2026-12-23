#!/usr/bin/env bash
# Checks a running Aurora from the outside, the way a visitor and an admin would.
#   scripts/check.sh <address> <namespace> [kept image path]
# It deletes its test post afterwards. With KEEP=1 it leaves the post and prints
# the image's path, so a later run can confirm that image survived.
set -euo pipefail
url=${1:?usage: scripts/check.sh <address> <namespace> [kept image path]}
ns=${2:?namespace}
kept=${3:-}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ok() { echo "ok    $1" >&2; }
fail() { echo "FAIL  $1" >&2; exit 1; }
get() { curl -sS -m 10 -b "$work/c" -c "$work/c" "$@"; }

for _ in $(seq 30); do
  [ "$(get -o /dev/null -w '%{http_code}' "$url/readyz" 2>/dev/null)" = 200 ] && break
  sleep 1
done
[ "$(get "$url/readyz")" = '{"status":"ready"}' ] || fail "not ready"
ok "ready"
get "$url/" | grep -q '<title>Aurora</title>' || fail "home page"
ok "home page"
[ "$(get "$url/api/splash/" | grep -o '"header"' | wc -l | tr -d ' ')" -ge 1 ] || fail "home page text"
ok "home page text"

password=$(kubectl -n "$ns" get secret aurora -o jsonpath='{.data.admin-password}' | base64 -d)
get -o /dev/null "$url/api/auth/"
# The password goes in through a file, so it never shows up in a process list
printf 'username=owner&password=%s' "$password" |
  get --data @- "$url/api/auth/login" | grep -q '"username":"owner"' || fail "admin login"
ok "admin login"

if [ -n "$kept" ]; then
  [ "$(get -o /dev/null -w '%{http_code}' "$url$kept")" = 200 ] || fail "earlier image $kept is gone"
  ok "earlier image is still there"
fi

base64 -d >"$work/dot.png" <<<'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='
topic=$(get "$url/api/topics/" | sed -n 's/.*"id": *\([0-9]*\).*/\1/p' | head -1)
saved=$(get -F title="Platform check" -F body="Uploaded by scripts/check.sh" -F topic_id="$topic" \
  -F "thumbnail=@$work/dot.png;type=image/png" "$url/api/blogs/create")
path=$(grep -o '/media/[a-z0-9.]*' <<<"$saved" | head -1)
[ -n "$path" ] || fail "upload: $saved"
get -o "$work/back.png" "$url$path"
cmp -s "$work/dot.png" "$work/back.png" || fail "image came back different"
ok "image upload"
if [ -n "${KEEP:-}" ]; then
  echo "$path"
  exit 0
fi
id=$(grep -o '"id": *[0-9]*' <<<"$saved" | head -1 | tr -dc 0-9)
get -X DELETE "$url/api/blogs/$id/delete" | grep -q "blog id: $id was deleted" || fail "clean up post $id"
[ "$(get -o /dev/null -w '%{http_code}' "$url$path")" = 404 ] || fail "deleted image still there"
ok "clean up"
