#!/usr/bin/env python3
"""Validate and package Zhongjing/BrainAFK external deliverables (bundle + slots.jsonl).

Mirrors the real validation rules in brainafk-next's external_contract.py and
environment_uploads.py without requiring brainafk to be installed.

Usage:
    python3 scripts/validate_deliverables.py --bundle-root /path/to/bundle --slots /path/to/slots.jsonl
    python3 scripts/validate_deliverables.py --bundle-root /path/to/bundle --slots /path/to/slots.jsonl --run-healthcheck
    python3 scripts/validate_deliverables.py --bundle-root /path/to/bundle --slots /path/to/slots.jsonl --export-zip /tmp/environment_bundle.zip
"""

from __future__ import annotations

import argparse
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path
from typing import Any

import yaml

MAX_BUNDLE_ZIP_BYTES = 100 * 1024 * 1024
MAX_SLOTS_JSONL_BYTES = 10 * 1024 * 1024
MAX_EXTRACTED_BYTES = 500 * 1024 * 1024
MAX_ARCHIVE_MEMBERS = 10_000
MAX_EXTERNAL_SLOTS = 1_000
HEALTHCHECK_TIMEOUT_SECONDS = 60

_SKILL_FRONTMATTER_KEYS = {"name", "description", "license", "allowed-tools", "metadata"}
_SKILL_NAME_PATTERN = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
_SKILL_NAME_MAX_LENGTH = 64
_SKILL_DESCRIPTION_MAX_LENGTH = 1024
_DEPRECATED_PLACEHOLDERS = ("${POCENV_ENV_BUNDLE_ROOT}", "$POCENV_ENV_BUNDLE_ROOT")


def _safe_bundle_path(bundle_root: Path, raw: object) -> Path | None:
    text = str(raw or "").strip()
    if not text:
        return None
    path = Path(text).expanduser()
    if not path.is_absolute():
        path = bundle_root / path
    resolved = path.resolve()
    try:
        resolved.relative_to(bundle_root)
    except ValueError:
        return None
    return resolved


def _scan_slots_for_deprecated_placeholders(value: object) -> bool:
    if isinstance(value, str):
        return any(tok in value for tok in _DEPRECATED_PLACEHOLDERS)
    if isinstance(value, dict):
        return any(_scan_slots_for_deprecated_placeholders(v) for v in value.values())
    if isinstance(value, list):
        return any(_scan_slots_for_deprecated_placeholders(v) for v in value)
    return False


def validate_slots_file(
    slots_path: Path,
    *,
    bundle_root: Path | None,
    errors: list[str],
    warnings: list[str],
) -> list[dict[str, object]]:
    if not slots_path.is_file():
        errors.append(f"slots.jsonl not found: {slots_path}")
        return []
    if not slots_path.name.lower().endswith(".jsonl"):
        warnings.append(f"slots filename should end with .jsonl for Web upload: {slots_path.name}")
    size = slots_path.stat().st_size
    if size == 0:
        errors.append(f"slots.jsonl is empty: {slots_path}")
        return []
    if size > MAX_SLOTS_JSONL_BYTES:
        errors.append(f"slots.jsonl exceeds 10 MiB ({size} bytes): {slots_path}")

    slots: list[dict[str, object]] = []
    seen: set[str] = set()
    for line_number, line in enumerate(slots_path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        try:
            payload = json.loads(line)
        except json.JSONDecodeError as exc:
            errors.append(f"slots.jsonl:{line_number}: invalid JSON: {exc}")
            continue
        if not isinstance(payload, dict):
            errors.append(f"slots.jsonl:{line_number}: slot row must be a JSON object")
            continue
        slot_id = str(payload.get("slot_id") or "").strip()
        if not slot_id:
            errors.append(f"slots.jsonl:{line_number}: missing or empty slot_id")
            continue
        if slot_id in seen:
            errors.append(f"slots.jsonl:{line_number}: duplicate slot_id {slot_id!r}")
            continue
        seen.add(slot_id)
        if _scan_slots_for_deprecated_placeholders(payload):
            errors.append(
                f"slots.jsonl:{line_number}: slot {slot_id!r} uses unsupported "
                "${{POCENV_ENV_BUNDLE_ROOT}}; platform does not expand placeholders in slots.jsonl "
                "(use relative paths and resolve via $BRAINAFK_ENV_BUNDLE_ROOT in scripts)"
            )
        if bundle_root is not None:
            ssh = payload.get("ssh")
            if isinstance(ssh, dict):
                for key in ("identity_file", "known_hosts_file"):
                    val = ssh.get(key)
                    if isinstance(val, str) and val.strip() and not any(
                        tok in val for tok in _DEPRECATED_PLACEHOLDERS
                    ):
                        p = Path(os.path.expanduser(val.strip()))
                        if not p.is_absolute():
                            p = bundle_root / p
                        if not p.is_file():
                            errors.append(
                                f"slots.jsonl:{line_number}: slot {slot_id!r} ssh.{key} not found: {p}"
                            )
        slots.append({"slot_id": slot_id, "payload": payload})

    if not slots and not errors:
        errors.append(f"slots.jsonl has no valid slots: {slots_path}")
    if len(slots) > MAX_EXTERNAL_SLOTS:
        errors.append(f"slots.jsonl has {len(slots)} slots, exceeding limit {MAX_EXTERNAL_SLOTS}")
    return slots


def _check_handbook_skill(
    *,
    skill_dir: Path,
    bundle_root: Path,
    guide_labels: str,
    guide_text: str,
    errors: list[str],
    warnings: list[str],
) -> None:
    skill_md = skill_dir / "SKILL.md"
    if not skill_md.is_file():
        return
    rel = skill_md.relative_to(bundle_root).as_posix()
    lines = skill_md.read_text(encoding="utf-8").splitlines(keepends=True)
    if not lines or lines[0].strip() != "---":
        errors.append(f"handbook {rel}: missing YAML frontmatter (will be silently skipped)")
        return
    closing = next((i for i, ln in enumerate(lines[1:], 1) if ln.strip() == "---"), None)
    if closing is None:
        errors.append(f"handbook {rel}: unclosed YAML frontmatter (will be silently skipped)")
        return
    try:
        raw = yaml.safe_load("".join(lines[1:closing]))
    except yaml.YAMLError as exc:
        errors.append(f"handbook {rel}: invalid YAML frontmatter: {exc}")
        return
    if not isinstance(raw, dict) or any(not isinstance(k, str) for k in raw):
        errors.append(f"handbook {rel}: frontmatter must be a string-keyed mapping")
        return
    extra_keys = set(raw) - _SKILL_FRONTMATTER_KEYS
    if extra_keys:
        errors.append(
            f"handbook {rel}: unsupported frontmatter keys {sorted(extra_keys)} "
            "(platform will silently skip this handbook)"
        )
        return
    name = raw.get("name")
    desc = raw.get("description")
    if not isinstance(name, str) or not isinstance(desc, str):
        errors.append(f"handbook {rel}: name and description must be strings")
        return
    name = name.strip()
    desc = desc.strip()
    if not name or len(name) > _SKILL_NAME_MAX_LENGTH or not _SKILL_NAME_PATTERN.fullmatch(name):
        errors.append(
            f"handbook {rel}: invalid name {name!r} (must match ^[a-z0-9]+(?:-[a-z0-9]+)*$, <=64)"
        )
    if not desc or desc.startswith("[TODO:") or "<" in desc or ">" in desc:
        errors.append(
            f"handbook {rel}: description must be non-empty, not start with '[TODO:', "
            "and must not contain '<' or '>'"
        )
    restriction = (
        "仅当 BrainAFK 当前任务类型为 phase5a_poc，当前任务已分配 external environment "
        f"slot，且 $BRAINAFK_ENV_GUIDE（{guide_labels or 'bundle guide'}）明确引用 "
        f"{rel}，同时 $BRAINAFK_ENV_BUNDLE_ROOT 等于 {bundle_root} 时使用。"
        "必须先读取该 Guide；不得用于其他任务类型。"
    )
    total_len = len(f"{desc} {restriction}")
    if total_len > _SKILL_DESCRIPTION_MAX_LENGTH:
        errors.append(
            f"handbook {rel}: description + platform restriction is {total_len} chars "
            f"(>{_SKILL_DESCRIPTION_MAX_LENGTH}); platform will silently skip it"
        )
    if guide_text and rel not in guide_text and skill_dir.name not in guide_text:
        warnings.append(
            f"handbook {rel}: not referenced in guide; wrapper instructs agent not to use unreferenced handbooks"
        )


def validate_bundle_dir(
    bundle_root: Path,
    *,
    require_healthcheck_hook: bool,
    errors: list[str],
    warnings: list[str],
) -> tuple[dict[str, Any], list[Path], dict[str, Path]]:
    if not bundle_root.is_dir():
        errors.append(f"bundle root is not a directory: {bundle_root}")
        return {}, [], {}

    # Check symlinks, member count, total size, and duplicate bundle.yaml
    member_count = 0
    total_bytes = 0
    bundle_yamls: list[Path] = []
    for path in sorted(bundle_root.rglob("*")):
        member_count += 1
        if path.is_symlink():
            errors.append(f"bundle contains symlink (forbidden in Web upload ZIP): {path.relative_to(bundle_root)}")
            continue
        if path.is_file():
            total_bytes += path.stat().st_size
            if path.name == "bundle.yaml":
                bundle_yamls.append(path)

    if member_count > MAX_ARCHIVE_MEMBERS:
        errors.append(f"bundle has {member_count} members, exceeding {MAX_ARCHIVE_MEMBERS}")
    if total_bytes > MAX_EXTRACTED_BYTES:
        errors.append(f"bundle total size {total_bytes} bytes exceeds 500 MiB")
    if len(bundle_yamls) > 1:
        rels = ", ".join(p.relative_to(bundle_root).as_posix() for p in bundle_yamls)
        errors.append(f"bundle contains multiple bundle.yaml files: {rels}")

    bundle_yaml_path = bundle_root / "bundle.yaml"
    if not bundle_yaml_path.is_file():
        errors.append(f"bundle.yaml not found at bundle root: {bundle_yaml_path}")
        return {}, [], {}

    try:
        bundle = yaml.safe_load(bundle_yaml_path.read_text(encoding="utf-8")) or {}
    except yaml.YAMLError as exc:
        errors.append(f"bundle.yaml parse error: {exc}")
        return {}, [], {}
    if not isinstance(bundle, dict):
        errors.append("bundle.yaml must be a YAML mapping")
        return {}, [], {}

    # Validate documents.guide
    guide_paths: list[Path] = []
    documents = bundle.get("documents")
    raw_guides: list[object] = []
    if isinstance(documents, dict):
        guide_val = documents.get("guide")
        if isinstance(guide_val, list):
            raw_guides.extend(guide_val)
        elif guide_val:
            raw_guides.append(guide_val)
    elif isinstance(documents, list):
        raw_guides.extend(documents)
    if not raw_guides and (bundle_root / "ENVIRONMENT_GUIDE.md").is_file():
        raw_guides.append("ENVIRONMENT_GUIDE.md")
    for raw in raw_guides:
        resolved = _safe_bundle_path(bundle_root, raw)
        if resolved is None:
            errors.append(f"documents.guide path escapes bundle root: {raw}")
        elif not resolved.is_file():
            errors.append(f"documents.guide file not found: {resolved}")
        else:
            guide_paths.append(resolved)
    if not guide_paths:
        warnings.append("no guide document declared or found at ENVIRONMENT_GUIDE.md")

    # Validate framework.hooks
    hooks: dict[str, Path] = {}
    framework = bundle.get("framework")
    if framework is not None:
        if not isinstance(framework, dict):
            errors.append("bundle.yaml: framework must be a mapping")
        else:
            raw_hooks = framework.get("hooks")
            if raw_hooks is not None:
                if not isinstance(raw_hooks, dict):
                    errors.append("bundle.yaml: framework.hooks must be a mapping")
                else:
                    for name, raw_path in raw_hooks.items():
                        resolved = _safe_bundle_path(bundle_root, raw_path)
                        if resolved is None:
                            errors.append(f"framework.hooks.{name} escapes bundle root: {raw_path}")
                        elif not resolved.is_file():
                            errors.append(f"framework.hooks.{name} not found: {resolved}")
                        else:
                            if not os.access(resolved, os.X_OK):
                                errors.append(f"framework.hooks.{name} is not executable (+x): {resolved}")
                            first_line = resolved.read_bytes().splitlines()[:1]
                            if not first_line or not first_line[0].startswith(b"#!"):
                                warnings.append(f"framework.hooks.{name} missing shebang (#!): {resolved}")
                            hooks[str(name)] = resolved

    if require_healthcheck_hook and "healthcheck_on_lease" not in hooks:
        errors.append("bundle.yaml must declare framework.hooks.healthcheck_on_lease")

    # Validate handbooks
    guide_labels = ", ".join(p.relative_to(bundle_root).as_posix() for p in guide_paths)
    guide_text = guide_paths[0].read_text(encoding="utf-8") if guide_paths else ""
    handbooks_root = bundle_root / "handbooks"
    if handbooks_root.is_dir():
        for child in sorted(handbooks_root.iterdir(), key=lambda p: p.name):
            if child.is_dir() and not child.is_symlink():
                _check_handbook_skill(
                    skill_dir=child,
                    bundle_root=bundle_root,
                    guide_labels=guide_labels,
                    guide_text=guide_text,
                    errors=errors,
                    warnings=warnings,
                )

    return bundle, guide_paths, hooks


def run_healthcheck_simulation(
    *,
    bundle_root: Path,
    guide_paths: list[Path],
    hook_path: Path,
    slots: list[dict[str, object]],
) -> bool:
    guide_text = guide_paths[0].read_text(encoding="utf-8") if guide_paths else ""
    all_ok = True
    with tempfile.TemporaryDirectory(prefix="brainafk-hc-sim-") as tmp:
        health_root = Path(tmp)
        guide_file = health_root / "ENVIRONMENT_GUIDE.md"
        guide_file.write_text(guide_text, encoding="utf-8")
        for idx, slot in enumerate(slots, 1):
            slot_id = str(slot["slot_id"])
            scratch = health_root / f"slot-{idx:04d}"
            artifacts = scratch / "artifacts"
            artifacts.mkdir(parents=True, mode=0o700)
            slot_file = scratch / "environment-slot.json"
            payload = dict(slot["payload"])  # type: ignore[arg-type]
            payload.setdefault("slot_id", slot_id)
            slot_file.write_text(
                json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
                encoding="utf-8",
            )
            slot_file.chmod(0o600)
            env = {
                **os.environ,
                "BRAINAFK_ENV_SLOT_JSON": str(slot_file),
                "BRAINAFK_ENV_BUNDLE_ROOT": str(bundle_root),
                "BRAINAFK_ARTIFACT_ROOT": str(artifacts),
                "BRAINAFK_ENV_GUIDE": str(guide_file),
            }
            try:
                proc = subprocess.run(
                    [str(hook_path)],
                    cwd=str(hook_path.parent),
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=HEALTHCHECK_TIMEOUT_SECONDS,
                    check=False,
                )
                detail = (proc.stderr.strip() or proc.stdout.strip() or "").splitlines()[:1]
                detail_str = detail[0] if detail else ""
                if proc.returncode == 0:
                    print(f"healthcheck[{slot_id}]: PASSED {detail_str}".strip())
                else:
                    all_ok = False
                    print(
                        f"healthcheck[{slot_id}]: FAILED (rc={proc.returncode}) {detail_str}".strip(),
                        file=sys.stderr,
                    )
            except subprocess.TimeoutExpired:
                all_ok = False
                print(
                    f"healthcheck[{slot_id}]: FAILED (timeout after {HEALTHCHECK_TIMEOUT_SECONDS}s)",
                    file=sys.stderr,
                )
    return all_ok


def export_bundle_zip(bundle_root: Path, output_zip: Path) -> int:
    output_zip.parent.mkdir(parents=True, exist_ok=True)
    staging = output_zip.with_name(f".{output_zip.name}.tmp")
    with zipfile.ZipFile(staging, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for path in sorted(bundle_root.rglob("*")):
            if path.is_symlink():
                raise ValueError(f"cannot export symlink into bundle zip: {path}")
            rel = path.relative_to(bundle_root).as_posix()
            if path.is_dir():
                continue
            info = zipfile.ZipInfo(rel)
            mode = path.stat().st_mode & 0o777
            info.external_attr = (stat.S_IFREG | (mode or 0o644)) << 16
            zf.writestr(info, path.read_bytes())
    size = staging.stat().st_size
    if size > MAX_BUNDLE_ZIP_BYTES:
        staging.unlink(missing_ok=True)
        raise OverflowError(f"exported bundle zip exceeds 100 MiB ({size} bytes)")
    staging.replace(output_zip)
    return size


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundle-root", type=Path, required=True, help="path to environment_bundle directory")
    parser.add_argument("--slots", type=Path, required=True, help="path to slots.jsonl")
    parser.add_argument(
        "--allow-no-healthcheck",
        action="store_true",
        help="do not fail if framework.hooks.healthcheck_on_lease is missing",
    )
    parser.add_argument(
        "--run-healthcheck",
        action="store_true",
        help="simulate Web upload healthcheck_on_lease for every slot",
    )
    parser.add_argument(
        "--export-zip",
        type=Path,
        help="export validated bundle directory to a standalone .zip for Web upload",
    )
    args = parser.parse_args()

    bundle_root = args.bundle_root.resolve()
    errors: list[str] = []
    warnings: list[str] = []

    _, guide_paths, hooks = validate_bundle_dir(
        bundle_root,
        require_healthcheck_hook=not args.allow_no_healthcheck,
        errors=errors,
        warnings=warnings,
    )
    slots = validate_slots_file(
        args.slots.resolve(),
        bundle_root=bundle_root,
        errors=errors,
        warnings=warnings,
    )

    for w in warnings:
        print(f"warning: {w}")
    for e in errors:
        print(f"error: {e}", file=sys.stderr)

    if errors:
        print(f"invalid: {len(slots)} slot(s), {len(errors)} error(s), {len(warnings)} warning(s)")
        return 1

    if args.run_healthcheck:
        hc = hooks.get("healthcheck_on_lease")
        if hc is None:
            print("error: --run-healthcheck requires framework.hooks.healthcheck_on_lease", file=sys.stderr)
            return 1
        if not run_healthcheck_simulation(
            bundle_root=bundle_root,
            guide_paths=guide_paths,
            hook_path=hc,
            slots=slots,
        ):
            return 1

    if args.export_zip is not None:
        size = export_bundle_zip(bundle_root, args.export_zip.resolve())
        print(f"exported: {args.export_zip.resolve()} ({size} bytes)")

    print(f"ok: {len(slots)} slot(s), {len(warnings)} warning(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
