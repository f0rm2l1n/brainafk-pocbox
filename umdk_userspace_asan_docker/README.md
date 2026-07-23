# UMDK userspace project deterministic preset

This preset prepares a reusable Docker-backed userspace project environment for
the `umdk` checkout and validates that the selected source tree can complete
the expected userspace CMake ASAN configure/build flow inside that environment.

Preset scope:

- `umdk` userspace project rebuilds under `/workspace/code`
- ASAN-enabled project configure/build flow under `/workspace/build/asan`
- BrainAFK fake UB provider injection through `LD_PRELOAD` for userspace
  control-plane startup checks
- mounted-workspace phase5 and repair validation against the project checkout
- project-level helper commands and runtime contract export for later phases

Out of scope by default:

- kernel module compilation
- real UB/URMA driver setup or hardware-backed runtime validation
- DMA data movement, SVA/UMMU behavior, remote UB fabric peers, or hardware
  CQE/IMM injection

The preset intentionally disables the hardware-dependent build paths during the
default validation build (`BUILD_UDMA=disable`, `BUILD_UMS_KMOD=disable`) so
phase2 can deterministically confirm the `umdk` userspace project environment
on a normal Docker host.

The fake UB provider is a control-plane fixture, not a hardware simulator. It
intercepts `/dev/uburma*` and `/dev/ubcore*` access inside the PoC container so
UMDK userspace code can move past provider/device bootstrap and reach real
URPC/DLock/UMS userspace handlers when a finding only needs those boundaries.
PoCs should include `/artifacts/brainafk-umdk-fake-ub.log` and service logs as
evidence when this fixture is involved. Findings that require real DMA, SVA,
remote fabric behavior, hardware completions, or kernel UMS modules must remain
blocked or move to a hardware-backed lab.

The default validation target set is intentionally limited to the stable core
userspace libraries and helper artifacts that make later patch/rebuild
workflows practical. Warning-sensitive admin/tool binaries and hardware-bound
paths are left for phase5 on-demand rebuilds instead of being treated as a
phase2 readiness gate.
