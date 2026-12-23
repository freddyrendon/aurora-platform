#!/usr/bin/env bash
# Breaks the running platform on purpose, in three ways, and records what each
# failure looks like and how long it takes to notice and recover.
#   scripts/drill.sh <folder for the results>
# Needs monitoring. Argo CD is told to stop repairing Aurora until the end.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:?usage: scripts/drill.sh <folder for the results>}
mkdir -p "$out"
url=http://aurora.localhost:8080
k() { kubectl -n aurora "$@"; }

say() { echo "$(date -u +%T)  $*" | tee -a "$out/$drill.txt"; }
show() { { echo; echo "\$ $*"; "$@" 2>&1 | cut -c1-240; echo; } | tee -a "$out/$drill.txt"; }
site() { curl -s -m 8 -o /dev/null -w '%{http_code}' "$url$1" || true; }
ask() { # Prometheus query
  kubectl -n monitoring exec sts/prometheus-monitoring-kube-prometheus-prometheus -c prometheus -- \
    promtool query instant http://localhost:9090 "$1" 2>/dev/null
}
alert() { ask 'ALERTS{alertname="AuroraNotReady"}' | grep -o 'alertstate="[a-z]*"' | cut -d'"' -f2 || true; }
wait_until() { # seconds, what, command
  local limit=$1 what=$2 start=$SECONDS
  shift 2
  until "$@"; do
    [ $((SECONDS - start)) -lt "$limit" ] || { say "GAVE UP after $limit s: $what"; exit 1; }
    sleep 2
  done
  say "$what after $((SECONDS - start)) s"
}
site_is() { [ "$(site "$1")" = "$2" ]; }
alert_is() { [ "$(alert)" = "$1" ]; }
ready_pods() { k get deploy aurora -o jsonpath='{.status.readyReplicas}'; }
all_ready() { [ "$(ready_pods)" = 2 ] && site_is /readyz 200; }
none_ready() { [ -z "$(ready_pods)" ]; }

heal() { kubectl -n argocd patch app aurora --type merge -p "{\"spec\":{\"syncPolicy\":{\"automated\":$1}}}" >/dev/null; }
# The root app would turn repairs straight back on, so it pauses first
root() { kubectl -n argocd patch app root --type merge -p "{\"spec\":{\"syncPolicy\":{\"automated\":$1}}}" >/dev/null; }
restore() { heal '{"prune":true,"selfHeal":true}'; root '{"prune":true,"selfHeal":true}'; }
trap restore EXIT
root null
heal null

drill=1-database-down
say "Everything is healthy. Alert: $(alert || true)(none)"
say "BREAK: stop the database"
k scale statefulset postgres --replicas=0 >/dev/null
wait_until 60 "both copies are not ready" none_ready
show kubectl -n aurora get pods
show kubectl -n aurora logs deploy/aurora --tail=3
wait_until 180 "the alert is firing" alert_is firing
say "visitors get $(site /), and no copy was restarted, because /healthz does not need the database"
show kubectl -n aurora get pods
say "FIX: start the database"
k scale statefulset postgres --replicas=1 >/dev/null
wait_until 120 "both copies are ready again, by themselves" all_ready
wait_until 120 "the alert is gone" alert_is ""
show kubectl -n aurora get pods

drill=2-bad-version
say "BREAK: deploy a version that does not exist"
image=$(k get deploy aurora -o jsonpath='{.spec.template.spec.containers[0].image}')
k set image deploy/aurora aurora="${image%:*}:0000000000000000000000000000000000000000" >/dev/null
stuck() { k get pods | grep -qE 'ErrImagePull|ImagePullBackOff'; }
wait_until 90 "the new copy cannot start" stuck
say "the site answers $(site /) because the old copies were kept"
show kubectl -n aurora get pods
show kubectl -n aurora get events --field-selector reason=Failed --sort-by=.lastTimestamp
say "alert: $(alert)(none), because visitors are not affected"
say "FIX: go back to the previous version"
k rollout undo deploy/aurora >/dev/null
k rollout status deploy/aurora --timeout=90s >/dev/null
wait_until 60 "both copies are ready" all_ready

drill=3-out-of-memory
say "BREAK: allow each copy only 90 MB of memory"
limit=$(k get deploy aurora -o jsonpath='{.spec.template.spec.containers[0].resources}')
k patch deploy aurora --type json -p '[{"op":"replace","path":"/spec/template/spec/containers/0/resources","value":{"requests":{"memory":"90Mi"},"limits":{"memory":"90Mi"}}}]' >/dev/null
killed() { k get pods -l app.kubernetes.io/name=aurora -o json | grep -qE '"reason": "OOMKilled"|"exitCode": 137'; }
wait_until 150 "a copy was killed for using too much memory" killed
say "the site answers $(site /) because the old copies were kept"
show kubectl -n aurora get pods
show kubectl -n aurora get pods -l app.kubernetes.io/name=aurora -o 'custom-columns=POD:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount,LAST:.status.containerStatuses[0].lastState.terminated.reason,CODE:.status.containerStatuses[0].lastState.terminated.exitCode'
say "FIX: put the memory limit back"
k patch deploy aurora --type json -p "[{\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/resources\",\"value\":$limit}]" >/dev/null
k rollout status deploy/aurora --timeout=120s >/dev/null
wait_until 60 "both copies are ready" all_ready
