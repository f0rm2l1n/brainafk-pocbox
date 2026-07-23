#!/usr/bin/env python3
"""Validate top-level manifests against the shared BrainAFK preset format."""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

import jsonschema
import yaml


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = REPOSITORY_ROOT / "schemas" / "preset.schema.json"


def load_yaml(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as stream:
        value = yaml.safe_load(stream)
    if not isinstance(value, dict):
        raise ValueError("manifest root must be a mapping")
    return value


def validate_manifest(
    manifest_path: Path,
    validator: jsonschema.Draft202012Validator,
    seen_keys: set[str],
) -> list[str]:
    errors: list[str] = []
    preset_root = manifest_path.parent

    try:
        manifest = load_yaml(manifest_path)
    except (OSError, yaml.YAMLError, ValueError) as exc:
        return [f"{manifest_path}: cannot load manifest: {exc}"]

    for error in sorted(validator.iter_errors(manifest), key=lambda item: list(item.path)):
        location = ".".join(str(part) for part in error.absolute_path) or "<root>"
        errors.append(f"{manifest_path}: {location}: {error.message}")

    preset_key = manifest.get("preset_key")
    if not isinstance(preset_key, str):
        return errors

    if preset_root.name != preset_key:
        errors.append(
            f"{manifest_path}: preset_key must match directory name "
            f"({preset_root.name!r})"
        )
    if preset_key in seen_keys:
        errors.append(f"{manifest_path}: duplicate preset_key {preset_key!r}")
    seen_keys.add(preset_key)

    variants = manifest.get("variants")
    if isinstance(variants, list):
        keys = [
            item.get("variant_key")
            for item in variants
            if isinstance(item, dict)
        ]
        if len(keys) != len(set(keys)):
            errors.append(f"{manifest_path}: variant_key values must be unique")
        default_count = sum(
            item.get("default") is True
            for item in variants
            if isinstance(item, dict)
        )
        if default_count > 1:
            errors.append(
                f"{manifest_path}: at most one variant may have default: true"
            )

    return errors


def main() -> int:
    schema = json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))
    validator = jsonschema.Draft202012Validator(schema)
    manifests = sorted(REPOSITORY_ROOT.glob("*/preset.yaml"))
    if not manifests:
        print("error: no top-level preset.yaml files found", file=sys.stderr)
        return 1

    errors: list[str] = []
    seen_keys: set[str] = set()
    for manifest_path in manifests:
        errors.extend(validate_manifest(manifest_path, validator, seen_keys))

    if errors:
        for error in errors:
            print(f"error: {error}", file=sys.stderr)
        return 1

    print(f"validated {len(manifests)} preset(s): {', '.join(sorted(seen_keys))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
