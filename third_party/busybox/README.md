# BusyBox source archive

This directory preserves the Debian source package corresponding to the
BusyBox binary shipped by `euler_urma_kasan_qemu`.

Verify the archive before release:

```bash
sha256sum --check third_party/busybox/SHA256SUMS
```

The source package can be unpacked with:

```bash
dpkg-source -x third_party/busybox/busybox_1.35.0-4+deb12u1.dsc
```

See [`../../THIRD_PARTY_NOTICES.md`](../../THIRD_PARTY_NOTICES.md) for component
and license details.
