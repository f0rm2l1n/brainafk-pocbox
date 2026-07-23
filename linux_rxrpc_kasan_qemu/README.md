# Linux 7.0-rc3 RxRPC KASAN deterministic preset

This preset prepares a reusable Linux kernel/QEMU runtime for the fixed
`linux-7.0-rc3` benchmark snapshot that targets `net/rxrpc`.

Preset scope:

- Docker-backed kernel build in a separate `O=` workspace
- KASAN-enabled `bzImage` and `vmlinux` export
- minimal BusyBox initramfs packaging with loopback configured
- deterministic RxGK lab assets under `/opt/brainafk/rxgk-lab`
- QEMU smoke boot validation during phase2
- a reusable toolchain/runtime image for later phase5 PoC work

Out of scope by default:

- full distro guest userspace
- in-guest Kerberos KDC service
- bundled kernel source tree inside the reusable runtime
- hardware-backed execution
- claiming validated evidence from guest-only debug hooks alone

The final runtime intentionally keeps the Linux/QEMU baseline bundle separate
from the writable per-finding workspace. Phase5 and repair use a fresh managed
Docker container per finding, mount the prepared runtime bundle read-only, and
perform kernel rebuilds plus QEMU execution inside that container. The manifest
records the external benchmark snapshot root so the runtime can mount a writable
source workspace with the matching provenance when needed.

RxGK support is deliberately fixture-oriented. The guest ships a small
`rxgk-load-keys` helper plus parser-valid `rxrpc_s` and `rxrpc` payloads so PoC
authors do not have to rediscover the Linux 7.0-rc3 key formats. These fixtures
are useful for building honest socket/network reproducers, but they are not a
claim that a full Kerberos deployment or encrypted RxGK handshake has already
been validated.
