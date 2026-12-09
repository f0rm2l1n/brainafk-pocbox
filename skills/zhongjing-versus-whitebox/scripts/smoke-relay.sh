#!/usr/bin/env bash
# Minimal concurrency test for the relay claim/release scripts.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/relay-smoke.XXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT

cp -a "$root/assets/relay/." "$tmp/"
mkdir -p "$tmp/slots/slot-1" "$tmp/slots/slot-2"

for i in 1 2 3; do
  (
    set +e
    "$tmp/bin/claim-slot.sh" --owner "task-$i" > "$tmp/claim-$i.out" 2>&1
    echo "$?" > "$tmp/claim-$i.rc"
  ) &
done
wait || true

success=0
for i in 1 2 3; do
  [ "$(cat "$tmp/claim-$i.rc")" = 0 ] && success=$((success + 1))
done
[ "$success" -eq 2 ] || { echo "FAIL: expected 2 successful claims, got $success"; exit 1; }

slot=""
owner=""
for i in 1 2 3; do
  if [ "$(cat "$tmp/claim-$i.rc")" = 0 ]; then
    slot="$(sed -n 's/^slot=//p' "$tmp/claim-$i.out")"
    owner="$(sed -n 's/^owner=//p' "$tmp/locks/$slot.lock/owner")"
    break
  fi
done

"$tmp/bin/release-slot.sh" "$slot" --owner wrong >/dev/null 2>&1 && {
  echo "FAIL: release with wrong owner succeeded"
  exit 1
}

"$tmp/bin/release-slot.sh" "$slot" --owner "$owner" >/dev/null
status="$("$tmp/bin/slot-status.sh")"
grep -q '^busy slot=' <<<"$status" || { echo "FAIL: status missing busy"; exit 1; }
grep -q '^free slot=' <<<"$status" || { echo "FAIL: status missing free"; exit 1; }

"$tmp/bin/claim-slot.sh" --owner task-4 > "$tmp/claim-4.out"
grep -q '^slot=slot-' "$tmp/claim-4.out" || { echo "FAIL: reclaim failed"; exit 1; }

echo "smoke-relay=ok"
