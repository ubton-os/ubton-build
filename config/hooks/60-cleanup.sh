#!/usr/bin/env bash
# Strip build-time state from the image.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

# Local package repository and its source entry are build-time only.
rm -rf /srv/ubton-repo
rm -f /etc/apt/sources.list.d/ubton-local.list
rm -f /etc/apt/apt.conf.d/99ubton

apt-get clean
rm -rf /var/lib/apt/lists/*
rm -rf /var/cache/apt/archives/*.deb
rm -rf /var/cache/apt/*.bin
rm -rf /var/cache/debconf/*.dat-old
rm -rf /var/cache/apt /var/cache/man /var/cache/packagekit
rm -rf /var/tmp/*
rm -rf /tmp/*

find /var/log -type f -delete 2>/dev/null || true
rm -rf /var/log/journal/* 2>/dev/null || true

rm -rf /root/.cache /root/.config /root/.local /root/.mozilla /root/.wget-hsts
rm -rf /home/* 2>/dev/null || true

rm -f /etc/ssh/ssh_host_* 2>/dev/null || true
rm -f /root/.bash_history /root/.nano_history /root/.lesshst
: > /etc/machine-id
rm -f /var/lib/dbus/machine-id

# systemd-resolved owns this on the installed system.
rm -f /etc/resolv.conf
ln -s ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

# Build metadata stays; user-facing caches do not.
find /var/lib/apt -maxdepth 1 -name '*.bin' -delete 2>/dev/null || true
rm -rf /var/lib/command-not-found 2>/dev/null || true

# A clean first boot for the live user.
rm -rf /etc/skel/.cache /etc/skel/.local/share/Trash 2>/dev/null || true
