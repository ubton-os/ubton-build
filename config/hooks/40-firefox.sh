#!/usr/bin/env bash
# Verify the Firefox packaging landed where we expect it.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

[[ -x /usr/lib/firefox/firefox ]] || {
  echo "Firefox is missing from /usr/lib/firefox" >&2
  exit 1
}
[[ -s /etc/firefox/policies/policies.json ]] || {
  echo "Firefox policy file is missing" >&2
  exit 1
}

if command -v python3 >/dev/null 2>&1; then
  python3 -m json.tool /etc/firefox/policies/policies.json >/dev/null
fi

install -d /usr/lib/firefox/distribution/extensions
if [[ -f /usr/share/ubton/firefox/extensions/uBlock0@raymondhill.net.xpi ]]; then
  cp -f /usr/share/ubton/firefox/extensions/uBlock0@raymondhill.net.xpi \
        /usr/lib/firefox/distribution/extensions/uBlock0@raymondhill.net.xpi
  chmod 0644 /usr/lib/firefox/distribution/extensions/uBlock0@raymondhill.net.xpi
fi

chmod 0755 /usr/local/bin/firefox 2>/dev/null || true

version=$(dpkg-query -W -f='${Version}' firefox 2>/dev/null || echo unknown)
install -d /etc/ubton
printf 'Firefox %s\n' "$version" > /etc/ubton/firefox-version
