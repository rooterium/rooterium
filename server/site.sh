# shellcheck shell=bash disable=SC2034
# What is different on this web server; server/setup.sh, server/access/access.sh and
# the scripts in server/app/ read it. Installed as /usr/local/lib/rooterium/site.sh.
name=rooterium              # project, Compose project, folders and fixed command
service=rooterium-run       # runs the containers; nobody can log in as it
second=deploy               # the maintainer's key for new servers stays at this account
logs=(web caddy db)         # containers whose log the fixed command shows
# Made-up addresses, to check the Caddyfile.
caddy_test=(SITE_ADDRESS=example.test REDIRECT_ADDRESSES=www.example.test ROBOTS_TAG=all)
# Tables mere visits change: the restore test does not compare them.
restore_skip="images_customrendition wagtailimages_rendition wagtailadmin_editingsession"
