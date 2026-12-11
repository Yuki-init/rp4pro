#!/bin/bash
# Fetches the RP4 Pro mainline kernel tree into the WSL filesystem (fast ext4, not /mnt/c).
set -euo pipefail
W=${RP4_WORK:-/root/rp4}
mkdir -p "$W"
cd "$W"
if [ ! -d linux/.git ]; then
  git clone --depth 1 --branch rp4pro-combined https://github.com/skiretic/rp4pro-linux.git linux
else
  git -C linux fetch --depth 1 origin rp4pro-combined && git -C linux reset --hard FETCH_HEAD
fi
git -C linux log -1 --format='%H %cd %s'
make -C linux -s kernelversion
