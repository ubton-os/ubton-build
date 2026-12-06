#!/usr/bin/env bash
# Root filesystem construction. Sourced by build.sh.
set -Eeuo pipefail

rootfs_bootstrap() {
  local rootfs=$1
  log "bootstrapping Ubuntu $UBUNTU_SUITE ($UBTON_ARCH)"

  if [[ "${UBTON_USE_BASE_TARBALL:-0}" == "1" ]]; then
    local point=${UBUNTU_POINT_VERSION:-$UBUNTU_BASE_VERSION}
    local tarball="$WORK_DIR/ubuntu-base-${point}-base-${UBTON_ARCH}.tar.gz"
    local url="https://cdimage.ubuntu.com/ubuntu-base/releases/${point}/release/ubuntu-base-${point}-base-${UBTON_ARCH}.tar.gz"
    if [[ ! -s "$tarball" ]]; then
      log "downloading $url"
      curl -fL --retry 4 --retry-delay 3 -o "$tarball.part" "$url"
      mv "$tarball.part" "$tarball"
    fi
    log "extracting Ubuntu Base $point"
    tar --numeric-owner -xzf "$tarball" -C "$rootfs"
  else
    local components_csv=${UBUNTU_COMPONENTS// /,}
    local attempt
    for attempt in 1 2 3; do
      # debootstrap does not retry the Release file, and the archive drops
      # connections under load. Start each attempt from a clean directory.
      rm -rf "$rootfs"
      install -d "$rootfs"
      if debootstrap \
          --arch="$UBTON_ARCH" \
          --variant=minbase \
          --components="$components_csv" \
          --include=ca-certificates,gnupg,curl \
          "$UBUNTU_SUITE" "$rootfs" "$UBUNTU_MIRROR"; then
        break
      fi
      warn "debootstrap attempt $attempt failed"
      [[ "$attempt" -eq 3 ]] && die "debootstrap failed after 3 attempts"
      sleep 10
    done
  fi

  # The container's resolver is replaced by systemd-resolved on the target.
  rm -f "$rootfs/etc/resolv.conf"
  cat /etc/resolv.conf > "$rootfs/etc/resolv.conf"
  install -d "$rootfs/proc" "$rootfs/sys" "$rootfs/dev" "$rootfs/run" "$rootfs/tmp"
  chmod 1777 "$rootfs/tmp"
}

rootfs_apt_config() {
  local rootfs=$1
  log "configuring apt"

  install -d "$rootfs/etc/apt/sources.list.d" "$rootfs/etc/apt/preferences.d" "$rootfs/etc/apt/keyrings"
  rm -f "$rootfs"/etc/apt/sources.list.d/*

  sed -e "s|@UBUNTU_MIRROR@|$UBUNTU_MIRROR|g" \
      -e "s|@UBUNTU_SUITE@|$UBUNTU_SUITE|g" \
      -e "s|@UBUNTU_COMPONENTS@|$UBUNTU_COMPONENTS|g" \
      "$BUILD_DIR/config/apt/sources.list" > "$rootfs/etc/apt/sources.list"

  install -m 0644 "$BUILD_DIR/config/apt/ubton.conf" "$rootfs/etc/apt/apt.conf.d/99ubton"
  install -m 0644 "$BUILD_DIR/config/apt/mozilla.pref" "$rootfs/etc/apt/preferences.d/mozilla.pref"
}

rootfs_add_repos() {
  local rootfs=$1
  local key_sha=${UBTON_MOZILLA_KEY_SHA256:-3ecc63922b7795eb23fdc449ff9396f9114cb3cf186d6f5b53ad4cc3ebfbb11f}
  log "adding Mozilla and local package repositories"

  curl -fsSL --retry 4 --retry-delay 3 \
    https://packages.mozilla.org/apt/repo-signing-key.gpg \
    -o "$rootfs/etc/apt/keyrings/packages.mozilla.org.asc"
  echo "$key_sha  $rootfs/etc/apt/keyrings/packages.mozilla.org.asc" | sha256sum -c - >/dev/null \
    || die "Mozilla repository key checksum mismatch"
  chmod 0644 "$rootfs/etc/apt/keyrings/packages.mozilla.org.asc"

  cat > "$rootfs/etc/apt/sources.list.d/mozilla.list" <<'EOF'
deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main
EOF

  rm -rf "$rootfs/srv/ubton-repo"
  install -d "$rootfs/srv/ubton-repo"
  cp -a "$PKG_REPO/." "$rootfs/srv/ubton-repo/"
  chmod -R a+rX "$rootfs/srv/ubton-repo"
  cat > "$rootfs/etc/apt/sources.list.d/ubton-local.list" <<'EOF'
deb [trusted=yes] file:/srv/ubton-repo ./
EOF
}

rootfs_install() {
  local rootfs=$1
  local -a packages
  mapfile -t packages < <(
    grep -hvE '^[[:space:]]*(#|$)' "$BUILD_DIR"/config/packages/*.list \
      | sed -e 's/[[:space:]]*#.*$//' -e 's/[[:space:]]//g' \
      | awk 'NF' | sort -u
  )
  log "installing ${#packages[@]} package names"
  in_chroot "$rootfs" apt-get install -y --no-install-recommends "${packages[@]}"

  # The live metapackage is removed by the installer. Mark the installed
  # profile manual so an autoremove cannot take the desktop with it.
  in_chroot "$rootfs" apt-mark manual \
    ubton-meta ubton-base-files ubton-tweaks ubton-desktop ubton-firefox \
    >/dev/null 2>&1 || true

  log "removing packages that do not belong in Ubton"
  local p
  for p in snapd apport whoopsie popularity-contest ubuntu-report; do
    if in_chroot "$rootfs" dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed'; then
      in_chroot "$rootfs" apt-get purge -y "$p" || true
    fi
  done
  in_chroot "$rootfs" apt-get autoremove --purge -y || true
  in_chroot "$rootfs" apt-get check

  if in_chroot "$rootfs" dpkg-query -W -f='${Status}' snapd 2>/dev/null | grep -q 'install ok installed'; then
    die "snapd is still installed"
  fi
}

rootfs_overlay() {
  local rootfs=$1
  log "applying overlays"

  if [[ -d "$BUILD_DIR/config/overlay" ]]; then
    cp -a "$BUILD_DIR/config/overlay/." "$rootfs/"
  fi
  local comp
  for comp in ubton-desktop ubton-firefox ubton-installer; do
    if [[ -d "$COMPONENTS_DIR/$comp/overlay" ]]; then
      log "overlay: $comp"
      cp -a "$COMPONENTS_DIR/$comp/overlay/." "$rootfs/"
    fi
  done
  chown -R root:root "$rootfs/etc" "$rootfs/usr" 2>/dev/null || true
}

rootfs_hooks() {
  local rootfs=$1 hook
  for hook in "$BUILD_DIR"/config/hooks/*.sh; do
    [[ -e "$hook" ]] || continue
    log "hook: $(basename "$hook")"
    install -m 0755 "$hook" "$rootfs/tmp/ubton-hook.sh"
    in_chroot "$rootfs" /tmp/ubton-hook.sh
    rm -f "$rootfs/tmp/ubton-hook.sh"
  done
}

rootfs_manifest() {
  local rootfs=$1
  log "recording package manifest"
  in_chroot "$rootfs" dpkg-query -W -f='${Package}\t${Version}\n' \
    | sort > "$WORK_DIR/manifest.tsv"

  install -d "$rootfs/etc/ubton"
  cat > "$rootfs/etc/ubton/build-info" <<EOF
UBTON_VERSION="$UBTON_VERSION"
UBTON_RELEASE="$UBTON_RELEASE"
UBTON_CODENAME="$UBTON_CODENAME"
UBTON_BASE="Ubuntu $UBUNTU_SERIES LTS ($UBUNTU_SUITE)"
UBTON_BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
UBTON_PACKAGE_COUNT="$(wc -l < "$WORK_DIR/manifest.tsv")"
UBTON_ARCH="$UBTON_ARCH"
EOF
  chmod 0644 "$rootfs/etc/ubton/build-info"
}

rootfs_build() {
  local rootfs=$1
  require_root
  log "building rootfs at $rootfs"
  rm -rf "$rootfs"
  install -d "$rootfs"

  rootfs_bootstrap "$rootfs"
  rootfs_apt_config "$rootfs"
  mount_chroot "$rootfs"
  in_chroot "$rootfs" apt-get update
  in_chroot "$rootfs" apt-get install -y --no-install-recommends ca-certificates gnupg curl
  rootfs_add_repos "$rootfs"
  in_chroot "$rootfs" apt-get update
  rootfs_install "$rootfs"
  rootfs_overlay "$rootfs"
  in_chroot "$rootfs" apt-get update
  rootfs_manifest "$rootfs"
  rootfs_hooks "$rootfs"
  umount_chroot "$rootfs"

  log "rootfs size: $(du -sh "$rootfs" | cut -f1)"
}
