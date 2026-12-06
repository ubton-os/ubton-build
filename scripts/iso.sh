#!/usr/bin/env bash
# ISO assembly. Sourced by build.sh.
set -Eeuo pipefail

iso_build() {
  local rootfs=$1
  local iso_tree=$2
  local iso_path=$3

  require_cmd mksquashfs
  require_cmd grub-mkrescue
  require_cmd xorriso

  log "assembling ISO tree"
  rm -rf "$iso_tree"
  install -d "$iso_tree/casper" "$iso_tree/.disk" "$iso_tree/boot/grub"

  local kernel initrd
  kernel=$(ls -1 "$rootfs"/boot/vmlinuz-* 2>/dev/null | sort -V | tail -1 || true)
  initrd=$(ls -1 "$rootfs"/boot/initrd.img-* 2>/dev/null | sort -V | tail -1 || true)
  [[ -n "$kernel" ]] || die "no kernel found in $rootfs/boot"
  [[ -n "$initrd" ]] || die "no initrd found in $rootfs/boot"
  cp -f "$kernel" "$iso_tree/casper/vmlinuz"
  cp -f "$initrd" "$iso_tree/casper/initrd"
  chmod 0644 "$iso_tree/casper/vmlinuz" "$iso_tree/casper/initrd"

  cat > "$iso_tree/.disk/info" <<EOF
Ubton OS $UBTON_VERSION "$UBTON_CODENAME" - Release $UBTON_ARCH ($(date -u +%Y%m%d))
EOF
  printf 'full_cd/single\n' > "$iso_tree/.disk/cd_type"
  printf 'https://github.com/ubton-os/ubton/releases/tag/v%s\n' "$UBTON_VERSION" \
    > "$iso_tree/.disk/release_notes_url"

  install -d "$iso_tree/boot/grub/themes/ubton"
  local theme_src="$COMPONENTS_DIR/ubton-desktop/files/boot/grub/themes/ubton"
  [[ -d "$theme_src" ]] || theme_src="$COMPONENTS_DIR/ubton-desktop/assets/grub"
  [[ -d "$theme_src" ]] || die "GRUB theme assets not found"
  cp -a "$theme_src/." "$iso_tree/boot/grub/themes/ubton/"

  sed -e "s|@UBTON_VERSION@|$UBTON_VERSION|g" \
      -e "s|@UBTON_CODENAME@|$UBTON_CODENAME|g" \
      -e "s|@UBTON_LABEL@|$UBTON_ISO_LABEL|g" \
      "$BUILD_DIR/iso/boot/grub/grub.cfg" > "$iso_tree/boot/grub/grub.cfg"
  sed -e "s|@UBTON_VERSION@|$UBTON_VERSION|g" \
      -e "s|@UBTON_CODENAME@|$UBTON_CODENAME|g" \
      "$BUILD_DIR/iso/README.txt" > "$iso_tree/README.txt"

  log "creating squashfs (compression: $UBTON_SQUASHFS_COMP level $UBTON_SQUASHFS_LEVEL)"
  du -sx --block-size=1 "$rootfs" | cut -f1 > "$iso_tree/casper/filesystem.size"
  mksquashfs "$rootfs" "$iso_tree/casper/filesystem.squashfs" \
    -noappend \
    -comp "$UBTON_SQUASHFS_COMP" \
    -Xcompression-level "$UBTON_SQUASHFS_LEVEL" \
    -b 1M \
    -processors "$UBTON_JOBS" \
    -e proc/* sys/* dev/* run/* tmp/* \
       var/cache/apt/archives/* var/lib/apt/lists/* var/log/* \
       home/* swapfile lost+found

  log "generating media checksums"
  (
    cd "$iso_tree"
    find . -type f ! -name md5sum.txt -print0 \
      | xargs -0 -r md5sum > md5sum.txt
  )

  log "building hybrid BIOS/UEFI ISO"
  rm -f "$iso_path"
  # grub-mkrescue takes a comma-separated module list. It has no -volid
  # option; the product name and version become the ISO metadata, and casper
  # finds the medium by its /casper/filesystem.squashfs, not by label.
  grub-mkrescue \
    -o "$iso_path" \
    --compress=xz \
    --modules="all_video,gfxterm,png,jpeg,font,part_gpt,part_msdos,fat,iso9660,search,search_label,normal,linux,initrd,chain,configfile" \
    --product-name "Ubton OS" \
    --product-version "$UBTON_VERSION" \
    "$iso_tree"

  local base=${UBTON_ISO_NAME%.iso}
  cp -f "$WORK_DIR/manifest.tsv" "$OUT_DIR/$base.manifest"
  (
    cd "$rootfs"
    find . -xdev -type f -printf '%P\n' | sed 's#^#/#' | sort
  ) > "$OUT_DIR/$base.list"

  (
    cd "$OUT_DIR"
    sha256sum "$UBTON_ISO_NAME" > "$UBTON_ISO_NAME.sha256"
    if command -v zsyncmake >/dev/null 2>&1; then
      zsyncmake -q -u "$UBTON_ISO_NAME" -o "$UBTON_ISO_NAME.zsync" "$UBTON_ISO_NAME" || true
    fi
  )

  log "ISO: $iso_path ($(du -h "$iso_path" | cut -f1))"
  cat > "$OUT_DIR/$base.build-info" <<EOF
UBTON_VERSION=$UBTON_VERSION
UBTON_RELEASE=$UBTON_RELEASE
UBTON_CODENAME=$UBTON_CODENAME
UBUNTU_SUITE=$UBUNTU_SUITE
UBTON_ARCH=$UBTON_ARCH
BUILD_DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ)
ISO=$UBTON_ISO_NAME
ISO_SHA256=$(cut -d' ' -f1 "$OUT_DIR/$UBTON_ISO_NAME.sha256")
PACKAGE_COUNT=$(wc -l < "$WORK_DIR/manifest.tsv")
EOF
}
