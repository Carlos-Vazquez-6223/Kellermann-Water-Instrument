#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Run as a normal user." >&2
    exit 1
fi

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOUNT_UID="$(id -u)"
MOUNT_GID="$(id -g)"

sudo install -m 0755 -o root -g root /dev/stdin /usr/local/sbin/kellermann-usb-mount \
    < <(sed -e "s|__MOUNT_UID__|$MOUNT_UID|g" -e "s|__MOUNT_GID__|$MOUNT_GID|g" \
            "$PROJECT_DIR/scripts/kellermann-usb-mount.sh")

sudo tee /etc/udev/rules.d/99-kellermann-usb.rules > /dev/null <<'EOF'
ACTION=="add", KERNEL=="sd[a-z]*", SUBSYSTEMS=="usb", ENV{ID_FS_USAGE}=="filesystem", TAG+="systemd", ENV{SYSTEMD_WANTS}+="kellermann-usb-mount@%k.service"
EOF

sudo tee /etc/systemd/system/kellermann-usb-mount@.service > /dev/null <<'EOF'
[Unit]
Description=Mount Kellermann USB storage device /dev/%I
BindsTo=dev-%i.device
After=dev-%i.device

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/kellermann-usb-mount add %I
ExecStop=/usr/local/sbin/kellermann-usb-mount remove %I
EOF

sudo udevadm control --reload-rules
sudo systemctl daemon-reload
sudo udevadm trigger --subsystem-match=block --action=add
