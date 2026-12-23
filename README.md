# Aurora Platform

[![CI](https://github.com/freddyrendon/aurora-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/freddyrendon/aurora-platform/actions/workflows/ci.yml)
[![Full platform](https://github.com/freddyrendon/aurora-platform/actions/workflows/platform.yml/badge.svg)](https://github.com/freddyrendon/aurora-platform/actions/workflows/platform.yml)

[Aurora](https://github.com/team-8-hackathon/Aurora-App) running on Kubernetes,
on a laptop, for free.

In 2023 our five-person hackathon team deployed Aurora by having GitHub Actions
SSH into one server and restart one container. Every deploy was an outage, a bad
image took the site down, and the server's key lived in GitHub. This project
replaces that.

| | 2023 | Now |
|---|---|---|
| Deploy | SSH in and restart | Merge. Argo CD applies it |
| During a deploy | Site down | No failed requests in 3,138 |
| Bad version | Site down | Old version keeps serving |
| Undo | By hand on the server | Revert one line in Git |
| Review a PR | Run it yourself | The PR gets its own URL and database |
| Rebuild from nothing | By hand | One command |

## How it fits together

```mermaid
flowchart LR
  subgraph GitHub
    app[Aurora repo<br/>tests + image]
    repo[This repo<br/>chart + settings]
    update[Update workflow<br/>every 15 minutes]
  end
  subgraph Cluster[kind cluster on a laptop]
    argo[Argo CD]
    traefik[Traefik]
    subgraph prod[aurora]
      web[Aurora x2]
      pg[(Postgres)]
      s3[(Images)]
    end
    preview[aurora-pr-N<br/>one full copy per labelled PR]
  end
  app -- newest passing commit --> update
  update -- tests it, then commits the tag --> repo
  repo -- watched by --> argo
  app -- open PRs --> argo
  argo --> prod
  argo --> preview
  visitor((Visitor)) --> traefik --> web
  traefik --> preview
  web --> pg
  web --> s3
```

Terraform creates the cluster and installs Traefik, External Secrets and Argo CD.
Argo CD owns everything after that. Passwords are generated inside the cluster
and are never in Git.

## Try it

You need Docker with 8 GB of memory and [mise](https://mise.jdx.dev), on a Mac or Linux.

```
git clone https://github.com/freddyrendon/aurora-platform.git
cd aurora-platform
mise trust && mise install
mise exec -- scripts/up.sh
```

Then open <http://aurora.localhost:8080>. The first run takes several minutes
because it may have to build the Aurora image.

| Command (after `mise exec --`) | What it does |
|---|---|
| `scripts/admin-password.sh` | Shows the password for `/admin`. The username is `owner` |
| `scripts/argocd.sh` | Opens Argo CD |
| `scripts/up.sh -var monitoring=true` | Adds Prometheus and Grafana. Needs about 1 GB more memory |
| `scripts/grafana.sh` | Opens the dashboard |
| `scripts/check.sh http://aurora.localhost:8080 aurora` | Tests login, upload and delete |
| `docker stop aurora-control-plane` | Pauses everything. `scripts/up.sh` resumes it |
| `scripts/down.sh` | Deletes everything, data included |

## How it is tested

- **Every PR** installs what is on `main` in a new cluster, upgrades it to the PR
  under constant traffic, and checks that data survived.
- **Platform changes** build the whole platform with monitoring, then stop the
  database, deploy a version that does not exist, and starve Aurora of memory.
  [What happened each time](docs/incidents/README.md).

![Dashboard during the three failures](docs/incidents/dashboard.png)

## What this is not

"Production" here means the main copy on one laptop. There is no backup, no HTTPS,
no high availability and nobody to page. On a real cluster I would start with a
managed database with backups, HTTPS certificates, network policies between
namespaces, and alerts that reach a person.

## Read more

- [How it works, piece by piece](docs/explained.md), with ways to break each part
- [The design](docs/superpowers/specs/2026-12-22-aurora-platform-design.md)
- [A three-minute demo](docs/demo.md)

## Credits

Aurora was built by Emily Morgan, Freddy Rendon, Gabriel Reiter, Dean Ding and
Ash Iranfar. Its code stays in the team's repo. The platform in this repo was
built by Freddy Rendon with [Claude Code](https://claude.com/claude-code), which
wrote most of the files.
