#!/usr/bin/env bash
# Identity, locale, keyboard and live-session basics.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive
: "${UBTON_LIVE_USER:?}"
: "${UBTON_LIVE_FULLNAME:?}"
: "${UBTON_LIVE_HOST:?}"
: "${UBTON_LOCALE:?}"
: "${UBTON_KEYBOARD:?}"
: "${UBTON_TIMEZONE:?}"

printf '%s\n' "$UBTON_LIVE_HOST" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1       localhost
127.0.1.1       $UBTON_LIVE_HOST
::1             localhost ip6-localhost ip6-loopback
ff02::1         ip6-allnodes
ff02::2         ip6-allrouters
EOF

ln -snf "/usr/share/zoneinfo/$UBTON_TIMEZONE" /etc/localtime
printf '%s\n' "$UBTON_TIMEZONE" > /etc/timezone

printf '%s UTF-8\n' "$UBTON_LOCALE" > /etc/locale.gen
locale-gen
printf 'LANG=%s\n' "$UBTON_LOCALE" > /etc/default/locale

cat > /etc/default/keyboard <<EOF
XKBMODEL="pc105"
XKBLAYOUT="$UBTON_KEYBOARD"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF

# Casper uses this to build the live user. FLAVOUR stops casper from renaming
# the user and host after the ISO label.
cat > /etc/casper.conf <<EOF
export USERNAME="$UBTON_LIVE_USER"
export USERFULLNAME="$UBTON_LIVE_FULLNAME"
export HOST="$UBTON_LIVE_HOST"
export BUILD_SYSTEM="Ubton OS"
export FLAVOUR="ubton"
EOF

install -d /etc/ubton
printf 'live\n' > /etc/ubton/live

# No advertising in the message of the day.
rm -f /etc/update-motd.d/*
cat > /etc/motd <<EOF

  Ubton OS $UBTON_VERSION ($UBTON_CODENAME)
  Lean by design. Ubuntu by nature.

  Documentation : https://github.com/ubton-os/ubton
  Install       : use the Install icon, or run: ubton-installer
  Support       : https://github.com/ubton-os/ubton/issues

EOF
chmod 0644 /etc/motd

systemctl set-default graphical.target
systemctl enable systemd-timesyncd.service 2>/dev/null || true
systemctl enable systemd-resolved.service 2>/dev/null || true
