# Aurora App Ready for Kubernetes: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Aurora runs from one published image against Postgres and S3-compatible storage, configured only by environment variables, with health checks and passing CI.

**Architecture:** Keep the Flask app and React frontend as they are. Add a small release command (migrate, seed), a health module, and an app-served `/media` route in front of S3. CI tests every PR and publishes images to GitHub Container Registry.

**Tech Stack:** Python 3.12, Flask 2.2, SQLAlchemy 1.4, Postgres 17, boto3, pytest, moto, Node 22, Playwright, Docker Buildx, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-22-aurora-platform-design.md` (steps 0 and 1). Steps 2 to 7 are in `2026-12-22-kubernetes-learning-path.md`.

## Global Constraints

- Work in a fresh clone of `team-8-hackathon/Aurora-App` at `~/Aurora-App`, from `main` (`a013ee9`).
- One issue, one branch (`feat|fix|chore/<N>-slug`), one PR with `Closes #N` per task. Milestone: `Step 1: App ready`.
- Merge with a merge commit and Freddy's admin access, only when CI is green. Tasks merge in order.
- Commit as `Freddy Rendon <98502642+freddyrendon@users.noreply.github.com>`. Never backdate.
- Use new credentials everywhere. Do not rewrite the team repo's history.
- No Mailchimp key anywhere. Nothing may submit to the real list.
- Migrations only add or widen. No Aurora source goes into `aurora-platform`.
- Images are public, built for `linux/amd64` and `linux/arm64`, tagged with the full commit SHA.
- Do not stop Freddy's other containers. Local test Postgres uses host port 5434.
- For GitHub Actions, use each action's current major version, looked up when writing the workflow.

**Environment variables after this plan**

| Name | Required | Meaning |
|---|---|---|
| `SECRET_KEY` | yes | Session signing. Startup fails without it. |
| `DATABASE_URL` | yes | `postgresql://...`. Startup fails without it. |
| `ADMIN_USERNAME`, `ADMIN_PASSWORD` | for seeding | First admin account |
| `S3_BUCKET`, `S3_KEY`, `S3_SECRET` | for uploads | Storage access |
| `S3_ENDPOINT_URL` | no | Empty means AWS |
| `FORCE_HTTPS` | no | `true` turns on the redirect. Default `false`. |
| `SQL_ECHO` | no | `true` logs SQL. Default `false`. |

## Review Focus

1. Text longer than its column (SQLite accepted it): the form shows an error, not a server error. Task 2.
2. An admin deletes the starter content, then a new version deploys: it stays deleted. Task 2.
3. Postgres is unreachable during a readiness check: 503 within 5 seconds, and `/healthz` stays 200. Task 3.
4. Someone uploads an HTML or SVG file as an image: rejected, because it would run on Aurora's own address. Task 4.
5. Storage is down during an upload: an error and no saved blog post. Task 4.

---

### Task 1: Postgres, test setup and CI

**Files:**
- Delete: `.github/workflows/deployment.yml`, `app/tests/test_app.py`
- Create: `.github/workflows/ci.yml`, `docker-compose.dev.yml`, `requirements-dev.txt`, `app/tests/conftest.py`, `app/tests/test_auth.py`, `app/tests/test_topics.py`
- Modify: `requirements.txt`, `app/config.py`, `app/models/*.py`, `app/seeds/*.py`, `app/api/splash_routes.py`, `.env.example`, `.flaskenv`

**Interfaces:**
- Produces fixtures: `client` (Flask test client that already holds a CSRF cookie), `admin` (saved `Admin`, username `tester`, password `test-pass`), `admin_client` (`client` logged in as `admin`), `runner` (Flask CLI runner).
- Produces: `TEST_DATABASE_URL`, default `postgresql://aurora:aurora@localhost:5434/aurora_test`.

The old workflow must go in this first PR. Otherwise merging to `main` starts the EC2 deploy.

- [ ] **Step 1:** Add Postgres 17 to `docker-compose.dev.yml` on `5434:5432`, user, password and database `aurora`/`aurora`/`aurora_test`. Run `docker compose -f docker-compose.dev.yml up -d --wait`. Expected: healthy.
- [ ] **Step 2:** Write `conftest.py`. It sets the environment before importing `app`, refuses any database whose name does not end in `_test`, recreates the `public` schema and runs `flask db upgrade` once, then truncates all model tables between tests.
- [ ] **Step 3:** Write the failing tests:

```python
def test_login_succeeds(client, admin):
    r = client.post("/api/auth/login", data={"username": "tester", "password": "test-pass"})
    assert r.status_code == 200 and r.json["username"] == "tester"

def test_login_wrong_password(client, admin):
    r = client.post("/api/auth/login", data={"username": "tester", "password": "nope"})
    assert r.status_code == 401

def test_create_topic_requires_login(client):
    assert client.post("/api/topics/create", data={"topic": "A", "color": "#000000"}).status_code == 401

def test_topic_create_then_delete(admin_client):
    r = admin_client.post("/api/topics/create", data={"topic": "A", "color": "#000000"})
    assert r.status_code == 200
    topic_id = r.json["id"]
    assert admin_client.delete(f"/api/topics/{topic_id}/delete").status_code == 200
    assert admin_client.get(f"/api/topics/{topic_id}").status_code == 404

def test_splash_order_is_stable_after_edit(admin_client):
    # create three paragraphs, edit the first, then list
    assert [p["title"] for p in listed] == ["one", "two", "three"]
```

- [ ] **Step 4:** Run `pytest app/tests -v`. Expected: failures from the missing Postgres driver.
- [ ] **Step 5:** Add `psycopg2-binary`. Raise only the pins that Python 3.12 needs, staying on SQLAlchemy 1.4 and Flask 2.2. Put `pytest` and `moto[s3]` in `requirements-dev.txt`.
- [ ] **Step 6:** Remove `SCHEMA`, `environment`, `add_prefix_for_prod` and every `__table_args__` that uses them. Seeds' undo functions always use `DELETE`. Splash paragraphs are ordered by `id`.
- [ ] **Step 7:** `Config` raises `RuntimeError` naming the variable when `SECRET_KEY` or `DATABASE_URL` is missing. Set `SQL_ECHO` as above, and engine options `pool_pre_ping=True` and `connect_timeout=3`. Remove `FLASK_ENV` from `.flaskenv`; point `.env.example` at port 5434.
- [ ] **Step 8:** Run `pytest app/tests -v`. Expected: all pass.
- [ ] **Step 9:** `ci.yml` runs on PRs and pushes to `main`. Job `backend`: Postgres 17 service, Python 3.12, pytest. Job `frontend`: Node 22, `npm ci`, `npm run build` in `frontend/`. Permissions: `contents: read`.
- [ ] **Step 10:** Commit, open the PR, confirm both jobs pass, merge. Confirm no EC2 deploy ran on `main`.

### Task 2: Safe migrations and seeding

**Files:**
- Create: `app/release.py`, `app/tests/test_release.py`, `migrations/versions/a1b2c3d4e5f6_widen_splash_paragraph.py`
- Modify: `app/__init__.py`, `app/seeds/*.py`, `app/models/splash_paragraphs.py`, `app/forms/*.py`

**Interfaces:**
- Produces commands `flask release migrate` and `flask release seed`. Both exit 0 when there is nothing to do.
- Produces in `app/release.py`: `schema_state() -> str`, one of `"current"`, `"behind"`, `"ahead"`. A missing or empty `alembic_version` table is `"behind"`. A revision this image does not know is `"ahead"`.

- [ ] **Step 1:** Write the failing tests:

```python
def test_schema_state_current(app_ctx): assert schema_state() == "current"
def test_schema_state_behind(app_ctx, set_revision):
    set_revision("762826f5a6cb"); assert schema_state() == "behind"
def test_schema_state_ahead(app_ctx, set_revision):
    set_revision("ffffffffffff"); assert schema_state() == "ahead"
def test_migrate_accepts_newer_database(runner, set_revision):
    set_revision("ffffffffffff")
    assert runner.invoke(args=["release", "migrate"]).exit_code == 0

def test_seed_twice_changes_nothing(runner, seed_env):
    # run seed twice, compare row counts of every table after each run
    assert first == second == {"admins": 1, "topics": 4, "blogs": 48, "testimonials": 5, "splashparagraphs": 8}
def test_seed_does_not_restore_deleted_content(runner, seed_env):
    # seed, delete all testimonials, seed again
    assert Testimonial.query.count() == 0
def test_seed_keeps_changed_admin_password(runner, seed_env):
    # seed, change the password, seed again
    assert admin.check_password("changed")
def test_seed_requires_admin_password(runner):
    r = runner.invoke(args=["release", "seed"])
    assert r.exit_code != 0 and "ADMIN_PASSWORD" in r.output
def test_long_testimonial_is_rejected(client):
    # valid public testimonial with body "x" * 1001
    assert r.status_code == 401 and "errors" in r.json
```

- [ ] **Step 2:** Run `pytest app/tests/test_release.py -v`. Expected: FAIL.
- [ ] **Step 3:** Add the migration, after `762826f5a6cb`, widening `splashparagraphs.paragraph` from 250 to 1000. Update the model.
- [ ] **Step 4:** Implement `release.py`. `migrate` skips with a log line when the state is `"ahead"`, otherwise upgrades. `seed` creates an admin only if there are none, and starter content only if topics, blogs, testimonials and splash paragraphs are all empty. Everything is one transaction. Blogs link to topic objects, not guessed ids.
- [ ] **Step 5:** Replace `flask seed` with these commands and delete the hard-coded admin.
- [ ] **Step 6:** Add `Length(max=...)` matching the column to every text field in the blog, edit blog, testimonial, topic, splash and admin forms.
- [ ] **Step 7:** Run `pytest app/tests -v`. Expected: all pass. PR, CI, merge.

### Task 3: Health checks and request handling

**Files:**
- Create: `app/health.py`, `app/tests/test_health.py`
- Modify: `app/__init__.py`

**Interfaces:**
- Consumes: `schema_state()`.
- Produces: `GET /healthz` returns 200 `{"status": "ok"}` and never touches the database. `GET /readyz` returns 200 `{"status": "ready"}` for `current` or `ahead`, otherwise 503 with `{"status": "not ready", "reason": "schema" | "database"}`.

- [ ] **Step 1:** Write the failing tests:

```python
def test_healthz_without_database(client, broken_db): assert client.get("/healthz").status_code == 200
def test_readyz_ready(client): assert client.get("/readyz").status_code == 200
def test_readyz_ahead(client, set_revision):
    set_revision("ffffffffffff"); assert client.get("/readyz").status_code == 200
def test_readyz_behind(client, set_revision):
    set_revision("762826f5a6cb"); r = client.get("/readyz")
    assert r.status_code == 503 and r.json["reason"] == "schema"
def test_readyz_database_down(client, broken_db):
    # also assert the call takes under 5 seconds
    assert r.status_code == 503 and r.json["reason"] == "database"
def test_unknown_api_path_is_404(client): assert client.get("/api/nope").status_code == 404
def test_no_https_redirect_by_default(client):
    assert client.get("/healthz", headers={"X-Forwarded-Proto": "http"}).status_code == 200
def test_https_redirect_when_enabled(client, force_https):
    assert client.get("/", headers={"X-Forwarded-Proto": "http"}).status_code == 301
    assert client.get("/healthz", headers={"X-Forwarded-Proto": "http"}).status_code == 200
```

- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement `health.py` as a blueprint with no login or CSRF cookie. The redirect uses `FORCE_HTTPS` and skips both health paths.
- [ ] **Step 4:** Always serve the frontend from `app/static`. Unknown `/api/` and `/media/` paths return JSON 404; other unknown paths return the React page, or JSON 404 if it has not been built.
- [ ] **Step 5:** Run `pytest app/tests -v`. Expected: all pass. PR, CI, merge.

### Task 4: Image storage behind `/media`

**Files:**
- Create: `app/api/media_routes.py`, `app/tests/test_media.py`
- Modify: `app/aws_helpers.py`, `app/__init__.py`, `app/forms/blog_form.py`, `app/api/blog_routes.py`, `app/api/testimonial_routes.py`

**Interfaces:**
- Produces: `upload_file_to_s3(file) -> {"url": "/media/<key>"} | {"errors": str}` and `remove_file_from_s3(url: str) -> None`, which ignores anything not starting with `/media/`.
- Produces: `GET /media/<key>`, which streams the object. The app serves it, so the bucket stays private and the same address works locally, in previews and through a tunnel.

- [ ] **Step 1:** Write the failing tests using moto:

```python
def test_upload_saves_relative_url(admin_client, bucket, topic):
    # post a blog with a small PNG
    assert re.fullmatch(r"/media/[0-9a-f]{32}\.png", r.json["thumbnail"])
def test_media_returns_image(client, stored_png):
    r = client.get(stored_png)
    assert r.data == PNG_BYTES and r.content_type == "image/png"
    assert r.headers["X-Content-Type-Options"] == "nosniff"
def test_missing_media_is_404(client, bucket):
    assert client.get("/media/" + "0" * 32 + ".png").status_code == 404
@pytest.mark.parametrize("name", ["a.html", "a.svg", "noextension"])
def test_non_images_rejected(admin_client, bucket, topic, name):
    assert r.status_code == 401 and Blog.query.count() == 0
def test_storage_down_saves_nothing(admin_client, topic, broken_s3):
    assert r.status_code == 502 and Blog.query.count() == 0
def test_deleting_seeded_blog_skips_storage(admin_client, seeded_blog, broken_s3):
    assert admin_client.delete(f"/api/blogs/{seeded_blog.id}/delete").status_code == 200
```

- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. The client is created on first use, with `S3_ENDPOINT_URL`, path-style addressing, 3-second connect timeout and one retry. Allowed types are `png`, `jpg`, `jpeg`, `gif`; PDF is dropped. Content type comes from the extension, never from the uploader. Cache for one year. Remove the public ACL.
- [ ] **Step 4:** Use `FileAllowed` in `BlogForm`, where `FileRequired` was passed the list by mistake. All upload routes return 502 on a storage error.
- [ ] **Step 5:** Run `pytest app/tests -v`. Expected: all pass. PR, CI, merge.

### Task 5: Pause Mailchimp

**Files:**
- Create: `app/tests/test_subs.py`
- Modify: `app/api/subs_routes.py`, `frontend/src/components/Signups/top_signup.jsx`, `frontend/src/components/Signups/bot_signup.jsx`, `frontend/src/components/Admin/subs_list.jsx`, `frontend/public/index.html`

- [ ] **Step 1:** Write the failing test:

```python
def test_subscribers_not_configured(admin_client):
    r = admin_client.get("/api/subs/")
    assert r.status_code == 503 and r.json == {"errors": "Mailchimp is not configured"}
```

- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Both subscriber routes return that response when `MC_KEY` is empty.
- [ ] **Step 4:** Keep both sign-up sections' headings and images. Replace the form with the text `Sign-ups are paused right now.` Remove the Mailchimp script and stylesheet.
- [ ] **Step 5:** On a 503 the admin page shows `Mailchimp is not configured.` in place of the table and its two buttons.
- [ ] **Step 6:** Run `grep -rn "list-manage\|mailchimp.com" frontend/src frontend/public`. Expected: no output. Run `npm run build` and pytest. Expected: pass.
- [ ] **Step 7:** Take before and after screenshots of the home page and put them in the PR. CI, merge.

### Task 6: Production image

**Files:**
- Create: `docker/smoke.sh`
- Modify: `Dockerfile`, `.dockerignore`, `.github/workflows/ci.yml`
- Delete: `docker-compose.yml`

**Interfaces:**
- Produces: an image listening on port 5001 as user 10001. The same image runs `flask release migrate` and `flask release seed`.
- Produces: `docker/smoke.sh <image>`, which starts Postgres and the image on a private network, checks it, and always removes what it created. `KEEP=1` leaves it running on port 5001.

- [ ] **Step 1:** Write `smoke.sh` with these checks: `/readyz` is 503 before migrating; after migrate and seed it is 200; `/` contains `<title>Aurora</title>`; `/api/splash/` has 8 paragraphs; login works with the seeded admin; `id -u` prints 10001; the container exits non-zero without `SECRET_KEY`.
- [ ] **Step 2:** Run it against the current Dockerfile. Expected: FAIL.
- [ ] **Step 3:** Rewrite the Dockerfile: Node 22 build stage on `$BUILDPLATFORM` using `npm ci`; `python:3.12-slim` final stage; no `ENV` settings except `FLASK_APP`; `exec` form gunicorn with two workers, access logs to stdout and a 30-second graceful timeout.
- [ ] **Step 4:** Ignore `.git`, `.env*`, `.flaskenv`, `*.pem`, tests and `node_modules` in `.dockerignore`. `.flaskenv` matters because it turns on debug mode.
- [ ] **Step 5:** Run `docker build -t aurora:dev . && docker/smoke.sh aurora:dev`. Expected: every check prints `ok`.
- [ ] **Step 6:** Add CI job `image` that does the same. PR, CI, merge.

### Task 7: Browser tests, publishing and README

**Files:**
- Create: `.github/workflows/publish.yml`, `frontend/tests/home.spec.js`
- Modify: `frontend/playwright.config.js`, `frontend/package.json`, `.github/workflows/ci.yml`, `README.md`
- Delete: `frontend/tests/first_test.spec.js`

**Interfaces:**
- Produces: `ghcr.io/team-8-hackathon/aurora-app:<full commit SHA>`. For PRs the SHA is the PR's head commit, which is what Argo CD's `head_sha` gives.
- Produces: the `preview` label in the team repo.

- [ ] **Step 1:** Write three headless Chromium tests using `BASE_URL`, default `http://localhost:5001`: the home page title is `Aurora` and shows `Feel better with Aurora`; `Learn more` scrolls to `Sign-ups are paused right now.`; an admin can log in and see the admin navigation.
- [ ] **Step 2:** Run them against `KEEP=1 docker/smoke.sh aurora:dev`. Expected: pass. Add them to the CI `image` job, keeping traces on failure.
- [ ] **Step 3:** `publish.yml` runs after tests on pushes to `main`, and on PRs labelled `preview` when the head repo is the team repo. Only this job gets `packages: write`. Never use `pull_request_target`.
- [ ] **Step 4:** Update the README: remove the dead live link, fix local setup, list the environment variables, keep all five names, and say Mailchimp is paused.
- [ ] **Step 5:** PR with the `preview` label. Expected: an image tagged with the PR's head SHA. Merge. Expected: an image tagged with the merge SHA.
- [ ] **Step 6:** Freddy sets the package to public in GitHub, which cannot be done from the workflow.
- [ ] **Step 7:** Run `docker logout ghcr.io`, then `docker buildx imagetools inspect ghcr.io/team-8-hackathon/aurora-app:<sha>`. Expected: `linux/amd64` and `linux/arm64`.
