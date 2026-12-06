#!/usr/bin/env bash
# Display manager, sessions, caches and desktop defaults.
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

printf '/usr/sbin/lightdm\n' > /etc/X11/default-display-manager
ln -sf /lib/systemd/system/lightdm.service /etc/systemd/system/display-manager.service
systemctl enable lightdm.service
systemctl enable NetworkManager.service
systemctl enable bluetooth.service 2>/dev/null || true

install -d /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/50-ubton.conf <<'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=ubton
allow-guest=false
EOF

# Live-only autologin. The live user is created by casper from
# /etc/casper.conf; the post-install script removes this file so the installed
# system shows the greeter.
cat > /etc/lightdm/lightdm.conf.d/70-ubton-live.conf <<'EOF'
[Seat:*]
autologin-user=ubton
autologin-user-timeout=0
user-session=ubton
EOF

# Let NetworkManager own the interfaces. Without this, netplan may hand them
# to systemd-networkd and the desktop has no working network applet.
install -d /etc/netplan
cat > /etc/netplan/01-ubton-networkmanager.yaml <<'EOF'
network:
  version: 2
  renderer: NetworkManager
EOF
chmod 0600 /etc/netplan/01-ubton-networkmanager.yaml

# Live session: let the live user start Calamares without a password. The
# installed system removes this file in /usr/lib/ubton/postinstall.
install -d /etc/sudoers.d
cat > /etc/sudoers.d/90-ubton-live <<'EOF'
ubton ALL=(root) NOPASSWD: /usr/bin/calamares, /usr/bin/ubton-installer
EOF
chmod 0440 /etc/sudoers.d/90-ubton-live

# Casper writes the live autologin into /etc/lightdm/lightdm.conf at boot.
# The installed system never receives that file because unpackfs copies the
# squashfs, not the live overlay.

[[ -f /usr/share/xsessions/ubton.desktop ]] || {
  echo "missing /usr/share/xsessions/ubton.desktop" >&2
  exit 1
}

# Plymouth theme is shipped by ubton-desktop.
if [[ -d /usr/share/plymouth/themes/ubton ]]; then
  plymouth-set-default-theme ubton
else
  echo "missing Plymouth theme: ubton" >&2
  exit 1
fi

# Refresh desktop caches so the live session does not have to.
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications || true
command -v update-mime-database >/dev/null 2>&1 && update-mime-database /usr/share/mime || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null || true

# Users should land in a sane XDG layout.
if [[ -x /usr/bin/xdg-user-dirs-update ]]; then
  :
fi

chmod 0755 /usr/bin/ubton-* 2>/dev/null || true
chmod 0755 /usr/lib/ubton/postinstall 2>/dev/null || true
chmod 0755 /usr/lib/ubton/selftest 2>/dev/null || true
