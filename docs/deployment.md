# Deployment and operations

How the production server runs https://rooterium.pocketapp.ch (test phase).
Architecture and rationale: [`architecture.md`](architecture.md), ADRs 0005–0008
and 0021. Placeholders in examples: `<domain>`.

## Overview

**Code and machine are two things** (ADR 0021):

| | Code: the site | Machine: what runs it |
|---|---|---|
| What | the image from GHCR, built by CI from `main` | everything in `server/`: Compose file, Caddyfile, scripts, jobs, SSH, accounts; also packages and settings |
| How it gets there | by itself within a minute after CI (section 4) | `pam deploy rooterium`, approved by the maintainer (section 5) |
| Who decides | the merge to `main` | the maintainer, for each change |

On the server (UpCloud, Ubuntu 26.04 LTS, Docker Engine with the Compose
plugin) there is no checkout of this repository:

| Path | What |
|---|---|
| `/usr/local/lib/rooterium/` | Compose file, Caddyfile and scripts (`server/app/`), owned by root |
| `/usr/local/bin/rooterium` | the fixed commands (section 4) |
| `/etc/cron.d/rooterium`, `/etc/sudoers.d/rooterium` | the jobs and who may run the fixed commands |
| `/etc/rooterium/env` | the settings and all secrets, for root and the service account only |
| `/var/lib/rooterium/` | state: the pinned build, the versions that were live, the dumps in `backups/` |

Containers: `db` (PostgreSQL 18), `web` (Gunicorn), `caddy` (HTTPS). None of
them runs as root; all run without capabilities (Caddy keeps the one for the
ports 80 and 443), with a read-only image and `no-new-privileges`, and mount
nothing of the server but the Caddyfile.

Accounts:

| Account | For | Rights |
|---|---|---|
| `linard` | the maintainer | SSH key in the security chip of the Mac, a finger for every use; `sudo` |
| `claude` | Claude Code | SSH key; reads logs, runs the fixed commands; no `sudo`, no Docker |
| `deploy` | the maintainer's key for new servers | SSH key; `sudo`; no Docker; stays for now |
| `rooterium-run` | the jobs and the containers | no login; the group `docker` |
| `root` | `pam` | only with a certificate for a single approved command |

## 1. Server setup (once)

As root on a fresh server:

```bash
# Updates, automatic security updates (enabled by default once installed)
apt update && apt upgrade -y
apt install -y ufw unattended-upgrades git ca-certificates curl
# reboot if /var/run/reboot-required exists

# Time zone (cron times below are Vienna time)
timedatectl set-timezone Europe/Vienna

# Swap as a safety net (small servers have ~2 GB RAM)
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo "/swapfile none swap sw 0 0" >> /etc/fstab
echo "vm.swappiness=10" > /etc/sysctl.d/99-swappiness.conf && sysctl -p /etc/sysctl.d/99-swappiness.conf

# Firewall
ufw allow OpenSSH && ufw allow 80/tcp && ufw allow 443/tcp && ufw allow 443/udp
ufw enable
```

Docker publishes ports past `ufw`; only Caddy publishes ports (80/443), so
this is fine – never publish the database or `web`.

Install Docker Engine from Docker's apt repository (docs.docker.com, "Install
Docker Engine on Ubuntu") and limit the size of the container logs in
`/etc/docker/daemon.json`, then `systemctl restart docker`:

```json
{
  "log-driver": "json-file",
  "log-opts": {"max-size": "10m", "max-file": "5"}
}
```

The accounts and the SSH settings come with `server/setup.sh` (section 3).

## 2. DNS

At the DNS provider: an `A` record (and `AAAA` only if the server has IPv6
configured) for the site's host name pointing to the server. Caddy can only
obtain the certificate once this record resolves. Watch out for wildcard
records and existing `AAAA` records that point elsewhere – they make some
clients reach the old host. Never touch `MX`, `SPF`, `DKIM` or `DMARC`
records as part of the website.

Check the authoritative name servers directly (bypasses local caches):

```bash
dig +short <domain> A @<authoritative-name-server>
dig +short <domain> AAAA @<authoritative-name-server>
```

## 3. First deployment

As root, once, with the keys of the new server's users in `server/access/`:

```bash
install -d -m 755 /etc/rooterium
git clone https://github.com/rooterium/rooterium.git /root/rooterium
install -m 640 /root/rooterium/.env.example /etc/rooterium/env
```

Edit `/etc/rooterium/env` for production:

| Variable | Value |
|---|---|
| `SECRET_KEY` | new random key (see comment in `.env.example`) |
| `DEBUG` | `false` |
| `ALLOWED_HOSTS` | `<domain>` |
| `CSRF_TRUSTED_ORIGINS` | `https://<domain>` |
| `SITE_ADDRESS` | `<domain>` (`:80` for a test on the IP, see below) |
| `REDIRECT_ADDRESSES` | e.g. `www.<domain>`, or empty |
| `ROBOTS_TAG` | `noindex, nofollow` (test phase), `all` when live |
| `POSTGRES_PASSWORD` | new random password, same in `DATABASE_URL` |
| `EMAIL_*`, `DEFAULT_FROM_EMAIL` | SMTP server and the website's own mailbox |
| `DEPLOY_ALERT_RECIPIENTS` | who gets a mail when a deploy fails; empty = only the log |
| `EDITOR_NOTIFICATION_EMAIL` | The editor's address for suggested events and projects; empty = no notification |

Secrets are entered on the server by the maintainer, never passed through
chat, issues or the repo. Put passwords in **single quotes**
(`EMAIL_HOST_PASSWORD='...'`): Docker Compose interpolates `$` in unquoted
values. A password can be written without echoing it, e.g. with
the script under "New secrets".

**Before DNS points to the server**, test over plain HTTP on the IP: set
`SITE_ADDRESS=:80`, leave `REDIRECT_ADDRESSES` empty and add the IP to
`ALLOWED_HOSTS`. Do not set the domain earlier – Caddy would keep failing the
ACME challenge and can hit Let's Encrypt's rate limit for failed validations.
Once the authoritative name servers answer with the new IP, set
`SITE_ADDRESS=<domain>`, remove the IP from `ALLOWED_HOSTS` and recreate the
containers (see "Changing the settings"). Caddy obtains the certificate within
seconds.

The GHCR image must be pullable: make the package public (GitHub → package
settings → visibility) or `docker login ghcr.io` on the server with a
read-only token.

Then check that no placeholder secret is left (the first command must print
`0`), and only then install – PostgreSQL takes its password only when the
database volume is first created:

```bash
grep -c change-me /etc/rooterium/env
bash /root/rooterium/server/setup.sh     # accounts, files, jobs, containers
sudo -u rooterium-run /usr/local/lib/rooterium/manage.sh createsuperuser
```

The last step of `setup.sh` closes the ways the server came with and looks for
others (`server/access/access.sh strip` and `audit`). It stops there, before taking
anything away, until `linard` has logged in with the key and used `sudo` once: do
that and run it again. Remove `/root/rooterium` afterwards: from then on the files
come with section 5.

Check `https://<domain>/`, log in to `/admin/`.

Email (current setup: Hostpoint, `asmtp.mail.hostpoint.ch`, port 587 with
STARTTLS – Hostpoint does not allow 465 for this; PLAIN login; user name =
full mailbox address; sender = the same address). Do not repeat failed logins
many times: providers block accounts or IPs. Test email sending:

```bash
sudo -u rooterium-run /usr/local/lib/rooterium/manage.sh sendtestemail <address>
```

### Changing the settings

The settings in `/etc/rooterium/env` belong to the machine: the maintainer changes
them as `linard` (`sudoedit /etc/rooterium/env`), or a script does through `pam`
that holds no secret. Compose notices changed settings with the next deploy; at
once with `rooterium update`.

### New secrets

`sudo /usr/local/lib/rooterium/renew-secrets.sh`, run by the maintainer in a
terminal (`ssh -t`), makes a new `SECRET_KEY` and a new database password on the
server itself and asks, without showing it, for the password of the mailbox, which
it tries at the mail server first (Enter keeps the present one). If the site does
not answer with the new secrets, the old ones come back. Everyone signs in again
afterwards.

## 4. The site: updates and fixed commands

Updates of the site are **automatic** (ADR 0021): after a merge, CI pushes a new
image (`latest` and `sha-<commit>`), and within a minute the job `auto-update.sh
web` (section 6) notices it and runs `deploy.sh`. Nobody approves it. Check that
the site runs the new commit:

```bash
curl -s https://rooterium.pocketapp.ch/version   # {"commit": "<sha>", "short": "<sha7>"}
```

The commit is baked into the image by CI (`GIT_COMMIT` build arg →
`APP_COMMIT`); locally built images report `dev`.

`claude` runs these commands, exactly as they stand here, without any other
argument (`server/sudo/commands`):

| Command | What it does |
|---|---|
| `rooterium status` | one line of JSON: version, pinned build, running deploy or restore test, failed images, containers, installed state of `server/`, times and sizes of the dumps |
| `rooterium update` | the newest version now; also ends a rollback |
| `rooterium rollback` | the version that was live before; automatic updates of the site stop until `rooterium update` |
| `rooterium restore-test` | section 7 |
| `rooterium logs web`, `rooterium logs caddy`, `rooterium logs db` | the last 2000 lines |

`deploy.sh`, which all of them use:

1. remembers the image of every running container (local tags
   `rooterium-previous:web`, `…:caddy`, `…:db`; list in `deploy-previous`),
2. pulls all images, runs migrations and starts the containers that changed; it
   never fetches anything for the machine,
3. checks the site through Caddy on the server itself: `/version` must report
   the commit of the new web image and the home page must answer (up to
   60 s),
4. on success notes the commit in `live` and removes old images; if a step after
   the pull fails (database start, migration, container start, site check) it
   **rolls back** (below).

A lock makes sure only one deploy runs at a time.

`auto-update.sh` decides like Compose whether an image is new: it compares
the container label `com.docker.compose.image` with
`docker image inspect --platform <os/arch> -f '{{.Id}}' <tag>`, i.e. the
manifest for the server's platform. It does not compare image IDs. With the
containerd image store (Docker 29) the ID is the digest of the
multi-platform index, and a registry can republish the index without
changing the image for this platform. Compose then keeps the container while
the IDs differ forever.

Log of the deploys, automatic ones (silent when nothing changed) and those of the
fixed commands:

```bash
journalctl -t rooterium-update --since "1 week ago"
```

### Automatic rollback and alert mail

If a deploy fails after the pull, `deploy.sh`:

- starts the remembered images again (exactly the state that ran before,
  not another commit) and checks the site again,
- writes the images that failed to `deploy-failed`; `auto-update.sh` does
  not retry them, the next new image from CI is deployed normally,
- mails `DEPLOY_ALERT_RECIPIENTS`, if the settings name any,
  (`manage.py notify_deploy`, sent from the running web container):
  - "Deploy fehlgeschlagen, alte Version wiederhergestellt": the old version
    runs again, the site is up;
  - "DRINGEND: Deploy fehlgeschlagen, Rollback hat nicht geklappt": the site
    is still down, act now (`rooterium status`, `rooterium logs web`);
  - "Deploy fehlgeschlagen: Image-Pull": nothing changed, `docker compose
    pull` failed; the mail contains the last lines of the error message.

  Network outages are mailed too. The same failure
  is mailed only once; a successful deploy clears `deploy-failed` and the
  mail marker `deploy-alert`. Not mailed: a failed pull in the check of
  `auto-update.sh` itself (`compose pull --quiet web`, every minute) is only
  logged (`auto-update: pull failed: …`), and the next run tries again.

Limits: migrations are not rolled back (the old code then runs against the
new schema; migrations should stay backwards compatible).

After an automatic rollback: fix the cause in a PR; its new image is deployed
automatically. To retry the same image, run `rooterium update` (it ignores
`deploy-failed`).

### Rollback by hand

`rooterium rollback` goes back to the version that was live before this one: it pins
the build `sha-<commit>` in the file `pin`, and automatic updates of the site stop
until `rooterium update` takes the pin away. Migrations are not rolled back.

### Small dependency updates

Dependabot PRs that are *small updates* (CLAUDE.md, "Small dependency
updates": patch or minor versions of the same major, only the files that
belong to them, all checks green and not older than 24 hours) are merged
without asking, by the maintainer's automatic update job or by Claude; a new
version is proposed 3 days after its release (`cooldown` in
`.github/dependabot.yml`; security updates at once). Before the merge
`rooterium status` must show a newest backup of less than 24 hours, no running
deploy or restore test and no pinned build. The merge is installed automatically
as above; afterwards:

1. `/version` shows the merge commit;
2. the content of the site is there (the text the uptime check looks for);
3. the log of `web` since the deploy has no new error (`Traceback`,
   `ERROR`, `CRITICAL`, an answer 5xx).

If `deploy.sh` rolled back by itself, the update counts as failed. If check 2 or
3 fails, `rooterium rollback` starts the previous build. Either way the same version
is not installed again and no further update is merged until the cause is solved:
then fix forward or revert the update in a PR and run `rooterium update`.

An update that changes `server/` (an image in `server/app/compose.yaml`) is merged
the same way, but it is live only after a deploy of the machine (section 5); the
job asks for it.

**One-off steps after a deploy** (a command of `manage.py`, files for the media
volume) are listed in the PR and in `docs/STATUS.md`. `claude` has no command for
them: they run through `pam run rooterium` with the maintainer's approval, or by the
maintainer: `sudo -u rooterium-run /usr/local/lib/rooterium/manage.sh <command>`.

### Keeping images and the host up to date

- **App image**: built by CI from `main` with every merge.
- **`caddy:2.11`** and **`postgres:18`**: the daily run of `auto-update.sh`
  pulls them, so Caddy 2.11.x patches and PostgreSQL 18.x minor updates
  are applied automatically (PostgreSQL restarts for a few seconds).
- **Host**: section 6.
- **Dependabot PRs**: new minor/major versions arrive on Mondays; small updates
  are merged without asking (above). PostgreSQL major upgrades need a dump and
  restore (section 7) and are done deliberately.
- **Docker** itself is updated by `unattended-upgrades` too
  (`server/apt/53-docker-updates`); running containers restart with it.
- **Looks at the machine by itself**: `security-agent` (`server/security-agent/`,
  a copy of a shared source) lists once a week what is installed and lets Lynis
  look at the settings of Linux. `security-rights` compares every night what
  `claude` may do with `server/security-rights.toml` and signs the result with
  the host key of the server. Both only read and open no port; the maintainer's
  home network fetches the results with the fixed read commands `security-agent show`
  and `security-rights show`. Results and open points never go into this repository.
- A new right for `claude`, a new key or a new service account goes into
  `server/security-rights.toml` in the same change, and only when the maintainer
  has decided it; otherwise the nightly look reports it.

## 5. The machine: `pam deploy rooterium`

Everything in `server/` is installed by `server/setup.sh`, which runs as root and
only after the maintainer has approved it:

```bash
pam deploy rooterium --reason "what it is for and what it changes"   # main
pam deploy rooterium <commit> --reason "..."                         # another commit, e.g. back
```

- Merging such a change to `main` does not install it. `rooterium status` shows the
  installed state as `tree`; it must be the id of the folder on `main`:
  `git rev-parse origin/main:server`.
- `setup.sh` checks the Compose file and the Caddyfile before it changes anything,
  installs what differs, starts the containers that changed and checks the site.
  If the site does not answer, the files from before come back, and the deploy
  fails. A second run changes nothing.
- Single commands as root (packages, a look at a file): `pam run rooterium`.
- The way back: `pam deploy rooterium <commit before>`.
- Without `pam` the maintainer does the same as `linard` with `sudo`.

**Rehearsal**: `tools/rehearsal/` starts a throwaway server in a container, with
systemd and a Docker of its own; `setup.sh` there runs `server/` as it is in the
working copy and measures how long the site is away, `try.sh` checks what `claude`
may do and what not. Run it before every larger change of `server/`.

The files that are the same on every web server of the maintainer (`setup.sh`,
`access/`, `pam/`, the scripts in `app/`) are copies of a shared source and changed
there first; what belongs to this site is in `server/site.sh`, `app/compose.yaml`,
`app/Caddyfile`, `cron/`, `sudo/commands` and `ssh/01-only-these-users.conf`.

## 6. Scheduled jobs

`server/cron/rooterium`, installed as `/etc/cron.d/rooterium`, all as `rooterium-run`.
Times: Europe/Vienna, the time zone of the server.

| When | What | Log |
|---|---|---|
| every minute | `auto-update.sh web`: a new app image | `journalctl -t rooterium-update` |
| 05:30 | `auto-update.sh`: all images, after a possible reboot | `journalctl -t rooterium-update` |
| 02:00 | `backup.sh`: the dump, before the UpCloud backup (ADR 0008) | `journalctl -t rooterium-backup` |
| 03:00 | `prune_newsletter_signups`: sign-ups not confirmed within 7 days | `journalctl -t rooterium-cron` |

After changing the time zone, `systemctl restart cron`.

Security updates install automatically (`unattended-upgrades`). When one
needs a reboot (kernel), the server reboots at 04:30, after the nightly
jobs; the containers come back by themselves (`restart: unless-stopped`,
Docker enabled at boot). Set in
`/etc/apt/apt.conf.d/52rooterium-reboot`:

```
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-Time "04:30";
```

## 7. Backups and restore

- `backup.sh` writes `/var/lib/rooterium/backups/db-YYYY-MM-DD-HHMMSS.dump`
  (`pg_dump` custom format) and keeps 14 days. Dumps with another name
  (`pre-….dump`, made by hand before a big step) stay. Only the service account
  reads them; their names, times and sizes are visible.
- Uploaded files live in the Docker volume `rooterium_media`; the UpCloud
  backup of the disk covers them.

**Restore test** (changes nothing on the live site): `rooterium restore-test`.

It restores the newest dump into a throwaway PostgreSQL container of the same
image as the live database (no network, at most 256 MB of memory) and
compares the rows of every table with the live database. Left out, because visits
change them: `django_session`, the image renditions (`images_customrendition`,
`wagtailimages_rendition`, made when a page first shows an image in a new
size) and `wagtailadmin_editingsession` (only while an editor has a page
open). Uploaded files are not compared. The container and the temporary files are
removed in every case, also after an error or a time limit. The last line must read
`Restore matches the live database: yes` (exit code 0); differences are
printed above it. Changes made since the dump show up as differences.

Restore a dump into the running database, as the maintainer:

```bash
sudo -u rooterium-run bash -c '. /usr/local/lib/rooterium/common.sh
  compose exec -T db sh -c "pg_restore -U \"\$POSTGRES_USER\" -d \"\$POSTGRES_DB\" --clean --if-exists" \
    < backups/db-YYYY-MM-DD-HHMMSS.dump'
```

## 8. Logs and status

`rooterium status`, `rooterium logs web` (Django and Gunicorn), `rooterium logs caddy`
(access log, TLS), `rooterium logs db`; the jobs and the system: `journalctl`.

## 9. Go-live

1. DNS: point the main domain (and e.g. `www`) to the server; remove old
   `AAAA` records that point elsewhere. Do not touch mail records. If the
   domain is attached to an old web hosting, detach it there first, otherwise
   the provider may reset the records.
2. Wait until the authoritative name servers answer with the new IP (`dig`,
   see section 2).
3. The maintainer changes the settings (section 3) and applies them:

   ```
   SITE_ADDRESS=<domain>
   REDIRECT_ADDRESSES=www.<domain>
   ALLOWED_HOSTS=<domain>
   CSRF_TRUSTED_ORIGINS=https://<domain>
   ROBOTS_TAG=all
   ```

   ```bash
   rooterium update
   ```

4. Check: `https://<domain>/` (200, no `X-Robots-Tag: noindex`), redirects
   (301 to the main address), admin login, forms and email.
5. Record the go-live in `docs/STATUS.md`. Caddy sends HSTS for one year
   (without subdomains) – from now on the domain must stay on HTTPS.
