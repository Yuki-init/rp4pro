# gamescope at 60 fps (2026-12-11)

Result: vkcube under gamescope on DSI-1 went from 29.9 fps to 59.7 fps; KMS primary plane
flips 59.8/s; raw vblank 59.9 Hz (16.67-16.72 ms). Two independent causes, both fixed.

## 1. Lost vblank interrupts in deep CPU idle (kernel, mediatek_v2)
- Video-mode DSI: vblank = DSI FRAME_DONE (DSI_INTSTA bit 4). It fires at a steady 16.70 ms
  but the hardware drops it again within ~240 us; the line is level-triggered.
- CPU idle state mcusysoff has 1.5 ms exit latency (clusteroff 350 us). When the CPUs sit
  there, the pulse is gone before the GIC wakes -> vblank lost. drmWaitVBlank spacing was
  random 9-70 ms (~30 Hz); with states 1-3 disabled it was a clean 59.9 Hz.
  (Right after boot it is fine because deep idle is not used much yet.)
- Fix: mtk_drm_crtc.c holds cpu_latency_qos 100 us while vblank is enabled on crtc0
  (work item: enable/disable_vblank run under a spinlock). Idle screen -> vblank off after
  DRM's off-delay -> deep idle allowed again (verified: mcusysoff entries continue).
- Better long-term: a sticky vblank source (disp_mutex SOF / RDMA) instead of FRAME_DONE.

## 2. Valkyrie ran every compute dispatch on ONE shader core (Valhall v9 JM)
- jm/panvk_vX_cmd_dispatch.c and jm/panvk_vX_cmd_precomp.c hardcoded
  task_axis = Z, task_increment = 1: a 2D dispatch (Z = 1) is one task -> one core.
  SHADER_PWRACTIVE (0x13000240) showed core 21 busy 17.8 ms, the other 8 idle.
- gamescope's composite (compute) took 16.6 ms at 836 MHz (38.6 ms at 350 MHz) -> every
  commit missed the next vblank -> 30 Hz. Also made vkcube's jobs queue behind it.
- Fix: patches/valkyrie-0002-jm-v9-compute-task-split.patch ports the CSF path's
  calculate_task_axis_and_increment to JM (indirect: X axis, pan_calc_workgroups_per_task).
  Composite now ~4.5 ms, all 9 cores used. Affects every Vulkan compute dispatch on v9.
- Not checked: whether gallium panfrost (GL compute, /opt/valkyrie-gl) has the same issue.

## Tools (build/tools, build in the container, copy to /usr/local/bin)
flipprobe.c (vblank / page-flip timing; SWEEP=1 flip-latency sweep; HIST=1 histograms),
bitwatch.c (busy-poll a register, per-bit edge rate + high time), regrd.c (read phys regs),
fbwatch.c (KMS plane fb change rate from debugfs), gs-bench.sh (vkcube under gamescope:
fps + flip rate). Per-client GPU time: echo 1 > /sys/bus/platform/devices/13000000.mali/profiling,
then drm-engine-* in /proc/PID/fdinfo.
