#!/usr/bin/env python3
"""Run the BrainAFK-independent contribution gate for PocBox presets."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import jsonschema
import yaml

if __package__:
    from .check_container_privileges import check_container_privileges
    from .check_resource_syntax import check_resource_syntax
    from .validate_presets import REPOSITORY_ROOT, validate_repository
else:
    from check_container_privileges import check_container_privileges
    from check_resource_syntax import check_resource_syntax
    from validate_presets import REPOSITORY_ROOT, validate_repository


def check_builder_self_tests(
    repository_root: Path,
    preset_keys: set[str] | None = None,
) -> list[str]:
    errors: list[str] = []
    schema = json.loads(
        (repository_root / "schemas" / "prepare-result.schema.json").read_text(
            encoding="utf-8"
        )
    )
    validator = jsonschema.Draft202012Validator(schema)
    for manifest_path in sorted(repository_root.glob("*/preset.yaml")):
        if preset_keys is not None and manifest_path.parent.name not in preset_keys:
            continue
        manifest = yaml.safe_load(manifest_path.read_text(encoding="utf-8")) or {}
        builder = manifest.get("builder")
        if not isinstance(builder, dict):
            continue
        entrypoint = manifest_path.parent / str(builder.get("entrypoint") or "")
        with tempfile.TemporaryDirectory(
            prefix="pocbox-contribution-check-"
        ) as temporary:
            result_path = Path(temporary) / "result.json"
            try:
                completed = subprocess.run(
                    [str(entrypoint), "--self-test", "--result", str(result_path)],
                    cwd=repository_root,
                    text=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    check=False,
                )
            except OSError as exc:
                errors.append(
                    f"{manifest_path}: cannot execute builder self-test: {exc}"
                )
                continue
            if completed.returncode == 0:
                try:
                    result = json.loads(result_path.read_text(encoding="utf-8"))
                    validator.validate(result)
                except (
                    OSError,
                    json.JSONDecodeError,
                    jsonschema.ValidationError,
                ) as exc:
                    errors.append(
                        f"{manifest_path}: builder self-test result is invalid: {exc}"
                    )
        if completed.returncode:
            errors.append(
                f"{manifest_path}: builder self-test failed with exit "
                f"{completed.returncode}:\n{completed.stdout.strip()}"
            )
    return errors


def check_production_builders(manifest_paths: list[Path]) -> list[str]:
    errors: list[str] = []
    for manifest_path in manifest_paths:
        manifest = yaml.safe_load(manifest_path.read_text(encoding="utf-8")) or {}
        if not isinstance(manifest.get("builder"), dict):
            errors.append(
                f"{manifest_path}: production preset must declare a "
                "pocbox.prepare.v1 builder"
            )
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--preset", action="append", default=[])
    args = parser.parse_args()

    errors, production, examples = validate_repository(REPOSITORY_ROOT)
    errors.extend(check_production_builders(production))
    errors.extend(check_resource_syntax(REPOSITORY_ROOT))
    errors.extend(check_container_privileges(REPOSITORY_ROOT))
    known_presets = {path.parent.name for path in production}
    requested_presets = set(args.preset)
    unknown_presets = requested_presets - known_presets
    if unknown_presets:
        errors.append(
            "unknown production preset(s): " + ", ".join(sorted(unknown_presets))
        )
    errors.extend(
        check_builder_self_tests(
            REPOSITORY_ROOT,
            requested_presets or None,
        )
    )
    if errors:
        for error in errors:
            print(f"error: {error}", file=sys.stderr)
        return 1
    print(
        f"contribution gate passed for {len(production)} production preset(s) "
        f"and {len(examples)} example(s)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
