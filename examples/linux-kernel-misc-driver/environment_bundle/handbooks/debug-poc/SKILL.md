---
name: debug-poc
description: Collect the leased slot log and assess kernel KASAN evidence.
---

# Debug PoC

Collect the serial log from the same leased slot, then report whether it
contains a KASAN finding. Do not read or change another slot.

~~~bash
set -euo pipefail
slot_json="${BRAINAFK_ENV_SLOT_JSON:?}"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:?}"
artifact_root="${BRAINAFK_ARTIFACT_ROOT:?}"
remote_serial="$(jq -r '.logs.serial_log' "$slot_json")"
mkdir -p "$artifact_root"
"$bundle_root/scripts/ssh-copy-from.sh" "$remote_serial" \
  "$artifact_root/qemu-serial.log"
sha256sum "$artifact_root/qemu-serial.log" > "$artifact_root/evidence-index.txt"
grep -q 'module inserted' "$artifact_root/qemu-serial.log" && module=yes || module=no
grep -q 'guest ready' "$artifact_root/qemu-serial.log" && ready=yes || ready=no
grep -q 'BUG: KASAN:' "$artifact_root/qemu-serial.log" && kasan=yes || kasan=no
printf 'module=%s\nready=%s\nkasan=%s\n' "$module" "$ready" "$kasan" \
  > "$artifact_root/evidence-status.txt"
cat "$artifact_root/evidence-status.txt"
~~~

Interpret the result:

| Result | Meaning |
| --- | --- |
| module=yes, ready=yes, kasan=yes | The PoC reached a kernel memory error; cite the KASAN access and stack. |
| module=yes, ready=yes, kasan=no | The environment ran; the PoC has not demonstrated the reported issue. |
| module=no or ready=no | Diagnose the boot or asset failure before judging the PoC. |

Keep qemu-serial.log, its SHA-256 index, and the relevant KASAN lines as
evidence. KASAN instruments the kernel; it is distinct from userspace
-fsanitize=address.
