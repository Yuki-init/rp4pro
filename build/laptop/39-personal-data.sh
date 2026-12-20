#!/bin/bash
# [laptop, host] The owner's games and progress, kept out of the card image (36-build-card-image.sh) and out of git:
# ROMs, BIOS and emulator system files, RetroArch saves and states, ES-DE game data (scraped metadata, favourites,
# collections, downloaded media), Stella saves.
#   39-personal-data.sh pull <ssh target> [dir]   copy them off a running card (e.g. alarm@192.168.1.204)
#   39-personal-data.sh push [dir] <ssh target>   copy them onto a running card (a freshly written one: boot it first)
# dir defaults to rp4build/personal. Use Wi-Fi, not the USB link: USB NCM stalls on bulk transfers (HANDOFF).
# Uses the ssh key of build/ssh as alarm; rsync only adds and updates, it never deletes on either side.
# The scripted settings (ES-DE settings, alternative emulators, Tools/Emulators launchers, RetroArch config) come from
# the image and are not copied back over it, except gamelists, which carry both.
set -euo pipefail
T=$HOME/Projects/RP4Linux; DEF=$T/rp4build/personal
case "${1:-}" in
  pull) SRC=${2:?ssh target}; DIR=${3:-$DEF} ;;
  push) if [ $# -ge 3 ]; then DIR=$2; DST=$3; else DIR=$DEF; DST=${2:?ssh target}; fi ;;
  *) sed -n '2,11p' "$0"; exit 2 ;;
esac
# home-relative paths on the card, and where each lives under DIR
MAP=(
  "ROMs/                              ROMs/"
  ".config/retroarch/system/          bios/"
  ".config/retroarch/saves/           saves/"
  ".config/retroarch/states/          states/"
  ".config/stella/                    stella/"
  "ES-DE/gamelists/                   es-de/gamelists/"
  "ES-DE/collections/                 es-de/collections/"
  "ES-DE/downloaded_media/            es-de/downloaded_media/"
)
# scripted by the image (rootfs-card-alarm): never replaced by a copy
EXCL=(--exclude=/tools/ --exclude=/emulators/)
R=(rsync -a --info=progress2,stats1 --partial -e "ssh -o ServerAliveInterval=15")
mkdir -p "$DIR"; chmod 700 "$DIR"
for m in "${MAP[@]}"; do
  read -r card local <<<"$m"
  case "$card" in ROMs/) ex=("${EXCL[@]}");; *) ex=();; esac
  echo "== $card"
  if [ "$1" = pull ]; then
    mkdir -p "$DIR/$local"
    "${R[@]}" "${ex[@]}" "$SRC:$card" "$DIR/$local" || [ $? = 23 ]   # 23: the folder is missing on that card
  else
    [ -d "$DIR/$local" ] || continue
    ssh "$DST" mkdir -p "\"$card\""
    "${R[@]}" "${ex[@]}" "$DIR/$local" "$DST:$card"
  fi
done
du -sh "$DIR"/* 2>/dev/null
