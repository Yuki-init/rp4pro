#!/bin/bash
# The charging coordinator (rp4pro-dualchg.c) against simulated chargers, on the laptop. "run.sh -v" shows its log.
# KERNEL = kernel tree (default: ../rp4build/linux).
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd); K=${KERNEL:-$H/../../../rp4build/linux}; D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
C=$K/drivers/power/supply/rp4pro-dualchg.c; mkdir -p "$D/linux/power"
for h in $(sed -n 's/^#include <\(linux\/[^>]*\)>/\1/p' "$C"); do : > "$D/$h"; done
cat > "$D/linux/power/rp4pro-dualchg.h" <<'X'
typedef int (*rp4pro_dualchg_pd_fn)(void *ctx, bool only_5v);
int rp4pro_dualchg_register_pd(struct fwnode_handle *n, rp4pro_dualchg_pd_fn fn, void *ctx);
void rp4pro_dualchg_unregister_pd(void *ctx);
X
grep -v '^#include' "$K/include/linux/power/rp4pro-sgm41513.h" > "$D/linux/power/rp4pro-sgm41513.h"
cc -O1 -Wall -Wno-unused -Wno-format-zero-length -fsanitize=address,undefined -I"$D" -I"$H" -DDUALCHG_C="\"$C\"" -o "$D/t" "$H/charge-test.c"
ASAN_OPTIONS=detect_leaks=0 "$D/t" "$@"
