#!/usr/bin/env bash
# Fail the build if the image is not what we think it is.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

dpkg --audit
apt-get check >/dev/null

for cmd in icewm tint2 pcmanfm lxterminal lightdm firefox calamares yad; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "missing required command: $cmd" >&2
    exit 1
  }
done

for pkg in firefox icewm calamares casper; do
  dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed' || {
    echo "package not installed: $pkg" >&2
    exit 1
  }
done

if dpkg-query -W -f='${Status}' snapd 2>/dev/null | grep -q 'install ok installed'; then
  echo "snapd must not be installed" >&2
  exit 1
fi

grep -q '^ID=ubton$' /etc/os-release || {
  echo "os-release is not Ubton" >&2
  cat /etc/os-release >&2
  exit 1
}

test -s /etc/firefox/policies/policies.json
test -d /usr/lib/firefox/distribution/extensions
test -s /boot/grub/themes/ubton/theme.txt || true

# A final package count and disk usage goes into the build info.
install -d /etc/ubton
packages=$(dpkg-query -W -f='${Package}\n' | wc -l)
disk=$(du -sh / 2>/dev/null | cut -f1 || echo unknown)
{
  echo "UBTON_PACKAGE_COUNT=\"$packages\""
  echo "UBTON_ROOTFS_SIZE=\"$disk\""
} >> /etc/ubton/build-info

ldconfig
