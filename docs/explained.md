# How it works, piece by piece

One section per issue: what it is, why it is there, how to break it, and a
question an interviewer could ask. The best way to use this is to cover the
answer, say it out loud, then run the "break it" commands.

Run `mise install` once, then `mise exec -- bash` (or activate mise) so the
tools and the cluster settings are found.

## 1. A cluster and a first pod

`kind create cluster --config kind.yaml` starts Kubernetes inside one Docker
container. `kubectl apply -f raw/00-hello.yaml` runs a small web page on it.

- **Pod:** one running copy of a container. Disposable.
- **Deployment:** "keep 2 copies running". It replaces pods that die.
- **Service:** one fixed name and address in front of pods that come and go. It
  finds them by label.

**Break it:** `kubectl delete pod -l app=hello`, then `kubectl get pods`. Two new
pods with new names are already there. Then change the Service's selector to
`app: nope` and apply it: `kubectl get endpointslices` shows no addresses, and
requests to it fail even though both pods are fine.

**Question:** Why not send traffic straight to a pod?
*Its address changes every time it is replaced. The Service's does not.*

## 2. Postgres that keeps its data

`raw/10-postgres.yaml`, with passwords made by `scripts/raw-secrets.sh`.

- **StatefulSet:** like a Deployment, but the pod keeps its name (`postgres-0`)
  and its own disk when it is replaced.
- **PersistentVolumeClaim:** a request for a disk that outlives the pod.
- **Secret:** a value kept out of the YAML. It is only base64, not encrypted, so
  it must never be committed.

**Break it:** `kubectl delete pod postgres-0`. The pod returns and the data is
there. Then `kubectl delete statefulset postgres` and apply it again: still
there, because deleting a StatefulSet does not delete its disk.

**Question:** What happens if you change `postgres-password` in the Secret later?
*Nothing good. The password is only used to create the database, so Aurora gets
the new one while Postgres still expects the old one.*

## 3. Aurora itself

`raw/30-aurora.yaml`: a Job that prepares the database, and two copies of Aurora.

- **Job:** runs to completion once. This one waits for Postgres, updates the
  tables, then adds starter content. Init containers run in order, so one Job
  does all three and nothing can run early.
- **Three health checks.** *Startup* gives it time to boot. *Liveness* failing
  restarts the copy. *Readiness* failing only stops visitors being sent to it.
- **Requests** reserve memory when choosing a machine. **Limits** are the most a
  container may use before it is killed.
- **preStop sleep:** traffic takes a moment to stop arriving, so a copy keeps
  serving for 5 seconds before it shuts down.

**Break it:** `kubectl scale statefulset postgres --replicas=0`. Both copies go
`0/1` but do not restart. Scale back to 1 and they recover by themselves.

**Question:** Why does liveness not check the database?
*Then a database outage would restart every healthy copy of Aurora, over and
over, and make recovery slower.*

## 4. Storage for uploaded images

`raw/20-storage.yaml` runs [Versity S3 Gateway](https://github.com/versity/versitygw),
which speaks the same language as Amazon S3 but keeps files on a local disk.

| Option | Why or why not |
|---|---|
| **Versity S3 Gateway (picked)** | Small, one process, Apache licence, actively released. A bucket is a plain folder, so it is easy to look inside. |
| MinIO | The usual answer, but its open-source repo is archived. |
| Garage | Good, but needs a cluster layout and keys set up through its own commands. |
| SeaweedFS | Good, but built for far bigger jobs, with several processes. |
| RustFS | Promising and very new. |

- **Recreate:** stop the old copy before starting the new one, because two must
  not use the same disk. The cost is a few seconds without images.

**Break it:** `kubectl scale deployment storage --replicas=0`, then upload an
image as the admin. Aurora says the image could not be saved, and the rest of
the site keeps working.

**Question:** Why run an S3 server instead of saving files inside the Aurora pod?
*A pod's files vanish with it, and two copies would each have different ones.*

## 5. A real address

```
helm repo add traefik https://traefik.github.io/charts
kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.1/standard-install.yaml
helm upgrade --install traefik traefik/traefik --version 43.3.1 -n traefik --create-namespace -f platform/traefik.yaml
kubectl apply -f raw/40-route.yaml
```

The path of a request: browser, `localhost:8080`, port 30080 on the kind node,
Traefik, the `aurora` Service, one ready pod.

- **Gateway:** "there is a front door on this port". Owned by whoever runs the
  platform.
- **HTTPRoute:** "requests for this hostname go to this Service". Owned by the app.

**Break it:** change the hostname in `raw/40-route.yaml` and apply it. The old
address returns 404, which comes from Traefik, not Aurora. A 503 would mean the
route matched but no pod was ready.

**Question:** Why the Gateway API and not Ingress?
*It is the newer standard. It splits platform and app responsibilities, and
does without the vendor-specific annotations Ingress needed for most features.*

## 6. From plain YAML to a Helm chart

`chart/` holds the same objects as `raw/`, with the parts that differ between
environments pulled out into values. `raw/` stays as the version to learn from.

- **Template:** YAML with blanks. **Values:** what fills them in. **Release:** one
  install of the chart, with a history.
- **`_helpers.tpl`:** pieces used in several places, so the image name or the
  security settings are written once.
- **The release Job's name includes a hash of its contents.** Kubernetes does not
  allow changing a Job, so a new version needs a new name. Same contents, same
  name, and it does not run again.

**Break it:** `helm template aurora chart` with no values. It stops with
`image.tag is required` instead of deploying something half empty.

**Question:** Why is the migration a normal Job and not a Helm hook?
*Before-install hooks run before the rest of the chart exists, so there would be
no database to migrate. After-install hooks can wait for Aurora to be ready,
and Aurora is not ready until it is migrated.*

## 7. One chart, three environments

`chart/values.yaml` has the defaults. `chart/values/` has only what each
environment changes: `production` (two copies), `ci` (small disks) and `preview`
(one copy, less memory). `scripts/lint.sh` checks all three.

**Break it:** put `replica: 3` in a values file. Helm says nothing, because it
ignores names it does not know, and you still get two copies. Reading the output of
`helm template` is the habit that catches this.

**Question:** `helm lint` passes. Is the chart right?
*Not necessarily. Lint checks that it renders. `kubeconform` checks the result
against the Kubernetes schemas. Only installing it proves it works.*

## 8. Upgrades and rollbacks nobody notices

```
scripts/traffic.sh http://aurora.localhost:8080 \
  helm upgrade aurora chart -n aurora -f chart/values/production.yaml \
  --set image.tag=<sha> --wait --rollback-on-failure --timeout 100s
```

`scripts/traffic.sh` sends steady requests while a command runs and counts
failures. Measured on 2026-12-22:

| What was done | Requests | Failed |
|---|---|---|
| Upgrade to a new version | 684 | 0 |
| Upgrade to an image that does not exist, then automatic rollback | 1781 | 0 |
| Rollback to the first version | 673 | 0 |

Three settings do this together: `maxUnavailable: 0` (start the new copy first),
the readiness check (send it visitors only when it works), and the 5-second
`preStop` (let the old copy finish).

**Break it:** remove the `preStop` block and repeat an upgrade. A few requests may
fail, because the old copy stops before traffic does. Try it a few times.

**Question:** Does `helm rollback` undo a migration?
*No. It restores the old Kubernetes objects, not the data. That is why Aurora's
migrations only add things and why older versions accept a newer database.*

## 9. CI that installs the real thing

`.github/workflows/ci.yml` runs on every PR. One job lints. The other creates a
new cluster, installs what is on `main`, uploads an image, upgrades to the PR's
version under traffic, and checks that the image and the admin login survived.

- Starting from `main` matters. A fresh install can work while the upgrade
  everyone will actually do is broken.
- On failure it prints pods, events and logs, because the cluster is gone
  afterwards.

**Break it:** in a branch, change a label inside `aurora.selector` in
`chart/templates/_helpers.tpl`. Lint passes and a new install would work, but the
upgrade fails with `field is immutable`.

**Question:** What does this not test?
*Argo CD, External Secrets, the real disks, and the Mac's arm64 images. GitHub's
machines are amd64.*

## 10. One command for the whole platform

`scripts/up.sh` runs Terraform, which creates the kind cluster and installs
Traefik, External Secrets and Argo CD. `scripts/down.sh` deletes it all, data
included.

- **State** (`terraform.tfstate`) is Terraform's record of what it created. It
  holds the cluster's keys, so it is ignored by Git. On a team it would live in
  shared, locked storage.
- **Plan:** compares the files, the state and reality, and shows what would change.
- Terraform stops at Argo CD on purpose. Two tools managing the same object
  undo each other's changes.
- Versions live in `platform/versions.json`, so CI and Terraform use the same ones.

**Break it:** `helm uninstall traefik -n traefik`, then `terraform -chdir=terraform plan`.
It notices and offers to add it back.

**Question:** Why not install Aurora with Terraform too?
*Terraform changes things only when someone runs it. Argo CD keeps watching, so
a merge deploys itself and manual changes are put back.*

## 11. Passwords nobody ever types

`chart/templates/secrets.yaml` asks External Secrets for five random passwords,
once per namespace. Git holds the instructions, never the values. Read the admin
one with `scripts/admin-password.sh`.

- **`refreshPolicy: CreatedOnce`** is the important line. The default makes new
  passwords every hour, and Postgres would keep the old one.
- With a cloud account, the same tool would copy secrets from AWS Secrets Manager
  or Vault, and the rest of the chart would not change.

**Break it, on a preview, not the main copy:** delete the `aurora` Secret. A new
one appears with new passwords, and restarted copies of Aurora cannot log in to
the database. The fix is to set the new password inside Postgres with
`ALTER ROLE`.

**Question:** Why not commit an encrypted secret instead?
*That works too (Sealed Secrets, SOPS), but someone has to create and rotate it.
Here nothing needs to be known by a person.*

## 12. Argo CD keeps the cluster equal to Git

`argocd/apps/production.yaml` says: the chart in this repo, with the production
values, belongs in the `aurora` namespace. Terraform creates one "root" app that
installs whatever is in `argocd/apps/`. `scripts/argocd.sh` opens its web page.

- **Sync:** apply what Git says. **Self-heal:** undo manual changes. **Prune:**
  remove what was removed from Git.
- Argo CD renders the chart itself, so `helm list` shows nothing. The history is
  the Git history, and undoing a release is `git revert`.
- The AppProject limits what the Aurora apps can touch: this repo, and only
  Aurora's namespaces.

**Break it:** `kubectl -n aurora scale deployment aurora --replicas=5`. Within
seconds it is back to 2.

**Question:** Someone fixes production by hand at 2 a.m. What happens?
*It is undone within seconds. In an emergency, turn off automated sync first, and
put the real fix in Git.*

## 13. New versions deploy themselves

`.github/workflows/update-image.yml` runs every 15 minutes. It finds the newest
Aurora `main` commit whose own CI passed, runs this repo's upgrade test on it, and
only then writes its SHA into `chart/values/production.yaml`. Argo CD deploys it.

- It **pulls**. The team's repo holds no key to this one, unlike the 2023 setup,
  where GitHub held an SSH key to the server.
- Images are tagged by commit, never `latest`, so Git always says exactly what is
  running.
- **To roll back:** put the older tag back and set `hold: true` in the same commit.
  Without the hold, the next run would bring the bad version straight back.

**Break it:** set `hold: true`, run the workflow by hand
(`gh workflow run update-image.yml`), and read its summary.

**Question:** What stops a bad version reaching production?
*Aurora's own tests, then an install and upgrade here, then the readiness check.
If all three miss it, a one-line revert.*

## 14. A private copy of the site for every PR

`argocd/apps/previews.yaml` is an ApplicationSet: a template plus a list. The
list is "open Aurora PRs with the `preview` label", checked every two minutes.
PR 56 becomes `http://pr-56.aurora.localhost:8080`, with its own database,
storage and passwords.

- The label does two jobs: Aurora's CI publishes an image for that commit, and
  Argo CD deploys it.
- PRs from forks never get an image, so a stranger's code cannot run here.
- Keep to two at once. Each uses about 300 MB.

**Break it:** push another commit to the PR. The preview moves to the new image,
and the database keeps its data.

**Question:** How do previews stay out of production's way?
*Separate namespaces and passwords, and memory limits. They still share one
machine, and nothing here blocks network traffic between namespaces. A
NetworkPolicy would be the next step.*

## 15. Nothing left behind

Closing the PR deletes the app. Its finalizer deletes everything the app created,
including the namespace, and that takes the database volume with it.

- Without the finalizer, the app would vanish and its pods would keep running.
- The volume of a StatefulSet is normally kept on purpose. Deleting the
  namespace is what removes it.
- Production does not manage its namespace, so this cannot happen there.

**Break it:** remove the `preview` label and watch with
`kubectl get ns,pv -w`.

**Question:** Why is it dangerous to turn on `manageNamespace` in production?
*Deleting the app, even by mistake, would delete the database.*

## 16. Seeing trouble before visitors tell you

`scripts/up.sh -var monitoring=true` adds Prometheus (collects numbers every 15
seconds), Grafana (draws them) and one alert.

- Request counts and times come from Traefik, so Aurora needed no changes.
- **The alert is about visitors, not machines:** no copy of Aurora has been ready
  for a minute. High memory alone is not a reason to wake anyone.
- `or vector(0)` in the alert matters. If Aurora is deleted, its numbers disappear,
  and an alert comparing nothing with 1 would stay silent.
- Alertmanager, which sends alerts to people, is off. You see the alert in Prometheus.

**It broke for real.** On a Mac with 8 GB for Docker and other projects running,
turning this on used up all the memory, and every container on the machine crawled.
The answer was a hard cap on the cluster (`scripts/memory.sh`), monitoring off by
default, and testing it on GitHub's larger machines.

**Question:** What would you alert on for a real site?
*What users feel: errors, slowness, being down. Causes like CPU belong on the
dashboard, for after the alert.*

## 17. Breaking it on purpose

`scripts/drill.sh` causes three failures and times them.
[The write-ups](incidents/README.md) say what each looked like and how to find it.

**Question:** A pod is not working. Where do you start?
*`kubectl get pods` for its state. `ErrImagePull`: read the events. `CrashLoopBackOff`:
`kubectl logs --previous`. `Pending`: `kubectl describe` says what it is waiting for.
`Running` but `0/1`: the readiness check is failing, so ask it why.*

## 18. Showing it

The [README](../README.md) is for a stranger, the [demo script](demo.md) is for a
recording, and `scripts/share.sh` gives Aurora a temporary public address.

**Question:** What would you do differently with a real budget?
*A managed database with backups first, because losing data is the one thing here that
cannot be undone. Then HTTPS, network policies, and alerts that reach someone.*
