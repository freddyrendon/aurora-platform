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
