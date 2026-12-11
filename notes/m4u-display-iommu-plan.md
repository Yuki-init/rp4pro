# MT6893 display IOMMU (M4U) bring-up: plan (2026-12-11)

## Why
gamescope (and any Vulkan-allocated scanout) fails on the RP4 Pro: `drmPrimeFDToHandle: EINVAL`. The vendor
`mediatek_v2` DRM (drivers/gpu/drm/mediatek/mediatek_v2) refuses PRIME imports that are not physically contiguous
(`mtk_gem_prime_sgt_scanout_ok()` in mtk_drm_gem.c), because the display engines run without the M4U. panfrost /
Valkyrie buffers are shmem pages. With the display behind the M4U, any buffer can be scanned out.

## What exists
- **Mainline (7.3.4) already supports the MT6893 MM IOMMU and SMI** (Collabora, 2025):
  - drivers/iommu/mtk_iommu.c: `mediatek,mt6893-iommu-mm` -> `mt6893_data` (gen2, M4U_MT8192 regs, SHARE_PGTABLE,
    IOVA_34_EN, 1 bank, mt8192 iova regions; larbid_remap).
  - drivers/memory/mtk-smi.c: `mediatek,mt6893-smi-common`, `mediatek,mt6893-smi-larb` (ostd tables).
  - include/dt-bindings/memory/mediatek,mt6893-memory-port.h: `M4U_PORT_L0_*` ... (MTK_M4U_DOM_ID(larb, port)).
  - bindings: Documentation/devicetree/bindings/iommu/mediatek,iommu.yaml, memory-controllers/mediatek,smi-*.yaml.
- **No mainline mt6893.dtsi.** This tree's mt6893.dtsi is the vendor DT: `iommu0..3` = "mediatek,iommu_v0"
  (iommu0 @0x1411a000 = display M4U, larbs 0x58.. ; iommu1 @0x1f027000 = MDP M4U), vendor `smi_larbN` /
  `smi_common` (@0x1411f000) nodes, and display components with `iommus = <&iommu0 0x5 ...>` (vendor port ids).
- This tree builds a **downstream SMI driver** (drivers/memory/mtk-smi-downstream.c, with DRM_MEDIATEK_V2) and keeps
  mainline MTK_SMI off because both register "mtk-smi-common". mediatek_v2 calls its API: mtk_smi_larb_get/put
  (mtk_drm_ddp_comp.c), mtk_smi_init_power_off (mtk_drm_drv.c), mtk_smi_dbg_hang_detect.
- mtk_drm_gem.c already has IOMMU-aware code (identity-maps the boot framebuffer into the display domain).

## Approach (mainline drivers, adapt the vendor DRM)
1. Kernel config: CONFIG_MTK_IOMMU=y, CONFIG_MTK_SMI=y; drop mtk-smi-downstream (or rename its common driver) and
   provide the few symbols mediatek_v2 uses as thin wrappers (larb get/put -> pm_runtime on the larb device; the
   debug/power-off hooks -> no-ops), in a small shim.
2. DT overlay for the RP4 Pro (`mt6893-retroid-rp4pro-m4u.dtsi`): mainline-style nodes for smi_common
   (mt6893-smi-common, clocks apb/smi/gals0/gals1 from dispsys_config, power domain), display larbs 0/1
   (mt6893-smi-larb, mediatek,smi), and the display M4U `iommu0` -> `mediatek,mt6893-iommu-mm`, mediatek,larbs.
   Leave iommu1..3 (MDP, APU) disabled at first; only the display larbs need the M4U.
3. Display components: `iommus = <&iommu0 M4U_PORT_L0_...>` with the mainline binding macros (OVL0, OVL0_2L, RDMA0,
   ...), so their DMA goes through the IOMMU DMA API; set `priv->dma_dev` to an IOMMU-backed component.
4. mediatek_v2 GEM: allocate/import via the dma_dev (IOMMU) and relax `mtk_gem_prime_sgt_scanout_ok()` when
   the dma_dev has an IOMMU domain (non-contiguous is fine then).
5. Boot handover: LK's splash keeps scanning out a physical address while the M4U turns on. Keep the identity map
   of the boot framebuffer (existing code) before enabling translation, or let the DRM take over first.

## Risks
- Clocks/power for SMI/M4U: the display MTCMOS is a placeholder in clk-mt6893-pg; mainline SMI wants real clocks
  and runtime PM. A wrong clock = bus hang at probe (no console: use pstore/ramoops or the USB serial log).
- Port-id mapping vendor -> mainline must be exact, or the display faults (M4U translation faults are logged).
- Each test = flash boot_b over fastboot (LK panics on `fastboot boot`). Recovery: `fastboot set_active a`.

## Test
- dmesg: mtk-iommu probe, larbs bound; `ls /sys/kernel/iommu_groups`; display still up.
- gamescope --backend drm -- vkcube: no drmPrimeFDToHandle errors, cube on the panel.

## Result (2026-12-11): working — boot-linux-m2.img (sha f2fd3170…)

M4U + SMI built in; display engines in iommu group 0 (DMA domain, region 0); FB reserved
region 0x7e3b0000-0x7effdfff identity-mapped (`direct`); no M4U faults; panel stays lit
through the handover. gamescope now imports client dma-bufs on the KMS device (the old
`drmPrimeFDToHandle` EINVAL is gone): vkcube 600 frames under gamescope on DSI-1, clean exit.

Bugs found on the way (all in rp4build/linux, uncommitted, branch rp4-m4u):
1. mtk_iommu.c mt6893_data had SHARE_PGTABLE but no `.hw_list` -> NULL deref in probe
   (this was the first m2 panic, not SMI clocks). Fixed: `.hw_list = &m4ulist`.
2. The vendor DT points vcu/vdec (larb4), venc/jpgenc (larb7/8), dvs/dvp (larb19) at the M4U;
   those larbs have no node -> probe_device returned -EINVAL, which fails the whole
   iommu_device_register (core only skips -ENODEV). Fixed: return -ENODEV + info line.
3. The core maps IOMMU_RESV_DIRECT before the first attach; mtk only creates its page table
   at attach -> NULL deref in iova_to_phys. Fixed: map/unmap/iova_to_phys/sync guard
   !dom->iop / !dom->bank; the core retries the direct map after attach (one
   "not able to establish FW requested direct mapping" warning at boot is expected).
SMI/M4U clocks are still the clk26m dummies (works because clk_ignore_unused/pd_ignore_unused
keep the real ones on).

Debug method that worked: build SMI/IOMMU as modules, modprobe.blacklist them +
deferred_probe_timeout=-1, load by hand; on a crash the device reboots into m2 (not Android)
and /sys/fs/pstore has the oops. Logs: notes/m4u-run{1,3}-pstore/.

Follow-ups:
- vkcube under gamescope runs at exactly 30 fps (half of 60 Hz): composited path missing every
  other vblank (no syncobj / immediate-flip support in mediatek_v2 KMS).
- panfrost "Unhandled Page fault in AS* at VA 0x1A0010C0" only when a Vulkan client is killed
  mid-frame (BO unmapped while job runs) — teardown race, pre-existing.
- Real SMI/larb clocks + power domains instead of clk26m dummies.
- gamescope shutdown: drmModeRmFB EBADF (closes KMS fd before FBs) — cosmetic.
