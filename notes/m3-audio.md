# M3c: Audio (2026-12-11)

Card "rp4pro" (mt6893_rp4pro machine driver, MT8192-family AFE + MT6359 codec + 2x AW87390 speaker amps, modules
from rp4pro_audio.config, already in 7.3.4-rp4-m2).

## What was missing
- /lib/firmware/aw87390_acf.bin: without it the AW87390 aux component fails (-ENOENT) and the whole card is not
  registered. It is the stock vendor_a /firmware/aw87xxx_acf.bin, unchanged: header magic 0x0a15f908 =
  mainline ACF_FILE_ID, profile names the aw87390, profiles "Music" and "Receiver". Staged by
  build/laptop/wifi-firmware.sh (proprietary, never commit).
- Mixer routing: the machine driver leaves the AFE matrix + codec muxes to user space. UCM profile
  rootfs-m3/usr/share/alsa/ucm2/conf.d/rp4pro/{rp4pro.conf,HiFi.conf}: verb HiFi, devices Speaker (prio 100),
  Headphones (prio 200, JackControl "Headphones Jack"), Mic (AIN0, PGA1 +12 dB). Volume element "Headset"
  (MT6359 HP gain, -10..+8 dB, 1 dB steps).
- PipeWire 1.6 + WirePlumber 0.5 + pipewire-pulse/alsa, enabled --global (user units). wpctl shows
  "Built-in Audio Speakers" and "Built-in Audio Internal Microphone".

## Checks
- Loopback (unattended): 1 kHz sine via speaker-test while recording the built-in mic: strong, clean 1 kHz in
  the recording for both channels (left louder at the mic), none before playback. Raw hw and through PipeWire.
- Test song: ~/Music/Follow Tomorrow.flac on the device (pw-play).

## Volume curve (fixed)
The HP buffer drives the AW87390 inputs. Mic sweep with a full-scale 1 kHz tone: louder at -10 dB hw gain than at
any higher setting (+8 dB was ~27 dB quieter), with H2 at only -20 dBc: the amps limit. With hw pinned at -10 dB, a
0..-30 dBFS step sweep tracked ~2.7 dB per 3 dB step all the way up, so the speaker device has no
PlaybackMixerElem and sets Headset Volume 0,0. (User report: "peaks then goes down as I keep pressing".)

## Notes
- Do not rmmod/modprobe the sound modules: unloading snd_soc_mt8192_afe warns, and the AFE then fails to
  resume (-EACCES) until reboot.
- Bluetooth: hci0 'Opcode 0x0c77 failed: -56' at boot (unsupported HCI command, harmless).
- rtkit installed (PipeWire RT scheduling).

## 2026-12-11 evening: speaker amps stopped answering (no sound card)
- Symptom: `aw87390 4-0058/4-005a: aw87390_init read chipid error. ret = -6` at boot. `i2cdetect -y -r 4` (i2c7)
  shows nothing at all. The card needs both amps (aux devs), so no card registers and the headphone jack is gone too.
  Desktop shows only a dummy output.
- Worked before the USB-C work (owner). The earliest boot whose log survives (16:48) already fails.
- Ruled out:
  - Kernel: the pre-USB-C m3 kernel #9 (boot-linux-m3-orig.img + its modules) fails the same way.
  - Sound modules: old modules on the current kernel also fail.
  - Type-C/charger drivers: unloading them, and a boot without them (modules-load disabled), also fail.
  - State left by Android: Linux booted straight after Android, still failing.
  - Warm-only state: a cold boot (poweroff, 10 s, power on) still fails.
  - I2C7 pads: GPIO124/125 in mode 1, PU on, RSEL 3, EH 7, idle high.
  - I2C7 clock gate: imp_iic_wrap_s bit 3 is ungated; clk_summary's "N" is misleading.
- Open lead: the battery read 2% / 3.61 V at the time (20% earlier). Next: retest after charging, check the Android
  speakers. Fallback idea: register the card without the amps so the headphones work.
- Caution: a second i2cdetect on bus 4 after a /dev/mem poke hung in the kernel. LK panics on `fastboot boot`, which
  falls back to Android slot a; recover with Settings > Run script > 10-reboot-to-linux-once.sh.
- **Fixed (kernel #16, 2186f815):** i2c7 at 100 kHz instead of 400 kHz. Both amps bound, card rp4pro is back, and a
  pw-play test tone plays from both speakers. Root cause: mainline I2C timing at 400 kHz is marginal on this SoC (same
  as the touch bus i2c0). The battery was not the cause: Android showed 99%. Our rp4pro-adc-battery estimate reads far
  too low (2% at 3.61 V under load), which is a separate thing to fix.
