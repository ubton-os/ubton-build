#!/usr/bin/env bash
#
# Ubton OS build entry point.
#
# Host mode: prepares a pinned container and runs this script inside it.
# Container mode: builds packages, rootfs and ISO.
#
set -Eeuo pipefail

BUILD_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/dev/null
source "$BUILD_DIR/config/build.conf"
# shellcheck source=/dev/null
source "$BUILD_DIR/scripts/lib.sh"

CMD="${1:-all}"

WORK_DIR="${UBTON_WORK_DIR:-$BUILD_DIR/.work}"
OUT_DIR="${UBTON_OUT_DIR:-$BUILD_DIR/out}"
ROOTFS="$WORK_DIR/rootfs"
ISO_TREE="$WORK_DIR/iso"
PKG_REPO="$WORK_DIR/repo"
LOG_DIR="$WORK_DIR/logs"
ISO_PATH="$OUT_DIR/$UBTON_ISO_NAME"

if [[ -n "${UBTON_COMPONENTS_DIR:-}" ]]; then
  COMPONENTS_DIR="$UBTON_COMPONENTS_DIR"
elif [[ -d "$BUILD_DIR/../ubton-desktop" ]]; then
  COMPONENTS_DIR=$(cd "$BUILD_DIR/.." && pwd)
else
  COMPONENTS_DIR="$BUILD_DIR/.components"
fi

cleanup() {
  if [[ -d "${ROOTFS:-}" ]]; then
    umount_chroot "$ROOTFS" || true
  fi
}
trap cleanup EXIT

case "$CMD" in
  clean)
    log "removing build artifacts"
    rm -rf "$WORK_DIR" "$OUT_DIR"
    exit 0
    ;;
  test)
    [[ -f "$ISO_PATH" ]] || die "ISO not found: $ISO_PATH (run ./build.sh first)"
    exec "$BUILD_DIR/scripts/test-iso.sh" "$ISO_PATH"
    ;;
  test-gui)
    [[ -f "$ISO_PATH" ]] || die "ISO not found: $ISO_PATH (run ./build.sh first)"
    exec "$BUILD_DIR/scripts/test-iso.sh" "$ISO_PATH" --gui
    ;;
  verify)
    [[ -f "$ISO_PATH" ]] || die "ISO not found: $ISO_PATH (run ./build.sh first)"
    exec "$BUILD_DIR/scripts/verify-iso.sh" "$ISO_PATH"
    ;;
esac

# Host mode: do everything except test/verify/clean inside Docker.
if [[ "${UBTON_IN_DOCKER:-0}" != "1" && "${UBTON_NO_DOCKER:-0}" != "1" ]]; then
  exec "$BUILD_DIR/scripts/docker-run.sh" "$@"
fi

if [[ "${UBTON_NO_DOCKER:-0}" == "1" ]]; then
  require_root
  for c in debootstrap mksquashfs xorriso grub-mkrescue dpkg-deb dpkg-scanpackages; do
    require_cmd "$c"
  done
fi

mkdir -p "$WORK_DIR" "$OUT_DIR" "$LOG_DIR"

# ---------------------------------------------------------------------------
# Components
# ---------------------------------------------------------------------------

check_components() {
  local missing=0
  for comp in ubton-desktop ubton-firefox ubton-installer ubton-packages; do
    if [[ ! -d "$COMPONENTS_DIR/$comp" ]]; then
      warn "missing component: $COMPONENTS_DIR/$comp"
      missing=1
    fi
  done
  if [[ $missing -eq 1 ]]; then
    log "fetching components at the refs in components.yaml"
    UBTON_COMPONENTS_DIR="$COMPONENTS_DIR" "$BUILD_DIR/scripts/fetch-components.sh"
  fi
  for comp in ubton-desktop ubton-firefox ubton-installer ubton-packages; do
    [[ -d "$COMPONENTS_DIR/$comp" ]] || die "component not available: $comp"
  done
}

# ---------------------------------------------------------------------------
# Packages
# ---------------------------------------------------------------------------

build_packages() {
  check_components
  log "building Ubton packages $UBTON_VERSION"
  rm -rf "$PKG_REPO"
  mkdir -p "$PKG_REPO/pool"
  "$COMPONENTS_DIR/ubton-packages/scripts/build-debs.sh" \
    --output "$PKG_REPO/pool" \
    --version "$UBTON_VERSION" \
    --codename "$UBTON_CODENAME" \
    --maintainer "Ubton OS Developers <jigneshshukla212@gmail.com>"
  (
    cd "$PKG_REPO"
    dpkg-scanpackages -m pool /dev/null > Packages
    gzip -9c Packages > Packages.gz
  )
  local count
  count=$(find "$PKG_REPO/pool" -name '*.deb' | wc -l)
  log "built $count packages"
  [[ $count -gt 0 ]] || die "no .deb packages were built"
}

# ---------------------------------------------------------------------------
# Root filesystem
# ---------------------------------------------------------------------------

build_rootfs() {
  check_components
  [[ -f "$PKG_REPO/Packages" ]] || build_packages
  # shellcheck source=/dev/null
  source "$BUILD_DIR/scripts/rootfs.sh"
  rootfs_build "$ROOTFS"
}

# ---------------------------------------------------------------------------
# ISO
# ---------------------------------------------------------------------------

build_iso() {
  [[ -d "$ROOTFS" ]] || die "rootfs not found: $ROOTFS (run ./build.sh rootfs)"
  # shellcheck source=/dev/null
  source "$BUILD_DIR/scripts/iso.sh"
  iso_build "$ROOTFS" "$ISO_TREE" "$ISO_PATH"
}

verify_iso() {
  [[ -f "$ISO_PATH" ]] || die "ISO not found: $ISO_PATH"
  # shellcheck source=/dev/null
  source "$BUILD_DIR/scripts/verify-iso.sh"
  iso_verify "$ISO_PATH"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

case "$CMD" in
  packages)
    build_packages
    ;;
  rootfs)
    build_rootfs
    ;;
  iso)
    build_iso
    ;;
  all)
    build_packages
    build_rootfs
    build_iso
    verify_iso
    ;;
  shell)
    [[ -d "$ROOTFS" ]] || die "rootfs not found: $ROOTFS"
    mount_chroot "$ROOTFS"
    log "entering rootfs shell; type 'exit' to return"
    in_chroot "$ROOTFS" /bin/bash || true
    umount_chroot "$ROOTFS"
    ;;
  *)
    cat >&2 <<EOF
Usage: $0 [all|packages|rootfs|iso|shell|test|verify|clean]

Environment overrides: see config/build.conf.
EOF
    exit 2
    ;;
esac
