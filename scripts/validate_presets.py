#!/usr/bin/env python3
"""Validate preset manifests and their variant-scoped environment skills."""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any

import jsonschema
import yaml


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = REPOSITORY_ROOT / "schemas" / "preset.schema.json"
ALLOWED_SKILL_FRONTMATTER = {
    "name",
    "description",
    "license",
    "allowed-tools",
    "metadata",
}
MAX_SKILL_DESCRIPTION_LENGTH = 1024


def load_yaml(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as stream:
        value = yaml.safe_load(stream)
    if not isinstance(value, dict):
        raise ValueError("document root must be a mapping")
    return value


def load_skill_frontmatter(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    if not lines or lines[0] != "---":
        raise ValueError("SKILL.md must start with YAML frontmatter")
    try:
        closing_index = lines[1:].index("---") + 1
    except ValueError as exc:
        raise ValueError("SKILL.md frontmatter is not closed") from exc
    value = yaml.safe_load("\n".join(lines[1:closing_index]))
    if not isinstance(value, dict):
        raise ValueError("SKILL.md frontmatter must be a mapping")
    return value


def find_manifests(repository_root: Path) -> tuple[list[Path], list[Path]]:
    production = sorted(repository_root.glob("*/preset.yaml"))
    examples = sorted((repository_root / "examples").glob("*/preset.yaml"))
    return production, examples


def validate_skill(
    *,
    skill_reference: str,
    preset_key: str,
    preset_root: Path,
    manifest_path: Path,
    known_skills: dict[str, Path],
) -> list[str]:
    errors: list[str] = []
    skill_root = preset_root / skill_reference
    skill_id = Path(skill_reference).name
    skill_file = skill_root / "SKILL.md"
    expected_prefix = f"{preset_key.replace('_', '-')}-"

    if not skill_root.is_dir():
        return [f"{manifest_path}: skill directory does not exist: {skill_reference}"]
    if not skill_file.is_file():
        return [f"{manifest_path}: {skill_reference} must contain SKILL.md"]
    if not skill_id.startswith(expected_prefix):
        errors.append(
            f"{manifest_path}: skill {skill_id!r} must use prefix {expected_prefix!r}"
        )

    previous_path = known_skills.get(skill_id)
    if previous_path is not None and previous_path != skill_root:
        errors.append(
            f"{manifest_path}: skill name {skill_id!r} is also defined at "
            f"{previous_path}"
        )
    else:
        known_skills[skill_id] = skill_root

    try:
        frontmatter = load_skill_frontmatter(skill_file)
    except (OSError, UnicodeError, yaml.YAMLError, ValueError) as exc:
        errors.append(f"{skill_file}: invalid frontmatter: {exc}")
        return errors

    name = frontmatter.get("name")
    description = frontmatter.get("description")
    unexpected_fields = set(frontmatter) - ALLOWED_SKILL_FRONTMATTER
    if unexpected_fields:
        errors.append(
            f"{skill_file}: unsupported frontmatter field(s): "
            f"{', '.join(sorted(unexpected_fields))}"
        )
    if name != skill_id:
        errors.append(
            f"{skill_file}: frontmatter name must match directory name ({skill_id!r})"
        )
    if not isinstance(description, str) or not description.strip():
        errors.append(
            f"{skill_file}: frontmatter description must be a non-empty string"
        )
    elif len(description.strip()) > MAX_SKILL_DESCRIPTION_LENGTH:
        errors.append(
            f"{skill_file}: frontmatter description must not exceed "
            f"{MAX_SKILL_DESCRIPTION_LENGTH} characters"
        )
    elif "<" in description or ">" in description:
        errors.append(
            f"{skill_file}: frontmatter description must not contain angle brackets"
        )
    return errors


def validate_manifest(
    manifest_path: Path,
    validator: jsonschema.Draft202012Validator,
    seen_keys: set[str],
    known_skills: dict[str, Path],
) -> list[str]:
    errors: list[str] = []
    preset_root = manifest_path.parent

    try:
        manifest = load_yaml(manifest_path)
    except (OSError, yaml.YAMLError, ValueError) as exc:
        return [f"{manifest_path}: cannot load manifest: {exc}"]

    for error in sorted(
        validator.iter_errors(manifest), key=lambda item: list(item.path)
    ):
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

    for path in preset_root.rglob("*"):
        if path.is_symlink():
            errors.append(f"{manifest_path}: symlinks are not allowed: {path}")

    builder = manifest.get("builder")
    if isinstance(builder, dict):
        entrypoint_value = builder.get("entrypoint")
        if isinstance(entrypoint_value, str):
            entrypoint = preset_root / entrypoint_value
            try:
                entrypoint.resolve().relative_to(preset_root.resolve())
            except (OSError, ValueError):
                errors.append(
                    f"{manifest_path}: builder entrypoint escapes preset directory: "
                    f"{entrypoint_value}"
                )
            else:
                if not entrypoint.is_file():
                    errors.append(
                        f"{manifest_path}: builder entrypoint does not exist: "
                        f"{entrypoint_value}"
                    )
                elif entrypoint.is_symlink():
                    errors.append(
                        f"{manifest_path}: builder entrypoint must not be a symlink: "
                        f"{entrypoint_value}"
                    )
                elif not os.access(entrypoint, os.X_OK):
                    errors.append(
                        f"{manifest_path}: builder entrypoint is not executable: "
                        f"{entrypoint_value}"
                    )

    referenced_skills: set[str] = set()
    variants = manifest.get("variants")
    if isinstance(variants, list):
        variant_keys: list[str] = []
        default_count = 0
        for variant in variants:
            if not isinstance(variant, dict):
                continue
            variant_key = variant.get("variant_key")
            if isinstance(variant_key, str):
                variant_keys.append(variant_key)
            if variant.get("default") is True:
                default_count += 1
            skills = variant.get("skills")
            if not isinstance(skills, list):
                continue
            for skill_reference in skills:
                if not isinstance(skill_reference, str):
                    continue
                referenced_skills.add(skill_reference)
                errors.extend(
                    validate_skill(
                        skill_reference=skill_reference,
                        preset_key=preset_key,
                        preset_root=preset_root,
                        manifest_path=manifest_path,
                        known_skills=known_skills,
                    )
                )
        if len(variant_keys) != len(set(variant_keys)):
            errors.append(f"{manifest_path}: variant_key values must be unique")
        if default_count > 1:
            errors.append(
                f"{manifest_path}: at most one variant may have default: true"
            )

    skills_root = preset_root / "skills"
    if skills_root.exists():
        if not skills_root.is_dir():
            errors.append(f"{manifest_path}: skills must be a directory")
        else:
            for child in sorted(skills_root.iterdir()):
                reference = f"skills/{child.name}"
                if not child.is_dir():
                    errors.append(
                        f"{manifest_path}: skills may contain only skill directories: "
                        f"{reference}"
                    )
                elif reference not in referenced_skills:
                    errors.append(
                        f"{manifest_path}: unreferenced skill directory: {reference}"
                    )

    return errors


def validate_repository(
    repository_root: Path,
    schema_path: Path | None = None,
) -> tuple[list[str], list[Path], list[Path]]:
    schema_file = schema_path or repository_root / "schemas" / "preset.schema.json"
    schema = json.loads(schema_file.read_text(encoding="utf-8"))
    validator = jsonschema.Draft202012Validator(schema)
    production, examples = find_manifests(repository_root)
    errors: list[str] = []
    seen_keys: set[str] = set()
    known_skills: dict[str, Path] = {}

    if not production and not examples:
        errors.append("no preset.yaml files found")
        return errors, production, examples

    for manifest_path in [*production, *examples]:
        errors.extend(
            validate_manifest(
                manifest_path,
                validator,
                seen_keys,
                known_skills,
            )
        )
    errors.extend(validate_builder_references(production))
    return errors, production, examples


def validate_builder_references(manifest_paths: list[Path]) -> list[str]:
    manifests: dict[str, tuple[Path, dict[str, Any]]] = {}
    for manifest_path in manifest_paths:
        try:
            manifest = load_yaml(manifest_path)
        except (OSError, yaml.YAMLError, ValueError):
            continue
        preset_key = manifest.get("preset_key")
        if isinstance(preset_key, str):
            manifests[preset_key] = (manifest_path, manifest)

    errors: list[str] = []
    for manifest_path, manifest in manifests.values():
        variants = manifest.get("variants")
        if not isinstance(variants, list):
            continue
        for variant in variants:
            if not isinstance(variant, dict):
                continue
            builder_key = variant.get("builder_preset_key")
            if not isinstance(builder_key, str):
                continue
            target = manifests.get(builder_key)
            if target is None:
                errors.append(
                    f"{manifest_path}: builder_preset_key references unknown "
                    f"production preset: {builder_key}"
                )
                continue
            target_path, target_manifest = target
            if not isinstance(target_manifest.get("builder"), dict):
                errors.append(
                    f"{manifest_path}: builder_preset_key target does not declare "
                    f"a builder: {target_path}"
                )
    return errors


def main() -> int:
    errors, production, examples = validate_repository(REPOSITORY_ROOT, SCHEMA_PATH)
    if errors:
        for error in errors:
            print(f"error: {error}", file=sys.stderr)
        return 1

    names = [path.parent.name for path in [*production, *examples]]
    print(
        f"validated {len(production)} production preset(s) and "
        f"{len(examples)} example(s): {', '.join(names)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
