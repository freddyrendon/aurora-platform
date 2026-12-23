# Kubernetes Learning Path

> **Changed on 2026-12-22:** Freddy asked Claude to finish everything, so Claude
> wrote the files listed here as Freddy's. `docs/explained.md` covers each piece, with
> ways to break it, so it can still be learned afterwards.

**Spec:** `docs/superpowers/specs/2026-12-22-aurora-platform-design.md`, steps 2 to 7.

Freddy writes these files. Claude explains, reviews and gives hints, and writes
only the scripts and CI. Each row is one issue and one PR in
`freddyrendon/aurora-platform`, with one milestone per step. Claude writes a
detailed lesson when each step starts, so it can use what the last one taught.

This starts after Plan 1, except row 2.1, which needs no Aurora image.

| Issue | Freddy builds | Proof it works |
|---|---|---|
| **2.1** | Tools through mise; a kind cluster; a test pod | Freddy can explain pod, Deployment and Service |
| **2.2** | `raw/`: Postgres StatefulSet, Service, volume, Secret | Delete the pod; the data is still there |
| **2.3** | `raw/`: migration Job, seed Job, Aurora Deployment with probes and limits | `/readyz` goes from 503 to 200 without help |
| **2.4** | `raw/`: storage. Claude compares maintained options first | An uploaded image survives a pod restart |
| **2.5** | Traefik and an HTTPRoute | Aurora opens at `aurora.localhost:8080` |
| **3.1** | `chart/`: turn `raw/` into templates and helpers | `helm template` matches the plain YAML |
| **3.2** | `ci`, `preview` and `production` values | All three pass `helm lint` |
| **3.3** | Upgrade and rollback | A bad image tag never takes the site down |
| **3.4** | Platform CI (Claude writes, Freddy explains it back) | A PR installs, checks and upgrades on a new cluster |
| **4.1** | `terraform/`: cluster, Traefik, External Secrets, Argo CD | Destroy, then one command brings it back |
| **4.2** | Generated passwords with External Secrets | No secret in Git, and passwords survive an upgrade |
| **4.3** | Argo CD app for production | A manual change in the cluster is put back |
| **4.4** | Image update workflow with `hold` (Claude writes) | An Aurora merge deploys itself; a rollback stays rolled back |
| **5.1** | Preview environments from labelled PRs | A PR gets its own URL and database |
| **5.2** | Cleanup | Close the PR; its namespace and volumes are gone |
| **6.1** | Prometheus, Grafana, the dashboard and the alert | The alert fires when Aurora is not ready |
| **6.2** | Three staged failures with written notes | Each note says what broke, how it was found, and the fix |
| **7.1** | README with diagram, demo video, resume bullets | Someone else can follow the README |

**Before each merge:** Freddy explains the change without notes and breaks it
once on purpose. If either goes badly, repeat it before moving on.
