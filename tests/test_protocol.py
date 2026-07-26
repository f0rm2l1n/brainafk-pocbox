from __future__ import annotations

import subprocess
from pathlib import Path

import pytest

from pocbox_builder import observe_source_commit, prepare_runtime_root, validate_owned_tree


def _request(source: Path, workspace: Path, commit: str) -> dict[str, object]:
    return {
        "source": {"path": str(source), "commit": commit},
        "workspace": {
            "path": str(workspace),
            "runtime_output_path": str(workspace / "deploy_runtime"),
        },
    }


def test_observe_source_commit_accepts_matching_checkout(tmp_path: Path) -> None:
    source = tmp_path / "source"
    workspace = tmp_path / "workspace"
    source.mkdir()
    workspace.mkdir()
    subprocess.run(["git", "init", "-q"], cwd=source, check=True)
    subprocess.run(
        ["git", "-c", "user.name=PocBox", "-c", "user.email=pocbox@example.invalid",
         "commit", "--allow-empty", "-qm", "fixture"],
        cwd=source,
        check=True,
    )
    commit = subprocess.check_output(
        ["git", "rev-parse", "HEAD"],
        cwd=source,
        text=True,
    ).strip()

    assert observe_source_commit(
        _request(source, workspace, commit),
        self_test=False,
    ) == commit


def test_observe_source_commit_rejects_mismatch_without_checkout(
    tmp_path: Path,
) -> None:
    source = tmp_path / "source"
    workspace = tmp_path / "workspace"
    source.mkdir()
    workspace.mkdir()
    subprocess.run(["git", "init", "-q"], cwd=source, check=True)
    subprocess.run(
        ["git", "-c", "user.name=PocBox", "-c", "user.email=pocbox@example.invalid",
         "commit", "--allow-empty", "-qm", "fixture"],
        cwd=source,
        check=True,
    )
    original = subprocess.check_output(
        ["git", "rev-parse", "HEAD"],
        cwd=source,
        text=True,
    ).strip()

    with pytest.raises(ValueError, match="does not match the scan commit"):
        observe_source_commit(
            _request(source, workspace, "0" * 40),
            self_test=False,
        )

    assert (
        subprocess.check_output(
            ["git", "rev-parse", "HEAD"],
            cwd=source,
            text=True,
        ).strip()
        == original
    )


def test_prepare_runtime_root_rejects_stale_adapter_output(tmp_path: Path) -> None:
    source = tmp_path / "source"
    workspace = tmp_path / "workspace"
    source.mkdir()
    workspace.mkdir()
    runtime_root = workspace / "deploy_runtime"
    runtime_root.mkdir()
    (runtime_root / "stale").write_text("old\n", encoding="utf-8")

    with pytest.raises(ValueError, match="must not exist"):
        prepare_runtime_root(_request(source, workspace, ""))

    assert (runtime_root / "stale").read_text(encoding="utf-8") == "old\n"


def test_validate_owned_tree_accepts_caller_owned_output(tmp_path: Path) -> None:
    output = tmp_path / "output"
    output.mkdir()
    (output / "artifact").write_text("ok\n", encoding="utf-8")

    validate_owned_tree(output)


def test_validate_owned_tree_rejects_foreign_owner(tmp_path: Path) -> None:
    output = tmp_path / "output"
    output.mkdir()

    with pytest.raises(PermissionError, match="does not own"):
        validate_owned_tree(output, expected_uid=output.stat().st_uid + 1)
