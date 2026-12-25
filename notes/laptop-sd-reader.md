# Laptop SD card reader (checked 2026-12-25)

Laptop: Microsoft Surface Laptop, 7th Edition (kernel 7.3.8-15-omarchy).
Reader: Realtek **RTS5261 PCIe SD Express Card Reader** [10ec:5261] rev 01, subsystem 045e:0081, driver `rtsx_pci` +
`rtsx_pci_sdmmc`. The card shows up as `/dev/mmcblk0` (`mmc0` in debugfs).

Host capabilities as Linux sees them (`/sys/kernel/debug/mmc0/caps`, `caps2`):
- caps 0x000f8087: 4-bit bus, SD/MMC high speed, UHS-I **SDR12, SDR25, SDR50, SDR104**, aggressive PM, bus width test.
  **No DDR50.** The RP4 (m7 DT) is the opposite: DDR50 yes, SDR104 deleted. So the laptop and the RP4 never run a
  UHS-I card in the same mode: SDR104 here, DDR50 on the RP4.
- caps2 0x00484184: **SD_EXP and SD_EXP_1_2V** (SD Express, i.e. PCIe/NVMe cards, also at 1.2 V), FULL_PWR_CYCLE,
  NO_PRESCAN_POWERUP, no SDIO, no MMC.
- FULL_PWR_CYCLE means the mmc core picks the *lowest* card supply voltage the card accepts. The RP4's msdc lacks
  it, so there the core takes the highest: vmch (MT6360 LDO5, 2.7-3.6 V) ends up at 3.5 V.
- Aggressive PM: an idle card is powered off and re-initialised on the next access (`power mode: 0 (off)` in
  `ios` while idle). This makes the reader a good power-up/re-init stress test.

Cards seen in it so far: none are SD Express. SanDisk SD512 (512 GB, 10/2022) and SanDisk SC200 (183 GB, 10/2020) are
SD 3.0, C10/U1/A1, both run at SDR104 here. The SC200 fails here too ("Card stuck being busy", -110 on first init and on
runtime resume): it is faulty on its own. A microSD Express card would show up as an NVMe device, not as mmcblk.

Card capabilities (bus modes, current, driver types) can be read with a read-only SD CMD6 mode-0 query over the
MMC_IOC_CMD ioctl; `sudo python3 -I build/laptop/sd-caps.py`.

## 2026-12-25: SD512 stress test in this reader (read-only)
4 GiB sequential O_DIRECT read: OK, 33.8 MB/s (slow for SDR104; reader driver or card wear?). Then 300 cycles of
"wait until runtime_status = suspended (card powered off, 3 s autosuspend), read 4 MiB at a random offset": 300/300 OK,
no mmc errors. So the SD512 powers up and initialises reliably here; its failures in the RP4 come from how the RP4
runs it (DDR50, vmch 3.5 V, its slot).
