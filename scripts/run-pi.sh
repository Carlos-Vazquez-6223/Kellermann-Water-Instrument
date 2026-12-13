#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

UV="${UV:-$(command -v uv || true)}"
if [[ -z "$UV" && -x "$HOME/.local/bin/uv" ]]; then
    UV="$HOME/.local/bin/uv"
fi
if [[ -z "$UV" ]]; then
    echo "uv not found"
    exit 1
fi

if [[ ! -x .venv/bin/python ]] || ! grep -q "include-system-site-packages = true" .venv/pyvenv.cfg 2>/dev/null; then
    "$UV" venv --system-site-packages --allow-existing
fi

"$UV" sync

export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-eglfs}"
if [[ -f "$HOME/.config/kellermann/eglfs.json" ]]; then
    export QT_QPA_EGLFS_KMS_CONFIG="$HOME/.config/kellermann/eglfs.json"
fi

if [[ -n "${SSH_CONNECTION:-}" ]]; then
    cleanup() {
        sudo systemctl start getty@tty1.service >/dev/null 2>&1 || true
    }
    trap cleanup EXIT

    sudo systemctl stop getty@tty1.service
    sudo chvt 1 || true
fi

./.venv/bin/python main.py
