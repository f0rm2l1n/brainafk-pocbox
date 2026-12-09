#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
slot_source="${1:-$repo_root/slots/slots.jsonl}"

if [ ! -f "$slot_source" ]; then
  echo "missing slots/slots.jsonl; run scripts/setup-devices.sh first" >&2
  exit 2
fi

selected_slot="$(mktemp)"
cleanup_on_exit() {
  exit_code=$?
  if [ -s "$selected_slot" ] && [ "$exit_code" -ne 0 ]; then
    "$script_dir/cleanup-slot.sh" "$selected_slot" >/dev/null 2>&1 || true
  fi
  rm -f "$selected_slot"
  exit "$exit_code"
}
trap cleanup_on_exit EXIT

"$script_dir/select-slot.sh" "$slot_source" "${SLOT_ID:-}" > "$selected_slot"
export POCENV_ENV_SLOT_JSON="$selected_slot"
export POCENV_ENV_BUNDLE_ROOT="$repo_root/environment_bundle"
"$script_dir/validate-slot.sh" "$selected_slot" >/dev/null

slot_id="$(jq -r '.slot_id' "$selected_slot")"
artifact_root="${POCENV_ARTIFACT_ROOT:-$repo_root/artifacts/evidence/$slot_id}"
mkdir -p "$artifact_root"

"$script_dir/verify-artifacts.sh" >/dev/null
"$script_dir/cleanup-slot.sh" "$selected_slot" >/dev/null

# Cross-compile the validation-only fixture on the remote slot HOST (complete
# Debian cross toolchain), staging it directly into the slot's poc_in as /poc.
"$repo_root/environment_bundle/handbooks/compile-poc/scripts/ssh-build.sh" "$selected_slot" \
  --include "$repo_root/src/zhongjing_sec_vuln_ioctl.h" \
  "$repo_root/../../harness/linux-kernel-misc-driver/trigger.c" poc >/dev/null

# If kbuild headers are prepared, also test instrumenting and rebuilding vuln_misc.ko.
kbuild_ready=no
if [ -s "$repo_root/artifacts/shared/kbuild/include/generated/autoconf.h" ]; then
  kbuild_ready=yes
  inst_mod="$(mktemp --suffix=.c)"
  sed 's/pr_info("zhongjing_sec_vuln_misc: registered/pr_err("zhongjing_sec_vuln_misc: instrumented_ko=yes; registered/' \
    "$repo_root/src/vuln_misc.c" > "$inst_mod"
  "$repo_root/environment_bundle/handbooks/compile-module/scripts/ssh-build-module.sh" "$selected_slot" \
    --include "$repo_root/src/zhongjing_sec_vuln_ioctl.h" \
    "$inst_mod" >/dev/null
  rm -f "$inst_mod"
fi

# Boot the guest and let the fixture run under KASAN.
set +e
QEMU_TIMEOUT_SECONDS="${QEMU_TIMEOUT_SECONDS:-600}" QEMU_MEMORY_MB="${QEMU_MEMORY_MB:-1024}" \
  "$script_dir/run.sh" "$selected_slot" > "$artifact_root/run.stdout.log" 2>&1
run_exit=$?
set -e
if [ "$run_exit" -ne 0 ] && [ "$run_exit" -ne 124 ]; then
  cat "$artifact_root/run.stdout.log" >&2
  exit "$run_exit"
fi

POCENV_ARTIFACT_ROOT="$artifact_root" "$script_dir/collect-evidence.sh" "$selected_slot" >/dev/null
grep -q 'module inserted' "$artifact_root/qemu-serial.log"
grep -q 'guest ready' "$artifact_root/qemu-serial.log"
grep -q 'BUG: KASAN:' "$artifact_root/qemu-serial.log"
if [ "$kbuild_ready" = yes ]; then
  grep -q 'instrumented_ko=yes' "$artifact_root/qemu-serial.log"
fi

cleanup_output="$("$script_dir/cleanup-slot.sh" "$selected_slot")"
printf '%s\n' "$cleanup_output" > "$artifact_root/cleanup.log"
grep -q 'rootfs_restored=yes' "$artifact_root/cleanup.log"

cat "$artifact_root/evidence-status.txt"
echo "run_exit=$run_exit"
echo "kasan=yes"
echo "smoke-test=ok"
