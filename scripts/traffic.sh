#!/usr/bin/env bash
# Sends steady requests while a command runs, then reports any that failed.
#   scripts/traffic.sh <address> <command...>
set -uo pipefail
url=${1:?usage: scripts/traffic.sh <address> <command...>}; shift
log=$(mktemp)
stop=$(mktemp -u)
trap 'rm -f "$log" "$stop"' EXIT
for _ in 1 2 3 4; do
  while [ ! -e "$stop" ]; do
    # A page that needs the database
    curl -s -m 5 -o /dev/null -w '%{http_code}\n' "$url/api/splash/" >>"$log"
    sleep 0.05
  done &
done
"$@"
code=$?
sleep 6 # old copies are still shutting down
touch "$stop"
wait
total=$(wc -l <"$log" | tr -d ' ')
bad=$(grep -vc '^200$' "$log")
echo "requests: $total, failed: $bad"
[ "$bad" = 0 ] || sort "$log" | uniq -c
[ "$bad" = 0 ] && exit $code || exit 1
