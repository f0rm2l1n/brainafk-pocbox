from __future__ import annotations
# SPDX-FileCopyrightText: 2026 Zhongjing Security Team
# SPDX-License-Identifier: LicenseRef-Zhongjing-PocBox-Customer-Collaboration-1.0

from pathlib import Path

from scripts.check_container_privileges import check_container_privileges


def _preset(root: Path, script: str, dockerfile: str) -> Path:
    preset = root / "example"
    (preset / "runtime").mkdir(parents=True)
    (preset / "preset.yaml").write_text("preset_key: example\n", encoding="utf-8")
    (preset / "runtime" / "run.sh").write_text(script, encoding="utf-8")
    (preset / "runtime" / "Dockerfile").write_text(dockerfile, encoding="utf-8")
    return preset


def test_rejects_root_default_docker_run_and_image(tmp_path: Path) -> None:
    _preset(
        tmp_path,
        "docker run --rm image command\n",
        "FROM ubuntu:24.04\nRUN apt-get update\n",
    )

    errors = check_container_privileges(tmp_path)

    assert any("docker run must select a non-root user" in error for error in errors)
    assert any("must finish with a non-root USER" in error for error in errors)


def test_rejects_explicit_root_docker_run(tmp_path: Path) -> None:
    _preset(
        tmp_path,
        "docker run --rm --user root image command\n",
        "FROM ubuntu:24.04\nUSER builder\n",
    )

    errors = check_container_privileges(tmp_path)

    assert any("docker run must select a non-root user" in error for error in errors)


def test_accepts_explicit_non_root_execution(tmp_path: Path) -> None:
    _preset(
        tmp_path,
        'docker run --rm --user "$(id -u):$(id -g)" image command\n',
        "FROM ubuntu:24.04\nRUN apt-get update\nUSER builder\n",
    )

    assert check_container_privileges(tmp_path) == []
