#!/bin/bash
# Runs ON the build laptop: copies the handheld-mode (M2a) files to the device over USB network.
# rootfs-m2a/ -> /, rootfs-m2a-alarm/ -> /home/alarm (owned by alarm, existing files kept unless FORCE=1).
set -euo pipefail
B=$(cd "$(dirname "$0")/.." && pwd); DEV=${DEV:-root@10.55.0.1}
tar -C "$B/rootfs-m2a" -cf - . | ssh "$DEV" 'tar -C / --no-same-owner -xf - && systemctl daemon-reload'
K=--skip-old-files; [ "${FORCE:-0}" = 1 ] && K=
tar -C "$B/rootfs-m2a-alarm" -cf - . | ssh "$DEV" "tar -C /home/alarm $K --owner=alarm -xf - && chown -R alarm:alarm /home/alarm/.config"
echo deployed
