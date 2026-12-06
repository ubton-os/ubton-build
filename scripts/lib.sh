#!/usr/bin/env bash
# Shared helpers. Sourced by build.sh and the build scripts.

log()  { printf '\033[1;36m[ubton]\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[ubton] WARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ubton] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

run() {
  log "+ $*"
  "$@"
}

require_root() {
  [[ ${EUID:-$(id -u)} -eq 0 ]] || die "this step must run as root (use the Docker build, or sudo -E)"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

mount_chroot() {
  local rootfs=$1
  require_root
  install -d "$rootfs/proc" "$rootfs/sys" "$rootfs/dev" "$rootfs/dev/pts"
  if ! mountpoint -q "$rootfs/proc"; then
    mount -t proc proc "$rootfs/proc"
  fi
  if ! mountpoint -q "$rootfs/sys"; then
    mount -t sysfs sysfs "$rootfs/sys"
  fi
  if ! mountpoint -q "$rootfs/dev"; then
    mount --bind /dev "$rootfs/dev"
  fi
  if ! mountpoint -q "$rootfs/dev/pts"; then
    mount -t devpts devpts "$rootfs/dev/pts"
  fi
}

umount_chroot() {
  local rootfs=$1
  [[ ${EUID:-$(id -u)} -eq 0 ]] || return 0
  umount "$rootfs/dev/pts" 2>/dev/null || true
  umount "$rootfs/dev"     2>/dev/null || true
  umount "$rootfs/sys"     2>/dev/null || true
  umount "$rootfs/proc"    2>/dev/null || true
  # Lazy cleanup for anything still busy.
  for m in dev/pts dev sys proc; do
    mountpoint -q "$rootfs/$m" && umount -l "$rootfs/$m" 2>/dev/null || true
  done
  return 0
}

in_chroot() {
  local rootfs=$1
  shift
  chroot "$rootfs" env \
    DEBIAN_FRONTEND=noninteractive \
    APT_LISTCHANGES_FRONTEND=none \
    LC_ALL=C \
    LANG=C \
    HOME=/root \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    UBTON_VERSION="${UBTON_VERSION:-}" \
    UBTON_RELEASE="${UBTON_RELEASE:-}" \
    UBTON_CODENAME="${UBTON_CODENAME:-}" \
    UBTON_LIVE_USER="${UBTON_LIVE_USER:-ubton}" \
    UBTON_LIVE_FULLNAME="${UBTON_LIVE_FULLNAME:-Ubton Live User}" \
    UBTON_LIVE_HOST="${UBTON_LIVE_HOST:-ubton}" \
    UBTON_LOCALE="${UBTON_LOCALE:-en_US.UTF-8}" \
    UBTON_KEYBOARD="${UBTON_KEYBOARD:-us}" \
    UBTON_TIMEZONE="${UBTON_TIMEZONE:-Etc/UTC}" \
    "$@"
}

file_size() {
  du -sh "$1" 2>/dev/null | cut -f1 || true
}

verify_sha256() {
  local file=$1
  (cd "$(dirname "$file")" && sha256sum -c "$(basename "$file").sha256")
}
