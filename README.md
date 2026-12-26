# Retroid Pocket 4 Pro: mainline Linux bring-up

Notes and scripts from bringing mainline Linux and Arch Linux ARM up on the Retroid Pocket 4 Pro (MediaTek MT6893 /
Dimensity 1100): kernel milestones, boot images, root filesystems, Wi-Fi, audio, USB-C, A/B slot switching between
Android and Linux. The device now runs [TekNix](https://github.com/Yuki-init/teknix), whose `boards/rp4pro` builds its
images; the kernel is [rp4pro-linux](https://github.com/Yuki-init/rp4pro-linux).

- `HANDOFF.md`: the current state and the gotchas (read before booting or flashing anything)
- `OMARCHY-RP4PRO-PLAN.md`: the plan; `notes/`: findings per milestone
- `build/`: the scripts, numbered in the order they were used

Nothing here contains stock firmware or device backups: those stay on the owner's machine (see `.gitignore`). Flashing
a phone-class device can leave it unbootable; the notes say what was safe on one device, not on yours.

## Licence

GPL-2.0-or-later: see [COPYING](COPYING).
