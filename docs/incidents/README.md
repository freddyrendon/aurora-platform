# Three failures, on purpose

`scripts/drill.sh` breaks the running platform and times what happens. These
results are from
[a run on GitHub](https://github.com/freddyrendon/aurora-platform/actions/runs/51236375152)
on 2026-12-22, with a steady stream of requests. Argo CD's automatic repair was
paused, or it would have fixed the first one before anyone could look.

| | Visitors noticed? | Alert | Recovered |
|---|---|---|---|
| 1. Database down | Yes | After 72 s | By itself, 4 s after the database started |
| 2. Version that does not exist | No | None, correctly | Undo, right away |
| 3. Too little memory | No | None, correctly | Limit put back, right away |

![Dashboard](dashboard.png)

## 1. The database stops

**What broke:** Postgres was scaled to zero.

**What it looked like:** for about 13 seconds, pages that need data returned 500
while the readiness check caught up. Then both copies were marked not ready and
Traefik answered 503. Both peaks are on the dashboard. Neither copy restarted.

**How to find it:** the alert says no copy is ready. `kubectl -n aurora get pods`
shows Aurora at `0/1` with no restarts, and no `postgres-0`. `/readyz` gives
the reason `database`.

**Fix:** start the database. Aurora recovered without being touched.

**Lesson:** liveness must not check the database. If it did, Kubernetes would have
kept restarting two healthy copies on top of the real problem.

## 2. A version that does not exist

**What broke:** Aurora was pointed at an image tag that was never built.

**What it looked like:** one new pod in `ErrImagePull` and two old ones still at
`1/1`. The site kept answering 200.

**How to find it:** `kubectl -n aurora get events --field-selector reason=Failed`
names the image it could not pull. In Argo CD the app stays "Progressing".

**Fix:** go back to the previous version. With Argo CD, that means reverting the
commit and setting `hold: true`.

**Lesson:** `maxUnavailable: 0` turns a broken release into a non-event. It also makes
it easy to miss, so someone has to look at Argo CD after a deploy.

## 3. Not enough memory

**What broke:** each copy was allowed 90 MB. Aurora uses about 135.

**What it looked like:** the new pod was killed within 4 seconds with `OOMKilled`,
exit code 137. The old copies kept serving.

**How to find it:** `kubectl -n aurora describe pod <name>` and look at "Last State".
The logs do not help, because the process is killed before it can write anything.

**Fix:** put the limit back.

**Lesson:** the dashboard showed zero restarts. The pod lived and died between two
measurements, 15 seconds apart. Dashboards show trends. For something this
quick, ask Kubernetes directly.
