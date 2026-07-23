from __future__ import annotations

import shutil
from pathlib import Path

import pytest
import yaml

from scripts.validate_presets import (
    SCHEMA_PATH,
    validate_builder_references,
    validate_repository,
)


def write_preset(
    root: Path,
    preset_key: str,
    *,
    skill_references: list[str],
) -> Path:
    preset_root = root / preset_key
    preset_root.mkdir(parents=True)
    manifest = {
        "preset_key": preset_key,
        "display_name": "Test preset",
        "category": "Test",
        "exposure": "hidden",
        "description": "Test fixture",
        "variants": [
            {
                "variant_key": "guided",
                "display_name": "Guided",
                "description": "Use the environment skills.",
                "default": True,
                "skills": skill_references,
            },
            {
                "variant_key": "bare",
                "display_name": "Bare",
                "description": "Do not use environment skills.",
                "skills": [],
            },
        ],
        "phase2_guidance": "Run the test.",
    }
    (preset_root / "preset.yaml").write_text(
        yaml.safe_dump(manifest, sort_keys=False),
        encoding="utf-8",
    )
    return preset_root


def write_skill(
    preset_root: Path,
    skill_id: str,
    *,
    name: str | None = None,
    description: str | None = "Use this skill for the test.",
) -> Path:
    skill_root = preset_root / "skills" / skill_id
    skill_root.mkdir(parents=True)
    lines = ["---", f"name: {name or skill_id}"]
    if description is not None:
        lines.append(f"description: {description}")
    lines.extend(["---", "", "# Test skill", ""])
    (skill_root / "SKILL.md").write_text("\n".join(lines), encoding="utf-8")
    return skill_root


def errors_for(root: Path) -> list[str]:
    errors, _, _ = validate_repository(root, SCHEMA_PATH)
    return errors


def test_accepts_variant_scoped_skills_and_supporting_files(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=[
            "skills/sample-target-reproduce",
            "skills/sample-target-collect-evidence",
        ],
    )
    first = write_skill(preset_root, "sample-target-reproduce")
    write_skill(preset_root, "sample-target-collect-evidence")
    (first / "references").mkdir()
    (first / "references" / "procedure.md").write_text("Procedure\n", encoding="utf-8")

    assert errors_for(tmp_path) == []


def test_rejects_duplicate_skill_reference(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=[
            "skills/sample-target-reproduce",
            "skills/sample-target-reproduce",
        ],
    )
    write_skill(preset_root, "sample-target-reproduce")

    assert any("non-unique elements" in error for error in errors_for(tmp_path))


def test_rejects_missing_skill_file(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=["skills/sample-target-reproduce"],
    )
    (preset_root / "skills" / "sample-target-reproduce").mkdir(parents=True)

    assert any("must contain SKILL.md" in error for error in errors_for(tmp_path))


def test_rejects_invalid_skill_frontmatter(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=["skills/sample-target-reproduce"],
    )
    write_skill(
        preset_root,
        "sample-target-reproduce",
        name="wrong-name",
        description=None,
    )

    errors = errors_for(tmp_path)
    assert any("name must match directory name" in error for error in errors)
    assert any("description must be a non-empty string" in error for error in errors)


def test_rejects_path_escape(tmp_path: Path) -> None:
    write_preset(
        tmp_path,
        "sample_target",
        skill_references=["../another-preset/skills/sample-target-reproduce"],
    )

    assert any("does not match" in error for error in errors_for(tmp_path))


def test_rejects_wrong_skill_prefix(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=["skills/another-target-reproduce"],
    )
    write_skill(preset_root, "another-target-reproduce")

    assert any("must use prefix" in error for error in errors_for(tmp_path))


@pytest.mark.parametrize(
    "skill_id",
    [
        "sample-target--reproduce",
        "sample-target-reproduce-",
    ],
)
def test_rejects_nonstandard_skill_name(tmp_path: Path, skill_id: str) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=[f"skills/{skill_id}"],
    )
    write_skill(preset_root, skill_id)

    assert any("does not match" in error for error in errors_for(tmp_path))


def test_rejects_unsupported_skill_frontmatter(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=["skills/sample-target-reproduce"],
    )
    skill_root = write_skill(preset_root, "sample-target-reproduce")
    skill_file = skill_root / "SKILL.md"
    skill_file.write_text(
        skill_file.read_text(encoding="utf-8").replace(
            "description: Use this skill for the test.\n",
            "description: Use this skill for the test.\nunknown-field: value\n",
        ),
        encoding="utf-8",
    )

    assert any(
        "unsupported frontmatter field(s): unknown-field" in error
        for error in errors_for(tmp_path)
    )


@pytest.mark.parametrize(
    ("description", "expected"),
    [
        ("x" * 1025, "must not exceed 1024 characters"),
        ("Use for <sample>.", "must not contain angle brackets"),
    ],
)
def test_rejects_invalid_skill_description(
    tmp_path: Path,
    description: str,
    expected: str,
) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=["skills/sample-target-reproduce"],
    )
    write_skill(
        preset_root,
        "sample-target-reproduce",
        description=description,
    )

    assert any(expected in error for error in errors_for(tmp_path))


def test_rejects_unreferenced_skill_directory(tmp_path: Path) -> None:
    preset_root = write_preset(tmp_path, "sample_target", skill_references=[])
    write_skill(preset_root, "sample-target-unused")

    assert any(
        "unreferenced skill directory" in error for error in errors_for(tmp_path)
    )


def test_rejects_symlinks(tmp_path: Path) -> None:
    preset_root = write_preset(
        tmp_path,
        "sample_target",
        skill_references=["skills/sample-target-reproduce"],
    )
    skill_root = write_skill(preset_root, "sample-target-reproduce")
    source = tmp_path / "source.txt"
    source.write_text("source\n", encoding="utf-8")
    (skill_root / "linked.txt").symlink_to(source)

    assert any("symlinks are not allowed" in error for error in errors_for(tmp_path))


def test_rejects_global_skill_name_collision(tmp_path: Path) -> None:
    first_root = write_preset(
        tmp_path,
        "first_target",
        skill_references=["skills/first-target-reproduce"],
    )
    write_skill(first_root, "first-target-reproduce")
    second_root = write_preset(
        tmp_path,
        "second_target",
        skill_references=["skills/first-target-reproduce"],
    )
    source = first_root / "skills" / "first-target-reproduce"
    shutil.copytree(source, second_root / "skills" / "first-target-reproduce")

    errors = errors_for(tmp_path)
    assert any("also defined at" in error for error in errors)


def test_accepts_executable_prepare_builder(tmp_path: Path) -> None:
    preset_root = write_preset(tmp_path, "sample_target", skill_references=[])
    manifest_path = preset_root / "preset.yaml"
    manifest = yaml.safe_load(manifest_path.read_text(encoding="utf-8"))
    manifest["builder"] = {
        "protocol": "pocbox.prepare.v1",
        "entrypoint": "builder/prepare",
    }
    manifest_path.write_text(
        yaml.safe_dump(manifest, sort_keys=False),
        encoding="utf-8",
    )
    entrypoint = preset_root / "builder" / "prepare"
    entrypoint.parent.mkdir()
    entrypoint.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    entrypoint.chmod(0o755)

    assert errors_for(tmp_path) == []


def test_rejects_missing_prepare_builder(tmp_path: Path) -> None:
    preset_root = write_preset(tmp_path, "sample_target", skill_references=[])
    manifest_path = preset_root / "preset.yaml"
    manifest = yaml.safe_load(manifest_path.read_text(encoding="utf-8"))
    manifest["builder"] = {
        "protocol": "pocbox.prepare.v1",
        "entrypoint": "builder/prepare",
    }
    manifest_path.write_text(
        yaml.safe_dump(manifest, sort_keys=False),
        encoding="utf-8",
    )

    assert any(
        "builder entrypoint does not exist" in error for error in errors_for(tmp_path)
    )


def test_builder_alias_must_reference_production_builder(tmp_path: Path) -> None:
    source = tmp_path / "sample_product" / "preset.yaml"
    source.parent.mkdir()
    source.write_text(
        yaml.safe_dump(
            {
                "preset_key": "sample_product",
                "variants": [
                    {
                        "variant_key": "alternate",
                        "builder_preset_key": "missing_builder",
                    }
                ],
            }
        ),
        encoding="utf-8",
    )

    errors = validate_builder_references([source])

    assert errors == [
        f"{source}: builder_preset_key references unknown production preset: "
        "missing_builder"
    ]
