#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVICE="/etc/systemd/system/kellermann.service"
CMDLINE="/boot/firmware/cmdline.txt"

UV="$(command -v uv || true)"
if [[ -z "$UV" && -x "$HOME/.local/bin/uv" ]]; then
    UV="$HOME/.local/bin/uv"
fi
if [[ -z "$UV" ]]; then
    echo "uv not found"
    exit 1
fi

cd "$PROJECT_DIR"
"$UV" venv --system-site-packages --allow-existing
"$UV" sync
chmod +x "$PROJECT_DIR/scripts/run-pi.sh"

sudo tee "$SERVICE" >/dev/null <<SERVICE
[Unit]
Description=Kellermann Water Quality Instrument
After=systemd-user-sessions.service local-fs.target
Conflicts=getty@tty1.service

[Service]
Type=simple
User=$USER
WorkingDirectory=$PROJECT_DIR
Environment=HOME=$HOME
Environment=UV=$UV
Environment=QT_QPA_PLATFORM=eglfs
ExecStart=$PROJECT_DIR/scripts/run-pi.sh
Restart=always
RestartSec=2
StandardInput=tty
StandardOutput=journal
StandardError=journal
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
TTYVTDisallocate=yes

[Install]
WantedBy=multi-user.target
SERVICE

if [[ -f "$CMDLINE" ]]; then
    sudo cp "$CMDLINE" "$CMDLINE.kellermann.bak"
    for arg in quiet loglevel=3 systemd.show_status=false vt.global_cursor_default=0 logo.nologo; do
        sudo grep -Fqw "$arg" "$CMDLINE" || sudo sed -i "s/$/ $arg/" "$CMDLINE"
    done
fi

sudo systemctl daemon-reload
sudo systemctl disable --now getty@tty1.service || true
sudo systemctl enable kellermann.service
sudo systemctl restart kellermann.service

echo "Autostart installed. Reboot once for the quiet boot screen."
