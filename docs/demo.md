# A three-minute demo

Before recording: `scripts/up.sh`, wait until <http://aurora.localhost:8080>
opens, and label one open Aurora PR `preview`. Its image must be available: public,
or loaded with `scripts/load-image.sh <the PR's latest SHA>`.

| Time | Show | Say |
|---|---|---|
| 0:00 | The site | "Our hackathon team used to deploy this over SSH. Every deploy took the site down." |
| 0:20 | Argo CD, `scripts/argocd.sh` | "The cluster always matches Git." |
| 0:40 | `kubectl -n aurora scale deploy aurora --replicas=5`, then `kubectl -n aurora get deploy -w` | "I change it by hand, and it is put back in about a second." |
| 1:00 | The preview's address next to the main site | "Every labelled pull request gets its own copy and database." |
| 1:25 | `scripts/traffic.sh http://aurora.localhost:8080 kubectl -n aurora rollout restart deploy/aurora` | "I replace every copy while visitors keep coming. No failed requests." |
| 1:55 | `kubectl -n aurora delete pod postgres-0`, then the site | "I kill the database. It returns with its data, and Aurora recovers by itself." |
| 2:25 | The Full platform run on GitHub | "This builds everything from nothing and breaks it in three ways." |
| 2:45 | The table in the README | "Here is what changed since 2023." |

Record with Cmd+Shift+5. Do not show the terminal while
`scripts/admin-password.sh` or `scripts/argocd.sh` is printing a password.
