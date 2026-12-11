# M3a: Wi-Fi (2026-12-11)

Working: MT6893 consys + MT6635 via the downstream gen4m stack (modules from rp4pro_wifi.config, already in
7.3.4-rp4-m2). WPA2-PSK on 5 GHz (and 2.4 GHz seen), DHCP via systemd-networkd, ~16 MB/s from the ALARM mirror.
Comes up by itself at boot. The device can now pacman -S directly (DisableSandbox in /etc/pacman.conf).

## Pieces
- Firmware + calibration: build/laptop/wifi-firmware.sh [push] (stock super.img vendor_a /firmware, nvdata.img
  APCFG/APRDEB/{WIFI,BT_Addr}). Staged in rp4build/out/wifi-fw; proprietary and per-device, never commit.
- rootfs-m3/etc/modules-load.d/rp4-conn.conf: connadp conninfra connfem wmt_chrdev_wifi wlan_drv_gen4m_6893
  btif_drv bt_drv_6893 (no OF modaliases). modules-load takes ~4.8 s.
- rootfs-m3/etc/systemd/network/25-wlan0.network: DHCP, route metric 600 (usb0 stays 10.55.0.0/24, no default).
- wpa_supplicant@wlan0 (enabled), /etc/wpa_supplicant/wpa_supplicant-wlan0.conf on the device only (0600, hashed
  PSK for the saved network from device-backup/wifi/WifiConfigStore.xml; country=GB). Not in the project tree.
  Add networks: wpa_passphrase SSID >> that file, or wpa_cli.
- systemd-timesyncd enabled (no more manual date -s while Wi-Fi is up).
- iw, wireless-regdb installed. iwd installed but disabled (see kernel queue).

## Kernel queue (next kernel build)
Built 2026-12-11 as m3 (build/kconfig-m3.config = m2 + these; initramfs-m3 = m2's): rp4build/out/boot-linux-m3.img
(sha 014989c7…), modules 7.3.4-rp4-m3 already on the card. Flashed to boot_b 2026-12-11 and running.
Done after flashing: wpa_supplicant@wlan0 disabled, iwd enabled (/etc/iwd/main.conf in rootfs-m3: no built-in DHCP,
networkd keeps wlan0; Country=GB; network /var/lib/iwd/<network>.psk with the hashed PreSharedKey, device only),
DisableSandbox removed (pacman sandboxes again), impala installed (waybar Wi-Fi tap). Rollback: flash boot-linux-m2.img (ca15a4ef…).

- iwd needs AF_ALG + keyctl crypto: CRYPTO_USER_API_SKCIPHER, CRYPTO_USER_API_AEAD, KEY_DH_OPERATIONS,
  PKCS8_PRIVATE_KEY_PARSER, CRYPTO_MD4 (EAP), CRYPTO_DES=y/m (ok). Then switch wpa_supplicant -> iwd (Omarchy uses
  iwd + impala).
- pacman sandbox: SECURITY_LANDLOCK=y and "landlock" in LSM, then drop DisableSandbox.

## Notes
- Harmless dmesg: conninfra 'coex_wmt_epa_elna' parse, tcxo/pinctrl, thermal zone -19, missing wifi.cfg /
  wifi_sigma.cfg / txpowerctrl.cfg (stock has none either), halSwWfdmaUninit "prDmad not remap".
- iw reg shows country 00 until wpa_supplicant sets GB.
- scp chokes on file names with ':' (wpa_supplicant-2:2.12...): use tar over ssh.

# M3b: Bluetooth (2026-12-11)
Working: btif_drv + bt_drv_6893 -> hci0, firmware soc3_0_ram_mcu_1a_1_hdr.bin + soc3_0_ram_bt_1a_1_hdr.bin
downloaded to EMI, public address from nvdata BT_Addr (btmtk_read_bdaddr). BlueZ 5.88 (bluez, bluez-utils),
bluetooth.service enabled, controller powered at boot (AutoEnable default). Scan sees nearby devices.
bluetui installed (Omarchy's BT TUI); default waybar has no bluetooth module. BT HID: CONFIG_BT_HIDP=m,
CONFIG_UHID=m in rp4pro_wifi.config. BT audio waits for M3 audio (PipeWire).

## SSH over Wi-Fi (2026-12-11)
- `ssh root@rp4pro.local` (mDNS: systemd-resolved MulticastDNS on wlan0, rootfs-m3 resolved.conf.d/10-mdns.conf +
  MulticastDNS=yes in 25-wlan0.network; the laptop resolves it via its nss-mdns, IPv6 link-local) or
  `ssh root@192.168.1.204` (DHCP, may change). USB 10.55.0.1 unchanged.
- sshd is key-only now (/etc/ssh/sshd_config.d/10-rp4-keyonly.conf on the device): before this, password auth was
  on and alarm has a password, reachable from the whole LAN. Root was already prohibit-password.
