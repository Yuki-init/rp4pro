#!/system/bin/sh
# RP4 Pro A/B slot switch helper. Installed at /data/local/tmp/rp4-slot.sh (via adb) and started by
# one-line launcher scripts from Settings > Run script (the runner starts every line at once, so the
# logic must live in one file that runs in order).
# Usage: rp4-slot.sh android | linux-once | linux-stay | status
# Writes only the 32-byte AOSP bootloader_control record at misc+0x800, and only if the current
# record is one of the four known ones. Log (readable over adb): /data/local/tmp/slot-switch.log
M=/dev/block/by-name/misc
L=/data/local/tmp/slot-switch.log
A=5f61000042434142010200009f009e00000000000000000000000000e90e02c5
O=5f62000042434142010200009e001f000000000000000000000000002fbc82c6
S=5f62000042434142010200009e009f00000000000000000000000000cd53f145
# what the bootloader leaves after a failed/unconfirmed slot-b boot: a as before, b disabled (prio 0, tries 0)
F=5f61000042434142010200009f000000000000000000000000000000e78858eb
rd() { dd if=$M bs=32 skip=64 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n'; }
log() { echo "$(date '+%F %T') $*" >> $L; chmod 644 $L; }

case "$1" in
  android)    W=$A; REC='\137\141\000\000\102\103\101\102\001\002\000\000\237\000\236\000\000\000\000\000\000\000\000\000\000\000\000\000\351\016\002\305'; BOOT=no ;;
  linux-once) W=$O; REC='\137\142\000\000\102\103\101\102\001\002\000\000\236\000\037\000\000\000\000\000\000\000\000\000\000\000\000\000\057\274\202\306'; BOOT=yes ;;
  linux-stay) W=$S; REC='\137\142\000\000\102\103\101\102\001\002\000\000\236\000\237\000\000\000\000\000\000\000\000\000\000\000\000\000\315\123\361\105'; BOOT=yes ;;
  status)     log "status: record=$(rd) slot=$(getprop ro.boot.slot_suffix)"; exit 0 ;;
  *)          log "usage error: '$1'"; exit 2 ;;
esac

cur=$(rd)
log "$1: before=$cur slot=$(getprop ro.boot.slot_suffix)"
case "$cur" in
  $A|$O|$S|$F) ;;
  *) log "ABORT: unknown record, nothing written"; exit 1 ;;
esac
T=/data/local/tmp/rp4-slot.rec
printf "$REC" > $T
[ "$(od -An -tx1 $T | tr -d ' \n')" = "$W" ] || { log "ABORT: record bytes wrong, nothing written"; rm -f $T; exit 1; }
if [ "$cur" != "$W" ]; then
  dd if=$T of=$M bs=32 seek=64 count=1 conv=notrunc,fsync 2>>$L
  sync
fi
rm -f $T
new=$(rd)
if [ "$new" = "$W" ]; then
  log "OK after=$new"
  if [ "$BOOT" = yes ]; then log "rebooting"; sync; svc power reboot; fi
else
  log "VERIFY FAILED after=$new"; exit 1
fi
