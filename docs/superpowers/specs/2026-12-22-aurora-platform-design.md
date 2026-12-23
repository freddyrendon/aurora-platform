# Aurora on Kubernetes: design

Date: 2026-12-22. Status: approved by Freddy 2026-12-22, then built.

> **What changed while building:** Claude wrote the infrastructure files too, at
> Freddy's request. Migrating and seeding are steps in one Job. Previews need no
> GitHub token, because the repo is public. The cluster is capped at 3.5 GB and
> monitoring is off by default, because 8 GB for Docker is shared with other
> projects.

## Intent

Freddy wants to learn Kubernetes and Helm, get a job, and have real hands-on
work to talk about. Aurora is a 2023 five-person hackathon app (Flask + React).
Freddy built much of its deployment: GitHub Actions built a Docker image, pushed it to
ECR, then used SSH to restart one container on one EC2 server. This project
replaces that with Kubernetes. The interview story is "I replaced my own SSH
deployment, and here is what was wrong with it."

## Goals

1. Freddy can explain and debug every Kubernetes, Helm, Argo CD and Terraform
   file, because Freddy wrote them.
2. One command builds the whole platform on a Mac from nothing.
3. Merging an app change gets it deployed with no manual cluster commands.
4. A labelled app PR gets its own working copy of Aurora, removed on close.
5. A stranger can see in GitHub Actions that the chart installs and works.
6. A short recorded demo and written incident notes.

## Non-goals

- AWS, EKS or any paid hosting. This runs locally for free. EKS may come later.
- New Aurora features or a redesign.
- High availability. Everything runs on one Mac.

## Anti-goals

- Claude writes the infrastructure and Freddy cannot explain it.
- Presenting Aurora as a solo project, or this as paid work experience.
- Any secret in Git. Any demo that touches the team's real Mailchimp list.

## Constraints

- Apple silicon Mac, 18 GB memory. Docker has about 8 GB, shared with
  EventCube, helpdesk and two Supabase stacks. Target: at most 5 GB for this
  platform. Freddy stops other stacks when needed; scripts never stop them.
- No Homebrew. Tools are installed at pinned versions through mise.
- GitHub runners are amd64 and the Mac is arm64, so images are built for both.
- Aurora has no licence and five authors. No Aurora source is copied into
  `aurora-platform`.

## Approaches considered

| Approach | Trade-off |
|---|---|
| **A. Separate platform repo, app fixes in the team repo (picked)** | Clear ownership and credit, and a normal GitOps layout. Changes sometimes span two repos. |
| B. Everything in Freddy's fork | One place, but fork commits generally do not count on the profile and ownership is blurred. |
| C. Use EventCube instead | Stronger app, but no earlier deployment to improve on, and it is mid-rewrite. |

Freddy picked Aurora, the local free setup, and the split of work below.

## Who does what

- **Freddy writes:** Kubernetes YAML, Helm chart, Argo CD config, Terraform,
  dashboards and incident notes.
- **Claude writes:** app fixes in the team repo, app and image CI, test and
  helper scripts, and the platform CI workflow.
- **Coaching:** for each piece Claude explains the idea, Freddy writes it,
  Claude reviews. When stuck: a hint first, then a worked example of something
  similar. Claude writes Freddy's file only if Freddy asks.
- Each step ends with Freddy explaining it back and breaking it once on purpose.

## Repos

- **`team-8-hackathon/Aurora-App`** (existing, Freddy is an admin): app code,
  Dockerfile, app tests, image builds. `main` asks for one
  approval, but admins are exempt. Freddy decided not to wait for teammates:
  PRs merge with Freddy's admin access once CI passes. A heads-up to the team
  is a courtesy, not a blocker.
- **`freddyrendon/aurora-platform`** (new, public): `raw/` (first plain YAML),
  `chart/`, `argocd/`, `terraform/`, `scripts/`, `docs/`. README credits all
  five authors and links to the app.

**Workflow in both repos:** every change starts as a GitHub issue, gets its own
branch and a PR with `Closes #N`, passes CI, then merges. Issues are grouped
into one milestone per step. The first CI PR is checked by hand, since there is
no working CI before it. Nothing is backdated. The one exception is the
automatic image-tag commit in `aurora-platform`, which has no issue or PR.

## App changes (Claude)

1. **Postgres.** Add a driver and run migrations on Postgres. Remove the
   production-only schema prefix: migrations never use it, and the blog foreign
   key ignores it.
2. **Health.** `/healthz` means the process is up. `/readyz` means the database
   answers and its schema is at or ahead of the version this image needs, so old
   copies stay up during an upgrade and after a rollback. Migrations only add
   things, and the migration step accepts a newer database. Both must be real routes, since
   unknown paths return the React page with a success code.
3. **Seeding.** Separate from migrations and safe to run twice. The admin
   password comes from the environment. The known default is removed. The
   founder bio must fit its column, because Postgres enforces the 250 limit
   that SQLite ignored.
4. **Storage.** Configurable S3 endpoint. Images are saved as relative
   `/media/...` addresses and served read-only under Aurora's own hostname, so
   they also work through the tunnel.
5. **Mailchimp (paused).** The sign-up
   forms are switched off, and the subscriber page says "not configured". No
   Mailchimp key is used anywhere. Reconnecting it is out of scope for now.
6. **Tests.** API tests run against Postgres. Browser tests take their address
   from configuration, run headless, and no longer submit the sign-up form.
7. **Image.** Supported Node and Python versions, non-root user, no baked-in
   settings, SQL logging off by default. The HTTPS redirect gets its own
   setting, off locally, because plain HTTP through Traefik would trigger it.
8. **CI.** Remove the EC2 deploy workflow. Test every PR. Publish images to
   GitHub Container Registry as public images, tagged by full commit SHA, for main and for PRs
   labelled `preview` whose branch is in the team repo. Fork PRs never publish.

## Platform

**Cluster:** kind, one node. Traefik handles traffic through the Gateway API at
`aurora.localhost:8080`; previews use `pr-<number>.aurora.localhost:8080`.

**Chart**, one release per namespace:
- Aurora Deployment: two copies in production, one in previews
- Postgres StatefulSet with a volume
- S3-compatible storage with a volume; the product is chosen during planning
  from those still maintained
- Service, HTTPRoute, ConfigMap, resource requests and limits
- Migration Job named after the image tag plus a hash of its settings, because
  an existing Job cannot be changed. It waits for Postgres. An ordinary
  Job is used, not a Helm hook, because the first install creates the database
  in the same release. Aurora stays "not ready" until it finishes.
- Seed Job, safe to repeat, in every environment. Without it the home page has
  no text and there is no admin. It never overwrites existing content.

**Values:** `ci`, `preview`, `production`. "Production" is a name for the main
local copy, and the README says so.

**Secrets:** External Secrets Operator generates random passwords once per
namespace. Git holds only the instructions to generate them.

**Deploying main:** a scheduled and manually runnable workflow in
`aurora-platform` finds the newest successful main image, runs the platform CI
checks against it, and commits its tag to the production values only if they
pass. Argo CD then deploys it. This avoids giving the team repo
a token for Freddy's repo. To roll back, revert that commit and set
`hold: true` in the same change, so the workflow does not redeploy the bad
image. Clear it once a fix is out.

**Previews:** Argo CD polls the team repo for open PRs labelled `preview` and
creates a namespace, database and storage for each. Closing the PR or removing
the label deletes all of it, including the volumes. The namespace is a managed
resource so Argo CD removes it too. Keep to two at a time; this is a habit, as
Argo CD has no such limit.
Argo CD uses a read-only GitHub token created locally and never committed.

**Terraform:** creates the kind cluster and installs Traefik, External Secrets
and Argo CD. Argo CD owns everything after that. State stays local, ignored by Git.

**Monitoring:** Prometheus and Grafana, short retention, optional so it can be
off when memory is tight. One dashboard: request rate, errors and response time
(measured by Traefik, so Aurora needs no changes), plus restarts and memory. One alert: Aurora is not ready.

**Platform CI:** each PR lints the chart, creates a kind cluster, installs with
`ci` values, waits for ready, checks the site, an admin login and an image
upload, then upgrades the release and checks the data survived. Logs are kept on
failure.

**Sharing:** a temporary Cloudflare Tunnel exposes only Aurora, never Argo CD or
Grafana, and only while Freddy is showing it.

## Steps

| Step | Finished when |
|---|---|
| 0. Fresh credentials | No credential from the 2023 deployment is used anywhere |
| 1. App ready | Aurora passes its tests on Postgres and an image is published |
| 2. Plain YAML | Aurora runs on kind; deleting a pod does not lose data |
| 3. Helm | The same app installs, upgrades and rolls back; platform CI passes |
| 4. Terraform + Argo CD | One command rebuilds everything; a merge deploys itself |
| 5. Previews | A labelled PR gets a URL; closing it leaves nothing behind |
| 6. Monitoring | Three deliberate failures found and written up |
| 7. Show it | README with diagram, demo of about three minutes, resume bullets |

Every step leaves something worth showing, so stopping early is still useful.
Git history in the team repo is not rewritten.

## Failure cases to handle

- Bad image: the old copy keeps serving.
- Failed migration: the new copy never becomes ready and the Job logs show why.
- Database restart: Aurora goes "not ready", then recovers by itself.
- Mac asleep or cluster deleted: the setup command brings the platform back.
  Production demo data is disposable.

## Left to the builder

Tool versions, storage product, exact resource numbers, polling intervals, file
names inside each folder, and which three failures to stage.
