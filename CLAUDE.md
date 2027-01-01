# CLAUDE.md

Guidelines for working on this repository (Rooterium; test phase on
https://rooterium.pocketapp.ch, see `docs/STATUS.md`).
Applies to Claude Code and human contributors.

## Session start

Every new session first works out the current state itself – the
conversation history of earlier sessions is not available. Run `/start`
(`.claude/commands/start.md`) or do the same by hand:

1. `git status --short` (uncommitted changes? ask before switching), then
   `git switch main && git pull`.
2. Read `docs/STATUS.md` – current state, infrastructure, open issues, next
   steps.
3. `git log --oneline -15`
4. `gh pr list --state open`
5. `gh issue list --state open`
6. `gh run list --limit 10` (failed or cancelled runs on `main`?)
7. Live version: `curl -s https://rooterium.pocketapp.ch/version` and compare
   with `git rev-parse origin/main`.

Report the result to the maintainer in English before starting new work.

## Project context

- Rooterium collects and connects Armenian history, traditions, myths,
  symbols and music, so that Armenians all over the world – above all in the
  diaspora – and anyone curious can learn about their roots. The founder
  ("the editor") owns the idea and writes the content; the technical
  maintainer runs the platform. Full brief: `docs/PROJECT_BRIEF.md`.
- Live on https://rooterium.pocketapp.ch (test phase, `noindex`; the final
  domain is still open, issue #9). Server: UpCloud, `ssh rooterium`.
  DNS changes are done by the maintainer.
- Content is maintained through the Wagtail admin (ADR 0009) – it must be
  understandable for non-technical users (clear English `verbose_name`s,
  help texts, sensible list views and filters).
- Scope of version 1: `docs/PROJECT_BRIEF.md`, section 2. No features beyond
  that without asking; ideas for later go into issues labelled `later`.

## Stack (binding)

- Django 5.2 LTS with Django templates, **Wagtail** as CMS (ADR 0009).
- Interactivity with plain JavaScript modules or htmx (ADR 0011). No
  React/SPA, no frontend build step unless an ADR justifies it.
- Map: **MapLibre GL JS**, self-hosted (ADR 0010).
- Privacy by default (ADR 0013): no third-party requests from the browser
  (fonts self-hosted, YouTube only via youtube-nocookie.com after a click, no
  analytics); a new third-party script needs an ADR.
- Python dependencies only via **uv** (`pyproject.toml`, `uv.lock`).
  No `pip install`, no `requirements.txt`.
- **Ruff** for linting and formatting.
- **PostgreSQL** – also locally, no SQLite.
- **Docker Compose** for development and production.
- Production: UpCloud, Ubuntu 26.04 LTS, Caddy (automatic HTTPS).
- GitHub Actions builds images for `linux/amd64` (development happens on
  Apple Silicon, the server is x86).

Rationale lives in `docs/decisions/`. To deviate, write a new ADR first.

## Language

| What                                                        | Language |
|-------------------------------------------------------------|----------|
English everywhere (ADR 0012):

| What                                                        | Language |
|-------------------------------------------------------------|----------|
| Conversation with the maintainer, status reports, `/start`  | English  |
| Website content, templates (user-facing text), admin labels, form and error messages | English (translatable) |
| Documentation (README, CLAUDE.md, docs/, ADRs)              | English  |
| Code: identifiers, comments, docstrings, commit messages    | English  |

- `LANGUAGE_CODE = "en"`, `TIME_ZONE = "Europe/Vienna"`, `USE_TZ = True`.
- Every user-facing string is translatable from day one: `{% translate %}` /
  `{% blocktranslate %}` in templates, `gettext_lazy` in Python. Armenian and
  Russian come later (issue #21); Wagtail localisation is prepared, not
  enabled.
- Fonts and layouts must handle Armenian script.

## Workflow

- **Pull requests.** The default branch is `main`. Never commit or push
  directly to `main`.
  - Each step gets its own branch from an up-to-date `main`, named
    `<type>/<short-description>` (e.g. `feat/events`, `fix/contact-form`,
    `docs/…`, `chore/…`).
  - Push the branch and open a PR against `main` with `gh pr create`; the PR
    description (English) explains what changed and how it was tested.
  - `main` is protected by the ruleset "protect main" that only allows
    **squash merges**. The PR title becomes the commit message on `main`, so
    write it as a good commit subject (English, imperative, e.g. "Add events
    calendar").
  - The ruleset also requires the CI checks "Lint and test" and
    "Build image (linux/amd64)" to pass before a PR can be merged. If a job
    is renamed in `.github/workflows/ci.yml`, update the ruleset as well.
  - Repository settings: **auto-merge is allowed** and **head branches are
    deleted automatically** after the merge.
- **Merging – Claude merges every PR itself** once CI is green:
  1. `gh pr merge <N> --squash --auto`. With green checks GitHub merges
     right away; otherwise the PR is queued and merges once the checks pass.
  2. Check the result with
     `gh pr view <N> --json state,mergedAt,autoMergeRequest`: `state` is
     `MERGED`, or `autoMergeRequest` is set (queued – wait with
     `gh pr checks <N> --watch`, then check again). Anything else means the
     merge did not happen – report it.
  3. Check that it went live (see "Deploys are automatic") and report.
  - Ask the maintainer once, early, only for what nobody has decided yet and what
    is irreversible or a matter of trust: deleting data, costs, messages to third
    parties, new rights, changes that weaken a control, check, alert or backup.
  - If the PR is already merged, say so and skip the merge command.
- **Small dependency updates – merged without asking** (maintainer's
  decision, 2026-12-30). A Dependabot PR is a *small update* when all of
  these hold:
  - opened by Dependabot and changed by no one else (every commit by
    `dependabot[bot]`);
  - only patch or minor versions within the same major version; Django only
    within 5.2, no new Python minor version, no new PostgreSQL major version;
  - only the files that belong to the update: `pyproject.toml` and
    `uv.lock`, the `FROM` lines of the Dockerfiles, the `image:` lines of the
    compose files, the version of an action (`uses:`) in the workflows;
  - no migration, no new entry in `.trivyignore.yaml`, no other change to
    scripts or workflows, no secrets;
  - all checks green, not older than 24 hours, on the current `main`.

  A small update is merged (squash) without asking – by the maintainer's
  automatic update job or by Claude – and installed the normal way
  (automatically within a minute after CI has pushed the image, see
  "Deploys are automatic" below), only when the newest backup is less than 24 hours old and no
  deploy or restore test is running. Afterwards the version (`/version`
  shows the merge commit), the content of the site and the log (no new
  errors) are checked. If a check fails, the previous version is started
  again (`rooterium rollback`; automatic deploys stop until `rooterium update`, once the
  cause is solved), the same version is not tried again and no further update
  is installed until the cause is solved. Dependabot PRs do not update
  `docs/STATUS.md`. Everything else – a new major version, red checks, any
  other change – is no small update and goes the normal way ("Merging"). An update
  of an image in `server/app/compose.yaml` is live only after `pam deploy rooterium`.
- **Deploys are automatic** (ADR 0021): within about a minute after CI has pushed
  the image for a merge commit, the server starts it. After a merge, check
  `https://rooterium.pocketapp.ch/version`; if it still shows the old commit after
  5 minutes, look at `rooterium status` and the log
  (`journalctl -t rooterium-update`) and run `rooterium update`.
- **Do not pipe `gh` output** through `tail`, `head`, `grep` or similar, and
  do not hide its stderr: errors and hints from `gh` must stay visible.
- **Small steps.** Commit after every working step (tests green, Ruff clean).
  Keep PRs small – one step of the plan per PR. Keep migrations in their own
  PR where possible, so the rest can be merged without waiting.
- Before committing: `uv run ruff check . && uv run ruff format --check .` and
  `docker compose exec web python manage.py test`.
- Tests cover the most important behaviour (e.g. visibility rules, forms incl.
  spam protection, page titles and meta descriptions).
- Keep docs in sync: model changes → `docs/data-model.md`, architecture or
  operations changes → `docs/architecture.md` / `docs/deployment.md`,
  fundamental decisions → new ADR in `docs/decisions/`.
- **Every PR updates `docs/STATUS.md`** (Dependabot PRs excepted): at least "Last updated", plus what
  the PR changes (state, open issues, next steps). Work done directly on the
  server (content, `.env`, deploys) is recorded there too, in the next PR.
- Open work is tracked as GitHub issues (labels `ops`, `content`, `bug`,
  `enhancement`); reference them in PRs (`Fixes #N`).

## Code and machine (ADR 0021)

- **Without approval:** the site. Merging to `main` deploys it; on the server
  (`ssh rooterium`, user `claude`) the fixed commands `rooterium status`, `update`,
  `rollback`, `restore-test` and `logs web|caddy|db`, and reading `journalctl`.
- **With the maintainer's approval, each time:** the machine. Everything in
  `server/` (Compose file, Caddyfile, scripts, jobs, SSH, accounts) comes to the
  server only with `pam deploy rooterium --reason "..."` after the merge; packages,
  settings and anything else as root with `pam run rooterium`. Never by hand.
- A PR that changes `server/` is rehearsed first (`tools/rehearsal/`) and names the
  way back. After the deploy, `tree` in `rooterium status` must be
  `git rev-parse origin/main:server`.
- Claude never uses the accounts `linard`, `deploy` and `rooterium-run` and never reads
  `/etc/rooterium/env` or a dump, not even through an approved script. Giving `claude`
  another command, a group, `sudo` or a container more rights is a new right: only
  with the maintainer's yes.
- If something goes wrong: first get the site back (`rooterium rollback`, or
  `pam deploy rooterium <commit before>`), then look for the cause.
- **This repository is public.** No weaknesses, no addresses of private networks, no
  reports and nothing about other machines of the maintainer in files, commits, PRs
  and issues.

## Secrets

- Secrets only in `.env`, on the server in `/etc/rooterium/env` (never committed). The repo contains only
  `.env.example` with placeholders and comments.
- Every new environment variable is documented in `.env.example` at the same time.
- No passwords, tokens or personal data in code, tests, fixtures or docs.
- Secrets are entered on the server by the maintainer, never passed through
  chat, issues or the repo.

## Conventions

- Small, topic-focused Django apps (e.g. `posts`, `events`, `contact`).
- Every public page sets `<title>` and `<meta name="description">`: views use
  `core.seo.SeoMixin` (`page_title`, `meta_description`), Wagtail pages
  `core.seo.SeoPageMixin` (SEO title / search description); the base template
  renders title, description, canonical and Open Graph tags, falling back to
  `SITE_TITLE` / `SITE_DESCRIPTION` from settings.
- Templates extend `base.html`. New sections get a main navigation entry in
  `core/navigation.py`.
- Styles live in `core/static/core/css/site.css` (plain CSS, no framework),
  colours as CSS variables on `:root` (Palette V2; contrast pairs are
  checked by `core/tests/test_design_tokens.py`). Cormorant Garamond only
  for headings of 28 px and more; everything else Manrope. Touch targets at
  least 44 px (`--touch`), visible apricot focus rings. Accent colours are for accents only;
  text must meet contrast requirements (use `--text-muted` for secondary
  text). Errors must not rely on colour alone.
- Logo and image originals live in `design/` (not served, not in the image);
  web assets are generated from them by a script, not edited by hand. Only
  use images whose usage rights are clear.
- Never render user content with `|safe`.
- Public templates have **no inline scripts, inline styles or `style=`
  attributes**: the Content-Security-Policy blocks them (ADR 0013). JS
  goes into static ES modules, data into `<script type="application/json">`
  or `data-` attributes. A new external source needs an ADR and an entry in
  `CONTENT_SECURITY_POLICY`.
- Images always use the Wagtail image model `images.CustomImage` (required
  alt text, credit, licence); never a plain `ImageField`.
- Editors are staff users in an editor group (never superusers). A new
  content model gets its permissions for that group via a data migration.
- Uploaded files (images, PDFs) live under `MEDIA_ROOT` on a Docker volume;
  static files are collected during the image build.
- Time logic (e.g. "past events") uses `django.utils.timezone.now()`, never
  naive datetimes.

## Useful commands

```bash
docker compose up --build                            # dev environment
docker compose exec web python manage.py <command>   # manage.py inside Docker
docker compose exec web python manage.py test
uv run ruff check . --fix
uv run ruff format .
```

- Visual check of a page (phone widths, console and CSP messages, clicks):
  `uv run --no-project --with websockets python tools/browser_check.py URL OUT.png --width 390`.
- Map tiles for local development (once): `scripts/build-map-tiles.sh`.
- Inside the container use `python manage.py`, not `uv run` (the venv is
  at `/opt/venv` and on `PATH`; `uv run` would try to sync dev dependencies).
- `compose.yaml` is the development setup; `server/app/compose.yaml` is production
  (Caddy + GHCR image, see `docs/deployment.md`).
