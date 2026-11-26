# xiaoO CLI

`xiaoo-v0.3.0.xz` contains `/usr/bin/xiaoo` extracted from the official
`xiaoO-0.3.0-1.oe2403sp3.x86_64.rpm` release asset:

- Release: `https://gitcode.com/openeuler/xiaoO/releases/v0.3.0`
- RPM SHA-256: `b079e8dbc29be94b3ef523c86b38dee579467c0930ee3ff7f655219509b86ef1`
- Compressed CLI SHA-256: `60ad1d0abbcb22151afe318ec7b7903a18112bb2e7a3f33b06800c14c98b5163`
- Uncompressed CLI SHA-256: `65c98bba842978eb15a3ca09b0908f427e8e4e9c1f0e6f612949a2c1b884c9ef`

The binary targets Linux x86_64 and requires glibc 2.34 or newer.

v0.3.0 is the first bundled release with model request-header support
(`[llm.request_header]` / `[llm.request_header_env]`). The example requires
this version when running with `--llm-header`.
