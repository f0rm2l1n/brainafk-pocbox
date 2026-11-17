---
name: compile-poc
description: Build a static AArch64 C PoC for the leased QEMU slot.
---

# Compile PoC

Build a static ARM64 ELF and place it in the leased slot's `poc_in/` directory.
Use only the slot in `$BRAINAFK_ENV_SLOT_JSON`.

```bash
set -euo pipefail
slot_json="${BRAINAFK_ENV_SLOT_JSON:?}"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:?}"
artifact_root="${BRAINAFK_ARTIFACT_ROOT:?}"
slot_id="$(jq -r '.slot_id' "$slot_json")"
mkdir -p "$artifact_root"
"$bundle_root/scripts/ssh-exec.sh" pocenv-verify --slot "$slot_id" \
  | tee "$artifact_root/slot-validation.log"
"$bundle_root/scripts/ssh-build.sh" --include ./src/zhongjing_sec_vuln_ioctl.h ./poc.c poc \
  | tee "$artifact_root/compile.log"
```

The remote build helper uses the slot host's complete AArch64 cross toolchain
and stages `poc` in this slot. The guest has no shared libraries, so the binary
must be statically linked. To include a local header, pass
`--include ./header.h` before the source path.

Success: verification reports `remote-verification=ok`, and `compile.log`
reports the built ELF path. The guest runs this binary as `/poc` during the
`run-poc` step.
