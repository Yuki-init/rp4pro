#!/bin/bash
# Battery gauge arithmetic, tested on the laptop. KERNEL = kernel tree (default: ../rp4build/linux).
# "run.sh old" tests the version before the settle time, to show what it got wrong.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd); K=${KERNEL:-$H/../../../rp4build/linux}; D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
F=drivers/power/supply/rp4pro_gauge_math.h
if [ "${1:-}" = old ]; then git -C "$K" show "rp4-m10:$F" > "$D/rp4pro_gauge_math.h"; set -- -DOLD; else cp "$K/$F" "$D/"; set --; fi
cc -Wall -Wextra -Wno-unused-parameter -fsanitize=undefined -I"$D" "$@" -o "$D/t" "$H/gauge-test.c"
"$D/t"
