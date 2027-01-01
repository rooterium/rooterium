#!/bin/bash
# In the throwaway server: the setup before ADR 0021, a checkout in /srv/rooterium with
# jobs of the user deploy. Made-up values, no mail, plain HTTP on the ports 80 and 81.
set -euo pipefail
commit=aa7c881ebec7e293b8979e57a3ed55b44351593a   # the last version of the old setup
userdel -r ubuntu 2>/dev/null || true      # only the image has it
useradd -m -s /bin/bash deploy
usermod -aG sudo,docker deploy
echo "deploy ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/deploy
chmod 440 /etc/sudoers.d/deploy
printf 'PermitRootLogin no\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n' \
    > /etc/ssh/sshd_config.d/00-hardening.conf
ssh-keygen -q -t ed25519 -N "" -f /root/old
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
install -m 600 -o deploy -g deploy /root/old.pub /home/deploy/.ssh/authorized_keys
install -d -m 700 /root/.ssh
install -m 600 /root/old.pub /root/.ssh/authorized_keys
install -d -o deploy -g deploy /srv/rooterium
# shellcheck disable=SC2016 # expanded as deploy
runuser -u deploy -- bash -euc '
    cd /srv/rooterium
    git clone -q https://github.com/rooterium/rooterium.git .
    git checkout -q -B main "$1"
    umask 077
    sed -e "s/^DEBUG=.*/DEBUG=false/" -e "s/^SITE_ADDRESS=.*/SITE_ADDRESS=:80/" \
        -e "s/^REDIRECT_ADDRESSES=.*/REDIRECT_ADDRESSES=:81/" \
        -e "s/^SECRET_KEY=.*/SECRET_KEY=rehearsal-only/" .env.example > .env
    docker compose -f compose.prod.yaml up -d --quiet-pull
    (crontab -l 2>/dev/null; echo "0 2 * * * cd /srv/rooterium && scripts/backup-db.sh 2>&1 | logger -t rooterium-cron") | crontab -
' old "$commit"
sleep 10
# shellcheck disable=SC2016 # expanded as deploy
runuser -u deploy -- bash -euc '
    cd /srv/rooterium
    web() { docker compose -f compose.prod.yaml exec -T web "$@"; }
    web python manage.py migrate --noinput | tail -1
    web sh -c "mkdir -p media/images && head -c 100000 /dev/urandom > media/images/rehearsal.bin"
    docker compose -f compose.prod.yaml restart web
    scripts/backup-db.sh
    cp -p "backups/db-$(date +%F).dump" backups/db-2026-12-20.dump
    cp -p "backups/db-$(date +%F).dump" backups/pre-something-2026-11-26.dump
    ls -l backups'
for _ in $(seq 60); do curl -fsS -m 3 localhost/version && break; sleep 2; done
