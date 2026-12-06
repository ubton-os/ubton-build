#!/usr/bin/env bash
# Low-memory and old-disk tuning. This is the heart of Ubton's Feather profile.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

cat > /etc/sysctl.d/99-ubton-lowmem.conf <<'EOF'
# zram-backed swap likes to be used.
vm.swappiness = 180
vm.page-cluster = 0
vm.vfs_cache_pressure = 50

# Keep dirty pages from stalling an old spinning disk.
vm.dirty_ratio = 10
vm.dirty_background_ratio = 5
vm.dirty_writeback_centisecs = 1500
vm.dirty_expire_centisecs = 3000

# Leave a little headroom for the desktop and browser.
vm.min_free_kbytes = 32768
EOF

cat > /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
# 1 GB RAM becomes 1 GB of compressed swap; 4 GB becomes 2 GB.
zram-size = min(ram / 2 + 512, 2048)
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
EOF

cat > /etc/default/earlyoom <<'EOF'
# Kill a runaway browser tab before the desktop or Xorg dies.
EARLYOOM_ARGS="-r 60 -m 8,4 -M 100000 --avoid '^(.*/)?(init|systemd|Xorg|lightdm|sshd|dbus-daemon|systemd-journald)$' --prefer '^(.*/)?(firefox|Web Content|Isolated Web Co|mpv|calamares)$'"
EOF
chmod 0644 /etc/default/earlyoom

install -d /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/99-ubton.conf <<'EOF'
[Journal]
SystemMaxUse=32M
RuntimeMaxUse=16M
Compress=yes
EOF

install -d /etc/systemd/coredump.conf.d
cat > /etc/systemd/coredump.conf.d/99-ubton.conf <<'EOF'
[Coredump]
Storage=none
ProcessSizeMax=0
EOF

cat > /etc/security/limits.d/99-ubton.conf <<'EOF'
* soft core 0
* hard core 0
EOF

# BFQ for spinning disks, mq-deadline for flash. Both are kinder to old
# hardware than the default scheduler under mixed desktop load.
cat > /etc/udev/rules.d/60-ubton-ioscheduler.rules <<'EOF'
ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
EOF

# Security updates automatically, no surprise reboots.
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
EOF
cat > /etc/apt/apt.conf.d/51ubton-unattended <<'EOF'
Unattended-Upgrade::Allowed-Origins {
        "${distro_id}:${distro_codename}-security";
        "${distro_id}ESMApps:${distro_codename}-apps-security";
        "${distro_id}ESM:${distro_codename}-infra-security";
};
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::MinimalSteps "true";
EOF

systemctl enable earlyoom.service 2>/dev/null || true
systemctl enable fstrim.timer 2>/dev/null || true
systemctl enable ubton-selftest.service 2>/dev/null || true

# Boot does not need to wait for a DHCP lease.
systemctl mask NetworkManager-wait-online.service 2>/dev/null || true

# Services that waste RAM, disk or boot time on a 1 GB machine.
for unit in \
  snapd.service snapd.socket snapd.seeded.service \
  apport.service whoopsie.service \
  systemd-oomd.service systemd-oomd.socket \
  motd-news.timer apt-news.service esm-cache.service \
  ua-timer.timer ubuntu-advantage.service \
  e2scrub_all.timer e2scrub_reap.service
do
  systemctl mask "$unit" 2>/dev/null || true
done

# Reduce background writes from the package indexer on live media.
systemctl disable apt-daily.service 2>/dev/null || true
