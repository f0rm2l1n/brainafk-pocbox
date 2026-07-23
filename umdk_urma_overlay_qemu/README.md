# UMDK URMA Overlay QEMU

This BrainAFK preset builds a UMDK overlay runtime from the scan's current
UMDK checkout plus a prepared openEuler URMA QEMU base environment.

The external asset input is only the base environment support layer:

- `base-runtime/rootfs.cpio`
- `base-runtime/sdk/olk_urma_kmod_sdk/abi-manifest.env`

Pass the asset archive in the preset hint as `KEY=value`, or through the
adapter-approved builder environment namespace:

```bash
BRAINAFK_POCBOX_BUILDER_UMDK_URMA_ASSET_ARCHIVE_PATH=/path/to/umdk-urma-overlay-min-test-assets.tar.zst
```

Advanced users may provide expanded paths instead:

```bash
BRAINAFK_POCBOX_BUILDER_URMA_RUNTIME_BUNDLE_PATH=/path/to/exported/euler_urma_runtime
BRAINAFK_POCBOX_BUILDER_URMA_KMOD_SDK_PATH=/path/to/exported/euler_urma_runtime/sdk/olk_urma_kmod_sdk
BRAINAFK_POCBOX_BUILDER_EXPECTED_ABI_ID=olk-6.6-a839ff-urma-kasan-arm64
```

BrainAFK always builds the UMDK userspace payload from the scan checkout. The
required payload covers:

- `src/ulock`
- `src/urma`
- `src/urpc`
- `src/usock`

CAM/ASC/Ascend operator support is explicitly optional for this preset. The
builder tries to configure `src/cam/comm_operator/ascend_kernels` when the ASC
CMake environment is available. If ASC is missing, phase2 records
`CAM_STATUS=missing_ascend_build_environment`, keeps the runtime available, and
reports CAM/ASC as unsupported to PoC/repair agents.

If a required URMA/DLock/URPC/UMS component cannot be built, phase2 marks the
environment unavailable instead of silently falling back to a partial runtime.

The preset does not rebuild the full OLK/URMA kernel. It reuses the prepared
base runtime and matching kmod SDK, builds `ums.ko` against that SDK, builds the
UMDK source payload, overlays both into the QEMU rootfs, and records host-side
healthcheck artifacts.

PoC and repair use an isolated runtime copy per session. The preset declares up
to 4-way parallelism, so multiple QEMU guests may run at the same time without
sharing writable initramfs, serial-log, or PoC artifact paths. The resulting
runtime is suitable for QEMU simulator validation only; it does not prove real
UDMA hardware, SVA, DMA datapath, UB fabric, or real UMS transparent TCP
acceleration. It also does not prove CAM/ASC behavior unless the generated
`environment_manifest.json` records `CAM_STATUS=built`.
