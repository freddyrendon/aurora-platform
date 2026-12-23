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
