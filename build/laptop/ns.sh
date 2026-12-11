#!/bin/bash
# Runs a command inside the Arch Linux ARM build container on the laptop.
#   ~/Projects/RP4Linux/rp4build -> /work  (sources, kernel build, rootfs, outputs)
#   ~/Projects/RP4Linux/rp4pro   -> /project  (scripts, docs, device backups)
# Usage: ns.sh <command...>     e.g.  ns.sh bash /project/build/laptop/30-build-kernel.sh
exec sudo systemd-nspawn -q --resolv-conf=replace-host -D "$HOME/Projects/RP4Linux/rp4build/buildroot" \
  --bind="$HOME/Projects/RP4Linux/rp4build:/work" --bind="$HOME/Projects/RP4Linux/rp4pro:/project" \
  --setenv=RP4_WORK=/work --setenv=RP4_PROJECT=/project --chdir=/work "$@"
