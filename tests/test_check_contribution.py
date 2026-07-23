from __future__ import annotations

import ast
import json
from pathlib import Path

import jsonschema

from pocbox_builder import empty_handle
from scripts.check_contribution import check_production_builders


def test_tests_and_gates_do_not_bind_production_preset_keys() -> None:
    """Keep conformance checks independent from the current asset catalog."""

    repository_root = Path(__file__).resolve().parents[1]
    production_keys = {
        path.parent.name for path in repository_root.glob("*/preset.yaml")
    }
    violations: list[str] = []
    for source_root in (repository_root / "tests", repository_root / "scripts"):
        for source_path in sorted(source_root.glob("*.py")):
            tree = ast.parse(source_path.read_text(encoding="utf-8"))
            bound_keys = {
                node.value
                for node in ast.walk(tree)
                if isinstance(node, ast.Constant)
                and isinstance(node.value, str)
                and node.value in production_keys
            }
            if bound_keys:
                violations.append(
                    f"{source_path.relative_to(repository_root)}: "
                    + ", ".join(sorted(bound_keys))
                )

    assert violations == []


def test_contribution_gate_requires_builder_for_production_preset(
    tmp_path: Path,
) -> None:
    manifest = tmp_path / "sample" / "preset.yaml"
    manifest.parent.mkdir()
    manifest.write_text("preset_key: sample\n", encoding="utf-8")

    errors = check_production_builders([manifest])

    assert errors == [
        f"{manifest}: production preset must declare a pocbox.prepare.v1 builder"
    ]


def test_contribution_gate_accepts_declared_builder(tmp_path: Path) -> None:
    manifest = tmp_path / "sample" / "preset.yaml"
    manifest.parent.mkdir()
    manifest.write_text(
        "preset_key: sample\n"
        "builder:\n"
        "  protocol: pocbox.prepare.v1\n"
        "  entrypoint: builder/prepare\n",
        encoding="utf-8",
    )

    assert check_production_builders([manifest]) == []


def test_prepare_result_schema_rejects_docker_runtime_without_reference() -> None:
    repository_root = Path(__file__).resolve().parents[1]
    schema = json.loads(
        (repository_root / "schemas" / "prepare-result.schema.json").read_text(
            encoding="utf-8"
        )
    )
    result = {
        "protocol_version": "pocbox.prepare.v1",
        "status": "ready",
        "status_reason": "",
        "summary": "invalid Docker runtime",
        "notes": [],
        "builder_observed_source_commit": "",
        "runtime": {
            "kind": "docker_single",
            "mode": "dynamic",
            "readme_md": "",
            "poc_requirements_md": "",
            "profile": "",
            "labels": [],
            "manifest_path": "environment_manifest.json",
            "manifest_protocol": "pocbox.runtime-manifest.v1",
            "handle": empty_handle(),
            "lifecycle": {
                "isolation": "container_per_poc",
                "clone_strategy": "none",
                "max_parallelism": 1,
                "clone_root_dir": "",
                "init_policy": "fresh_runtime",
                "reset_policy": "discard_runtime",
            },
            "healthcheck": {},
            "kernel_qemu_runtime": {},
            "extensions": {},
        },
    }

    errors = list(jsonschema.Draft202012Validator(schema).iter_errors(result))

    assert any("is not one of" in error.message for error in errors)
    assert any("should be non-empty" in error.message for error in errors)


def test_prepare_result_schema_accepts_failed_diagnostics_without_runtime() -> None:
    repository_root = Path(__file__).resolve().parents[1]
    schema = json.loads(
        (repository_root / "schemas" / "prepare-result.schema.json").read_text(
            encoding="utf-8"
        )
    )
    result = {
        "protocol_version": "pocbox.prepare.v1",
        "status": "failed",
        "status_reason": "docker build failed",
        "summary": "Runtime preparation failed.",
        "notes": ["See the builder log."],
        "builder_observed_source_commit": "abc123",
    }

    jsonschema.Draft202012Validator(schema).validate(result)


def test_prepare_result_schema_requires_runtime_when_ready() -> None:
    repository_root = Path(__file__).resolve().parents[1]
    schema = json.loads(
        (repository_root / "schemas" / "prepare-result.schema.json").read_text(
            encoding="utf-8"
        )
    )
    result = {
        "protocol_version": "pocbox.prepare.v1",
        "status": "ready",
        "status_reason": "",
        "summary": "Runtime preparation succeeded.",
        "notes": [],
        "builder_observed_source_commit": "abc123",
    }

    errors = list(jsonschema.Draft202012Validator(schema).iter_errors(result))

    assert any("'runtime' is a required property" in error.message for error in errors)
