#!/usr/bin/env bash
# Calamares wiring and live-only helpers.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

[[ -x /usr/bin/calamares ]] || {
  echo "Calamares is missing" >&2
  exit 1
}
[[ -s /etc/calamares/settings.conf ]] || {
  echo "Calamares settings.conf is missing" >&2
  exit 1
}
[[ -d /etc/calamares/branding/ubton ]] || {
  echo "Calamares branding is missing" >&2
  exit 1
}
[[ -x /usr/lib/ubton/postinstall ]] || {
  echo "Calamares post-install script is missing" >&2
  exit 1
}

chmod 0755 /usr/bin/ubton-installer /usr/lib/ubton/postinstall
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications || true

# Calamares needs a working polkit agent in the live session; ubton-desktop
# starts lxpolkit. Fail the build if the launcher is missing.
[[ -x /usr/bin/ubton-installer ]] || {
  echo "ubton-installer launcher is missing" >&2
  exit 1
}
