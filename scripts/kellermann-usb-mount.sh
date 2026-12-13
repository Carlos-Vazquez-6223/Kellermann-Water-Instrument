#!/usr/bin/env bash
# udev helper: auto-mounts/unmounts USB storage on a headless Pi.
# Mounts to /mnt/<label-or-devname> owned by the configured UID/GID so the
# kiosk app can read & write CSVs. Installed by scripts/install-usb-mount.sh.
#
# Usage: kellermann-usb-mount add|remove <devname>      (e.g. sda1)
# The UID/GID below are filled in at install time.

set -eu

ACTION="${1:-}"
DEVNAME="${2:-}"
DEV="/dev/$DEVNAME"

MOUNT_UID="__MOUNT_UID__"
MOUNT_GID="__MOUNT_GID__"

case "$ACTION" in
    add)
        EXISTING_MP="$(/bin/findmnt -rn -S "$DEV" -o TARGET 2>/dev/null | /usr/bin/sed -n '1p' || true)"
        [ -n "$EXISTING_MP" ] && exit 0

        # Pick a friendly mountpoint name from the filesystem label, fall back
        # to the kernel devname. Sanitize to safe characters.
        LABEL="$(/sbin/blkid -s LABEL -o value "$DEV" 2>/dev/null || true)"
        [ -z "$LABEL" ] && LABEL="$DEVNAME"
        LABEL="${LABEL//[^A-Za-z0-9_.-]/_}"
        MP="/mnt/$LABEL"
        mkdir -p "$MP"
        # uid/gid/umask only apply to FAT/exFAT/NTFS; harmless on others
        # but mount errors on ext*, so retry without options.
        if /bin/mount -o "uid=$MOUNT_UID,gid=$MOUNT_GID,umask=000" "$DEV" "$MP" 2>/dev/null; then
            :
        elif /bin/mount "$DEV" "$MP"; then
            /bin/chown "$MOUNT_UID:$MOUNT_GID" "$MP" 2>/dev/null || true
        else
            rmdir "$MP" 2>/dev/null || true
            exit 1
        fi
        ;;
    remove)
        # The device is already gone - find any mountpoint that referenced
        # this devnode in /proc/mounts, lazy-unmount, and clean up the dir.
        while IFS=' ' read -r src mp _rest; do
            if [ "$src" = "$DEV" ]; then
                /bin/umount -l "$mp" 2>/dev/null || true
                rmdir "$mp" 2>/dev/null || true
            fi
        done < /proc/mounts
        ;;
esac
