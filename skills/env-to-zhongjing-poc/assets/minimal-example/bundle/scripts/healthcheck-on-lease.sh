#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-}"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:-}"
guide_path="${BRAINAFK_ENV_GUIDE:-}"
artifact_root="${BRAINAFK_ARTIFACT_ROOT:-}"

if [[ -z "$slot_json" || ! -f "$slot_json" ]]; then
  echo "missing BRAINAFK_ENV_SLOT_JSON" >&2
  exit 1
fi
if [[ -z "$bundle_root" || ! -d "$bundle_root" ]]; then
  echo "missing BRAINAFK_ENV_BUNDLE_ROOT" >&2
  exit 1
fi
if [[ -z "$guide_path" || ! -f "$guide_path" ]]; then
  echo "missing BRAINAFK_ENV_GUIDE" >&2
  exit 1
fi
if [[ -z "$artifact_root" || ! -d "$artifact_root" ]]; then
  echo "missing BRAINAFK_ARTIFACT_ROOT" >&2
  exit 1
fi

slot_id="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("slot_id",""))' "$slot_json")"
if [[ -z "$slot_id" ]]; then
  echo "slot_id is empty in $slot_json" >&2
  exit 1
fi

echo "healthy slot=$slot_id"
