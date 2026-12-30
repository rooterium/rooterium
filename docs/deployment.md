# Deployment and operations

How the production server runs https://rooterium.pocketapp.ch (test
phase; server `deploy@80.47.231.164`). Architecture and rationale:
[`architecture.md`](architecture.md), ADRs 0005–0008. Placeholders in
examples: `<server-ip>`, `<domain>`.

## Overview

- UpCloud server, Ubuntu 26.04 LTS, Docker Engine with the Compose plugin.
- Repo checkout in `/srv/rooterium` (public repo, no credentials
  needed). It provides `compose.prod.yaml`, `deploy/Caddyfile` and the
  scripts; the app itself comes as an image from GHCR.
- `.env` in `/srv/rooterium` holds all secrets (mode `600`, never
  committed).
- Containers: `db` (PostgreSQL 18), `web` (Gunicorn), `caddy` (HTTPS).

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

# Admin user with SSH key login (copies root's authorized_keys).
# No password, so sudo without password – the docker group is
# root-equivalent anyway.
adduser --disabled-password --gecos "" deploy
usermod -aG sudo deploy
echo "deploy ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/deploy && chmod 440 /etc/sudoers.d/deploy
rsync --archive --chown=deploy:deploy ~/.ssh /home/deploy
```

Docker publishes ports past `ufw`; only Caddy publishes ports (80/443), so
this is fine – never publish the database or `web`.

SSH hardening: first check that `ssh deploy@<server-ip>` and `sudo -n true`
work in a second session. Then create
`/etc/ssh/sshd_config.d/00-hardening.conf` (the `00-` prefix matters: sshd
uses the first value it reads, and `50-cloud-init.conf` may enable
passwords), run `sshd -t && systemctl reload ssh` and verify with `sshd -T`:

```
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
```

From now on log in as `deploy`. Install Docker Engine from Docker's apt
repository (docs.docker.com, "Install Docker Engine on Ubuntu"), then
`usermod -aG docker deploy` and limit container log size in
`/etc/docker/daemon.json`, then `systemctl restart docker`:

```json
{
  "log-driver": "json-file",
  "log-opts": {"max-size": "10m", "max-file": "5"}
}
```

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

As `deploy`:

```bash
sudo mkdir -p /srv/rooterium && sudo chown deploy:deploy /srv/rooterium
git clone https://github.com/rooterium/rooterium.git /srv/rooterium
cd /srv/rooterium
cp .env.example .env && chmod 600 .env
```

Edit `.env` for production:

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
| `EDITOR_NOTIFICATION_EMAIL` | The editor's address for suggested events and projects; empty = no notification |

Secrets are entered on the server by the maintainer, never passed through
chat, issues or the repo. Put passwords in **single quotes**
(`EMAIL_HOST_PASSWORD='...'`): Docker Compose interpolates `$` in unquoted
values. A password can be written without echoing it, e.g. with
`read -rsp "Passwort: " PW` and a small script that updates `.env`.

**Before DNS points to the server**, test over plain HTTP on the IP: set
`SITE_ADDRESS=:80`, leave `REDIRECT_ADDRESSES` empty and add the IP to
`ALLOWED_HOSTS`. Do not set the domain earlier – Caddy would keep failing the
ACME challenge and can hit Let's Encrypt's rate limit for failed validations.
Once the authoritative name servers answer with the new IP, set
`SITE_ADDRESS=<domain>`, remove the IP from `ALLOWED_HOSTS` and recreate the
containers (see "Changing `.env`"). Caddy obtains the certificate within
seconds.

The GHCR image must be pullable: make the package public (GitHub → package
settings → visibility) or `docker login ghcr.io` on the server with a
read-only token.

Then check that no placeholder secret is left (must print `0`), and
only then deploy – PostgreSQL takes its password only when the database
volume is first created:

```bash
grep -c change-me .env
scripts/deploy.sh
docker compose -f compose.prod.yaml exec web python manage.py createsuperuser
```

Check `https://<domain>/`, log in to `/admin/`.

Email (current setup: Hostpoint, `asmtp.mail.hostpoint.ch`, port 587 with
STARTTLS – Hostpoint does not allow 465 for this; PLAIN login; user name =
full mailbox address; sender = the same address). Two helpers live in
`deploy`'s home directory on the server, not in the repo:

- `ssh -t deploy@80.47.231.164 ~/test-smtp-login.sh` – one SMTP login with a
  hidden password, sends nothing, prints "accepted" or "refused";
- `ssh -t deploy@80.47.231.164 ~/set-mail-password.sh` – writes a new
  `EMAIL_HOST_PASSWORD` into `.env` without showing it; then recreate `web`.

Do not repeat failed logins many times: providers block accounts or IPs.
Test email sending:

```bash
docker compose -f compose.prod.yaml exec -T web python manage.py sendtestemail <address>
```

### Changing `.env`

`docker compose up -d` does not notice changes inside `.env`. Recreate the
affected containers:

```bash
docker compose -f compose.prod.yaml up -d --force-recreate web    # Django settings
docker compose -f compose.prod.yaml up -d --force-recreate caddy  # SITE_ADDRESS, ROBOTS_TAG
```

## 4. Deploying updates

After a PR is merged, CI pushes a new image (`latest` and `sha-<commit>`).
Wait until the CI run for the merge commit has pushed it
(`gh run list --branch main --limit 1`), otherwise `latest` is still the
previous build. Then:

```bash
ssh deploy@80.47.231.164 'cd /srv/rooterium && scripts/deploy.sh'
curl -s https://rooterium.pocketapp.ch/version   # {"commit": "<sha>", "short": "<sha7>"}
```

The commit is baked into the image by CI (`GIT_COMMIT` build arg →
`APP_COMMIT`); locally built images report `dev`.

`scripts/deploy.sh` (after the model of the vrobot server):

1. remembers the image of every running container (local tags
   `rooterium-previous:<service>`, list in `.deploy-previous`),
2. pulls the repo and the images, runs migrations and starts the containers
   whose image changed,
3. checks the site through Caddy on the server itself: `/version` must report
   the commit of the new web image and the home page must answer (up to
   60 s),
4. on success removes old images; if a step after the pull fails (database
   start, migration, container start, site check) it **rolls back**: it
   starts the remembered images again (exactly the state that ran before),
   checks the site again, writes the failed images to `.deploy-failed` and
   exits with 1. A failed `git pull` or image pull changes nothing.

A lock (`/tmp/rooterium-deploy.lock`) makes sure only one deploy runs at a
time. `scripts/deploy.sh --rollback` goes back to the images that ran before
the last deploy (all services, also Caddy), then checks the site.

**Rollback test** (repeat after changes to `deploy.sh`): build a
deliberately broken image from the running one and deploy it without
pulling:

```bash
cd /srv/rooterium
printf 'FROM ghcr.io/rooterium/rooterium:latest\nENV APP_COMMIT=rollback-test\nCMD ["sleep", "infinity"]\n' |
  docker build -t ghcr.io/rooterium/rooterium:rollback-test -
IMAGE_TAG=rollback-test DEPLOY_NO_PULL=1 scripts/deploy.sh   # ~1–2 min, exit 1
curl -s https://rooterium.pocketapp.ch/version     # previous commit, site up
cat .deploy-failed                 # the broken image
docker rmi ghcr.io/rooterium/rooterium:rollback-test
```

The site is away for up to about 90 s during the test (the failed check
and the rollback). Done on 2026-12-30: site away 80 s, then the previous
commit again; the normal deploy afterwards 9 s. `scripts/deploy.sh
--rollback` was tested the same day after a normal deploy: back to the
previous commit in 10 s, the site away about 3 s; forward again in 15 s.

### Small dependency updates

Dependabot PRs that are *small updates* (CLAUDE.md, "Small dependency
updates": patch or minor versions of the same major, only the files that
belong to them, all checks green and not older than 24 hours) are merged
without asking, by the maintainer's automatic update job or by Claude; a new
version is proposed 3 days after its release (`cooldown` in
`.github/dependabot.yml`; security updates at once). Before the merge the
newest backup (`backups/db-*.dump`) must be less than 24 hours old and no deploy or
restore test (lock on `backups/`) may be running. After the merge and the
image from CI, `scripts/deploy.sh` installs it; afterwards:

1. `/version` shows the merge commit;
2. the content of the site is there (the text the uptime check looks for);
3. the log of `web` since the deploy has no new error (`Traceback`,
   `ERROR`, `CRITICAL`, an answer 5xx).

If `scripts/deploy.sh` rolled back by itself, the update counts as failed;
if check 2 or 3 fails, `scripts/deploy.sh --rollback` starts the previous
images again. Either way the same version is not installed again and no
further update is merged until the cause is solved: then fix forward or
revert the update in a PR and deploy as usual.

**One-off steps after a deploy** are listed in the PR and in
`docs/STATUS.md`. For the temple redesign (models from milestone T2, run once at the T6
deploy, after `scripts/deploy.sh` has run the migrations):

```bash
ssh deploy@80.47.231.164 'cd /srv/rooterium && docker compose -f compose.prod.yaml exec -T web python manage.py restructure_sections'
ssh deploy@80.47.231.164 'cd /srv/rooterium && docker compose -f compose.prod.yaml exec -T web python manage.py load_example_content --allow-production'
# temple images and videos: copy the web versions into the media volume, then load them
scp -r design/temple/web deploy@80.47.231.164:/tmp/temple-web
ssh deploy@80.47.231.164 'cd /srv/rooterium && docker compose -f compose.prod.yaml cp /tmp/temple-web web:/tmp/temple-web && docker compose -f compose.prod.yaml exec -T web python manage.py load_temple_assets /tmp/temple-web --allow-production'
```

**Rollback** to an earlier build: set `IMAGE_TAG=sha-<commit>` in `.env` and
run `scripts/deploy.sh` again (set it back to `latest` afterwards). Migrations
are not rolled back automatically.

## 5. Scheduled jobs

`crontab -e` as `deploy`:

```cron
# Rooterium (docs/deployment.md, section 5). Times: Europe/Vienna.
# Output goes to the journal: journalctl -t rooterium-cron
# Database dump before the UpCloud backup, nightly 02:00
0 2 * * * cd /srv/rooterium && scripts/backup-db.sh 2>&1 | logger -t rooterium-cron
# Delete newsletter sign-ups not confirmed within 7 days, nightly 03:00
0 3 * * * cd /srv/rooterium && docker compose -f compose.prod.yaml exec -T web python manage.py prune_newsletter_signups 2>&1 | logger -t rooterium-cron
```

The server has no mail transport, so cron output goes to the journal
(`journalctl -t rooterium-cron`) instead of being lost. Add
project-specific jobs here and in `docs/STATUS.md`. After changing the time
zone, `systemctl restart cron`. Schedule the UpCloud backup after the dump
(ADR 0008).

Security updates install automatically (`unattended-upgrades`). When one
needs a reboot (kernel), the server reboots at 04:30, after the nightly
jobs; the containers come back by themselves (`restart: unless-stopped`,
Docker enabled at boot). Set in
`/etc/apt/apt.conf.d/52rooterium-reboot`:

```
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-Time "04:30";
```

## 6. Backups and restore

- `scripts/backup-db.sh` writes `backups/db-YYYY-MM-DD.dump`
  (`pg_dump` custom format) and keeps 14 days (`KEEP_DAYS`).
- Uploaded files live in the Docker volume `<project>_media`; the UpCloud
  backup of the disk covers them.

**Restore test** (changes nothing on the live site):

```bash
cd /srv/rooterium && scripts/test-restore.sh   # newest dump; or give a dump as argument
```

It restores the dump into a throwaway PostgreSQL container of the same
image as the live database (no network, at most 256 MB of memory) and
compares the rows of every table with the live database. Left out, because visits change them:
`django_session`, the image renditions (`images_customrendition`,
`wagtailimages_rendition`, made when a page first shows an image in a new
size) and `wagtailadmin_editingsession` (only while an editor has a page
open).
Uploaded images and documents are not in the dump and not compared. The container and the temporary files are removed in every case,
also after an error, Ctrl-C or a lost connection. The last line must read
`Restore matches the live database: yes` (exit code 0); differences are
printed above it. Changes made since the dump show up as differences.
Tested on 2026-12-30: 58 tables, 970 rows, about 5 s; a truncated dump and a dump with one row
less were both reported.

Restore a dump into the running database:

```bash
docker compose -f compose.prod.yaml exec -T db \
  sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists' \
  < backups/db-YYYY-MM-DD.dump
```

## 7. Logs and status

```bash
docker compose -f compose.prod.yaml ps
docker compose -f compose.prod.yaml logs --tail 100 web    # Django/Gunicorn
docker compose -f compose.prod.yaml logs --tail 100 caddy  # access log, TLS
```

## 8. Go-live

1. DNS: point the main domain (and e.g. `www`) to the server; remove old
   `AAAA` records that point elsewhere. Do not touch mail records. If the
   domain is attached to an old web hosting, detach it there first, otherwise
   the provider may reset the records.
2. Wait until the authoritative name servers answer with the new IP (`dig`,
   see section 2).
3. Update `.env` and deploy:

   ```
   SITE_ADDRESS=<domain>
   REDIRECT_ADDRESSES=www.<domain>
   ALLOWED_HOSTS=<domain>
   CSRF_TRUSTED_ORIGINS=https://<domain>
   ROBOTS_TAG=all
   ```

   ```bash
   scripts/deploy.sh   # recreates web and caddy with the new .env
   ```

4. Check: `https://<domain>/` (200, no `X-Robots-Tag: noindex`), redirects
   (301 to the main address), admin login, forms and email.
5. Record the go-live in `docs/STATUS.md`. Caddy sends HSTS for one year
   (without subdomains) – from now on the domain must stay on HTTPS.
