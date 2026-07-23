from __future__ import annotations

import subprocess
from pathlib import Path

import yaml

from scripts.check_resource_syntax import check_resource_syntax, shell_interpreter


def write_manifest(root: Path) -> Path:
    preset_root = root / "sample_target"
    preset_root.mkdir()
    manifest = {
        "preset_key": "sample_target",
        "display_name": "Sample",
        "category": "Test",
        "exposure": "hidden",
        "description": "Sample",
        "phase2_guidance": "Sample",
    }
    (preset_root / "preset.yaml").write_text(
        yaml.safe_dump(manifest),
        encoding="utf-8",
    )
    return preset_root


def test_shell_interpreter_follows_shebang(tmp_path: Path) -> None:
    posix = tmp_path / "posix.sh"
    posix.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    bash = tmp_path / "bash.sh"
    bash.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
    extensionless = tmp_path / "init"
    extensionless.write_text("#!/usr/bin/env sh\nexit 0\n", encoding="utf-8")

    assert shell_interpreter(posix) == "sh"
    assert shell_interpreter(bash) == "bash"
    assert shell_interpreter(extensionless) == "sh"


def test_resource_check_invokes_selected_shell(
    tmp_path: Path,
    monkeypatch,
) -> None:
    preset_root = write_manifest(tmp_path)
    posix = preset_root / "runtime" / "init"
    posix.parent.mkdir()
    posix.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    commands: list[list[str]] = []

    def fake_run(command: list[str], **_: object) -> subprocess.CompletedProcess[str]:
        commands.append(command)
        return subprocess.CompletedProcess(command, 0, "", "")

    monkeypatch.setattr(subprocess, "run", fake_run)

    assert check_resource_syntax(tmp_path) == []
    assert commands == [["sh", "-n", str(posix)]]
