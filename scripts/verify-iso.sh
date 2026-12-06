#!/usr/bin/env bash
# ISO verification. Can be called directly or sourced by build.sh.
set -Eeuo pipefail

iso_verify() {
  local iso=$1
  local dir
  dir=$(cd "$(dirname "$iso")" && pwd)
  iso="$dir/$(basename "$iso")"

  echo "[ubton] verifying $(basename "$iso")"
  (cd "$dir" && sha256sum -c "$(basename "$iso").sha256")

  file "$iso" | grep -qi 'ISO 9660' || {
    echo "not an ISO 9660 image" >&2
    exit 1
  }

  if command -v xorriso >/dev/null 2>&1; then
    xorriso -indev "$iso" -find /casper -maxdepth 1 -type f -exec lsdl \; 2>/dev/null \
      | grep -q 'filesystem.squashfs' || {
        echo "casper/filesystem.squashfs not found in ISO" >&2
        exit 1
      }
    xorriso -indev "$iso" -report_el_torito plain 2>/dev/null | grep -qi 'El Torito' || {
      echo "ISO is not El Torito bootable" >&2
      exit 1
    }
  fi

  local size
  size=$(stat -c %s "$iso")
  echo "[ubton] size: $((size / 1024 / 1024)) MiB"
  echo "[ubton] ok"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  iso="${1:-}"
  [[ -n "$iso" ]] || { echo "usage: $0 <iso>" >&2; exit 2; }
  iso_verify "$iso"
fi
