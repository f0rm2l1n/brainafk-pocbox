---
name: run-poc
description: Boot the leased QEMU slot and run its staged C PoC.
---

# Run PoC

Run the static ELF staged by compile-poc on the leased slot. Do not select or
operate another slot.

~~~bash
set -euo pipefail
slot_json="${BRAINAFK_ENV_SLOT_JSON:?}"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:?}"
artifact_root="${BRAINAFK_ARTIFACT_ROOT:?}"
slot_id="$(jq -r '.slot_id' "$slot_json")"
mkdir -p "$artifact_root"
set +e
"$bundle_root/scripts/ssh-exec.sh" \
  env QEMU_TIMEOUT_SECONDS="${QEMU_TIMEOUT_SECONDS:-90}" \
  pocenv-run --slot "$slot_id" > "$artifact_root/run.stdout.log" 2>&1
run_exit=$?
set -e
"$bundle_root/scripts/ssh-copy-from.sh" \
  "$(jq -r '.logs.serial_log' "$slot_json")" \
  "$artifact_root/qemu-serial.log"
printf 'run_exit=%s\n' "$run_exit" > "$artifact_root/run-status.txt"
grep -q 'module inserted' "$artifact_root/qemu-serial.log"
grep -q 'guest ready' "$artifact_root/qemu-serial.log"
~~~

Exit 0 means the guest shut down cleanly; 124 means the timeout elapsed. Both
can produce a usable log. The serial log must show the module loaded and the
guest reached its ready state. A BUG: KASAN: report is the PoC result, not a
requirement for environment readiness.
