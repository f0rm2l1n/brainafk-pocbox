# openEuler URMA KASAN QEMU Runtime

This resource backs the `euler_urma_kasan_qemu` deploy preset.

The BrainAFK phase2 builder runs a Docker-backed build against the selected OLK
checkout. Users do not provide a local seed runtime. The builder keeps the
source checkout read-only, uses a separate kernel `O=` build directory, compiles
the URMA modules and `urma_sim.ko`, generates a minimal initramfs, and exports a
slim final runtime: QEMU launcher, kernel image, rootfs/initramfs, vmlinux,
runtime modules, helper scripts, manifest, logs, artifacts, and
`sdk/olk_urma_kmod_sdk`.

BrainAFK sets `INCLUDE_UMDK_OVERLAY=0` for this preset. UMDK userspace payloads
and `ums.ko` overlays are built by the separate `umdk_urma_overlay_qemu` preset
from an existing exported runtime and SDK. This avoids rebuilding the full OLK
runtime for each UMDK test.

The base initramfs vendors an `AArch64` static BusyBox binary under
`rootfs/bin/busybox`. The builder must use that asset directly; it must not
copy `/bin/busybox` from the host/container, otherwise the guest can fail with
`Failed to execute /init (error -8)` due to an architecture mismatch.

The simulator source is an out-of-tree URMA device provider. It registers a
synthetic `ubcore_device` named `brainafk_urma0`, so loading `ubcore`, `uburma`
and `urma_sim` should cause uburma to expose `/dev/uburma/brainafk_urma0`.
It supports only device discovery, query/status, config, and ucontext
allocation/freeing plus a minimal JFC create/rearm/destroy lifecycle for UMS
module smoke coverage. It must not be treated as real UDMA hardware, SVA, DMA,
completion queue, segment, Jetty, or transport data-path coverage unless it has
been extended and the runtime health output proves the capability.

`runtime/scripts/build-umdk-urma-package.sh` is retained as an operator helper
for producing a UMDK userspace package when preparing an overlay manually. The
base preset does not invoke it.
