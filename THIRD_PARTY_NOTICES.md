# Third-party notices

The repository-level `LICENSE` applies only to first-party PocBox Materials.
The components below retain their own copyright and license terms.

## BusyBox

The `euler_urma_kasan_qemu` preset contains a Debian BusyBox binary at:

```text
euler_urma_kasan_qemu/runtime/rootfs/bin/busybox
```

It is the arm64 binary from Debian package `busybox-static`
`1:1.35.0-4+deb12u1+b1`. BusyBox is licensed under GNU GPL version 2. A copy
of the license is stored at
[`LICENSES/GPL-2.0-only.txt`](LICENSES/GPL-2.0-only.txt).

The corresponding Debian source package is vendored in
[`third_party/busybox/`](third_party/busybox/):

- `busybox_1.35.0.orig.tar.bz2`
- `busybox_1.35.0-4+deb12u1.debian.tar.xz`
- `busybox_1.35.0-4+deb12u1.dsc`

Upstream project: <https://busybox.net/>

Debian source page:
<https://sources.debian.org/src/busybox/1%3A1.35.0-4%2Bdeb12u1/>

The binary revision contains a rebuild suffix while its corresponding source
version is `1:1.35.0-4+deb12u1`. The original source archive and Debian
packaging above provide the complete corresponding source and build
configuration for that package family.

## SPDX-marked source files

Individual source files may carry SPDX license identifiers. In particular,
`euler_urma_kasan_qemu/runtime/simulator/urma_sim.c` declares
`GPL-2.0-only`. Its applicable license text is
[`LICENSES/GPL-2.0-only.txt`](LICENSES/GPL-2.0-only.txt).

Files without a third-party notice or an independent license header remain
covered by the repository-level `LICENSE`.
