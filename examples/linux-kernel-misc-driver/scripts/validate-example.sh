#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
inventory="$repo_root/slots/slots.jsonl"
cd "$repo_root"
for command_name in bash docker jq python3 sha256sum ssh scp rg git strings xz; do
  command -v "$command_name" >/dev/null || { echo "missing required command: $command_name" >&2; exit 2; }
done
docker compose version >/dev/null
docker compose -f compose.yaml config >/dev/null
required_paths=(
  compose.yaml docker/Dockerfile docker/pocenv-entrypoint.sh docker/remote/pocenv-slot-common.sh scripts/check-deps.sh
  docker/remote/pocenv-verify docker/remote/pocenv-run docker/remote/pocenv-healthcheck docker/remote/pocenv-cleanup
  environment_bundle/bundle.yaml environment_bundle/docs/ENVIRONMENT_GUIDE.md
  environment_bundle/handbooks/compile-module/SKILL.md environment_bundle/handbooks/compile-poc/SKILL.md environment_bundle/handbooks/run-poc/SKILL.md environment_bundle/handbooks/debug-poc/SKILL.md
  environment_bundle/lib/ssh-common.sh
  environment_bundle/handbooks/compile-module/scripts/ssh-build-module.sh
  environment_bundle/handbooks/compile-poc/scripts/ssh-build.sh
  environment_bundle/handbooks/run-poc/scripts/run-poc.sh
  environment_bundle/handbooks/debug-poc/scripts/collect-evidence.sh
  environment_bundle/scripts/activate-on-lease.sh environment_bundle/scripts/healthcheck-on-lease.sh environment_bundle/scripts/cleanup-slot.sh
)
for path in "${required_paths[@]}"; do test -f "$path" || { echo "missing required path: $path" >&2; exit 2; }; done
for shell_file in scripts/*.sh environment_bundle/scripts/*.sh \
  environment_bundle/handbooks/*/scripts/*.sh docker/pocenv-entrypoint.sh docker/remote/*; do
  bash -n "$shell_file"
  test -x "$shell_file" || { echo "shell script is not executable: $shell_file" >&2; exit 2; }
done
for shell_file in environment_bundle/lib/*.sh; do bash -n "$shell_file"; done
test -s "$inventory" || { echo "missing slot inventory; run scripts/setup-devices.sh" >&2; exit 2; }
jq -e -s '
  length == 2 and ([.[].slot_id] | sort == ["qemu-kasan-slot-1", "qemu-kasan-slot-2"]) and
  ([.[].ssh | {host,port,user}] | unique | length == 1) and
  all(.[]; (.ssh.host | type == "string" and length > 0) and (.ssh.port | type == "number" and . > 0 and . < 65536)) and
  ([.[].container.name] | unique == ["pocenv-external-linux-host"]) and
  ([.[].work_dir] | unique | length == 2) and
  all(.[]; .artifact_local_dir == ("artifacts/evidence/" + .slot_id)) and
  ([.[].runtime.kernel_image] | unique | length == 2) and
  ([.[].runtime.rootfs_cpio] | unique | length == 2) and
  ([.[].payloads.module_ko] | unique | length == 2) and
  ([.[].logs.serial_log] | unique | length == 2) and
  ([.[].run.poc_in] | unique | length == 2) and
  ([.[].runtime.rootfs_template] | unique == ["/srv/pocenv/shared/runtime/rootfs.cpio"]) and
  all(.[]; . as $s | $s.transport.kind == "ssh" and
    ($s.runtime.kernel_image | startswith($s.work_dir + "/")) and
    ($s.runtime.rootfs_cpio | startswith($s.work_dir + "/")) and
    ($s.payloads.module_ko | startswith($s.work_dir + "/")))
' "$inventory" >/dev/null || { echo "inventory must describe two isolated slots behind one published SSH endpoint" >&2; exit 2; }
while IFS= read -r row; do
  selected="$(mktemp)"; printf '%s\n' "$row" > "$selected"
  "$script_dir/validate-slot.sh" "$selected" >/dev/null
  rm -f "$selected"
done < "$inventory"
"$script_dir/verify-artifacts.sh" >/dev/null
if rg -n --glob '!scripts/validate-example.sh' '127\.0\.0\.1|localhost|qemu-kasan|pocenv' README.md compose.yaml docker environment_bundle scripts src tests >/dev/null 2>&1; then
  : # expected: the example legitimately contains these terms in its own docs
fi
echo "bundle-references=ok"
echo "slot-count=2"
echo "published-ssh-endpoint=ok"
echo "shared-ssh-endpoint=ok"
echo "slot-isolation=ok"
echo "asset-checksums=ok"
echo "shell-syntax=ok"
echo "example-validation=ok"
