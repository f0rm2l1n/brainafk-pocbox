#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
example_root="$(cd "$script_dir/.." && pwd)"
slots_file="$example_root/slots/slots.jsonl"

test -f "$slots_file" || {
  echo "missing slots/slots.jsonl; run ./scripts/setup-devices.sh first" >&2
  exit 2
}

slot_json="$(mktemp)"
poc_src="$(mktemp --suffix=.c)"
inst_mod="$(mktemp --suffix=.c)"
artifact_root="$(mktemp -d)"
cleanup() {
  rm -f "$slot_json" "$poc_src" "$inst_mod"
  rm -rf "$artifact_root"
}
trap cleanup EXIT

head -n 1 "$slots_file" > "$slot_json"
export BRAINAFK_ENV_SLOT_JSON="$slot_json"
export BRAINAFK_ENV_BUNDLE_ROOT="$example_root/bundles/umdk-overlay"
export BRAINAFK_ENV_GUIDE="$BRAINAFK_ENV_BUNDLE_ROOT/docs/ENVIRONMENT_GUIDE.md"
export BRAINAFK_ARTIFACT_ROOT="$artifact_root"

# 1. Lifecycle preflight
"$BRAINAFK_ENV_BUNDLE_ROOT/scripts/cleanup-slot.sh" >/dev/null
"$BRAINAFK_ENV_BUNDLE_ROOT/scripts/activate-on-lease.sh" >/dev/null
"$BRAINAFK_ENV_BUNDLE_ROOT/scripts/healthcheck-on-lease.sh"

# 2. Instrument and rebuild urma_sim.ko against olk_urma_kmod_sdk
sed 's/pr_info("brainafk urma_sim loaded/pr_err("brainafk urma_sim instrumented_urma_sim=yes loaded/' \
  "$example_root/runtime/simulator/urma_sim.c" > "$inst_mod"
"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/compile-module/scripts/build-module.sh" \
  "$inst_mod" urma_sim >/dev/null

# 3. Compile a minimal static ARM64 PoC checking /dev/uburma/brainafk_urma0
cat > "$poc_src" <<'EOF'
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
    int fd = open("/dev/uburma/brainafk_urma0", O_RDWR);
    printf("smoke_poc: open /dev/uburma/brainafk_urma0 fd=%d\n", fd);
    if (fd >= 0) {
        close(fd);
        return 0;
    }
    return 1;
}
EOF

"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/compile-poc/scripts/build-poc.sh" "$poc_src" poc >/dev/null
QEMU_TIMEOUT_SECONDS="${QEMU_TIMEOUT_SECONDS:-180}" \
  "$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/run-poc/scripts/run-poc.sh" >/dev/null
"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/debug-poc/scripts/collect-evidence.sh" >/dev/null

grep -q "BrainAFK URMA PoC initramfs ready" "$artifact_root/qemu-serial.log"
grep -q "instrumented_urma_sim=yes" "$artifact_root/qemu-serial.log"
grep -q "smoke_poc: open /dev/uburma/brainafk_urma0 fd=" "$artifact_root/qemu-serial.log"
grep -q "BrainAFK PoC exit status=0" "$artifact_root/qemu-serial.log"

# 4. Restore clean slot baseline
"$BRAINAFK_ENV_BUNDLE_ROOT/scripts/cleanup-slot.sh" >/dev/null
"$BRAINAFK_ENV_BUNDLE_ROOT/scripts/healthcheck-on-lease.sh" >/dev/null

echo "smoke-test=ok"
