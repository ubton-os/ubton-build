#!/usr/bin/env bash
# Build a fast initramfs with zstd level 1.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

install -d /etc/initramfs-tools/conf.d
cat > /etc/initramfs-tools/conf.d/99-ubton.conf <<'EOF'
COMPRESS=zstd
COMPRESS_OPTS='-1 -T0'
EOF

if command -v plymouth-set-default-theme >/dev/null 2>&1; then
  plymouth-set-default-theme ubton
fi

update-initramfs -u -k all

kernel=$(ls -1 /boot/vmlinuz-* 2>/dev/null | sort -V | tail -1 || true)
initrd=$(ls -1 /boot/initrd.img-* 2>/dev/null | sort -V | tail -1 || true)
[[ -n "$kernel" ]] || { echo "no kernel in /boot" >&2; exit 1; }
[[ -n "$initrd" ]] || { echo "no initrd in /boot" >&2; exit 1; }
printf 'kernel=%s\ninitrd=%s\n' "$kernel" "$initrd" > /etc/ubton/kernel-info
