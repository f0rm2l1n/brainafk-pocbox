#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Zhongjing Security Team
# SPDX-License-Identifier: LicenseRef-Zhongjing-PocBox-Customer-Collaboration-1.0

"""Reject root execution in PocBox-controlled build and PoC containers."""

from __future__ import annotations

import re
from pathlib import Path


_DOCKER_RUN_RE = re.compile(r"docker\s+run\b")
_USER_ARG_RE = re.compile(r"--user(?:=|\s+)([^\s\\]+)")
_DOCKERFILE_NAMES = {"Dockerfile", "toolchain.Dockerfile"}


def check_container_privileges(repository_root: Path) -> list[str]:
    errors: list[str] = []
    for path in sorted(repository_root.glob("*")):
        if not path.is_dir() or not (path / "preset.yaml").is_file():
            continue
        for source in sorted(path.rglob("*")):
            if not source.is_file() or source.is_symlink():
                continue
            text = source.read_text(encoding="utf-8", errors="ignore")
            if source.name in _DOCKERFILE_NAMES or source.suffix == ".Dockerfile":
                users = re.findall(r"^\s*USER\s+(\S+)", text, flags=re.MULTILINE)
                if not users or users[-1].lower() in {"0", "root", "0:0", "root:root"}:
                    errors.append(
                        f"{source}: controlled Dockerfile must finish with a non-root USER"
                    )
            for match in _DOCKER_RUN_RE.finditer(text):
                block = text[match.start() : match.start() + 1600]
                user_match = _USER_ARG_RE.search(block)
                user_value = user_match.group(1).strip("'\"") if user_match else ""
                if not user_match or user_value.lower() in {"root", "0", "0:0", "root:root"}:
                    line = text.count("\n", 0, match.start()) + 1
                    errors.append(
                        f"{source}:{line}: docker run must select a non-root user"
                    )
    return errors


def main() -> int:
    repository_root = Path(__file__).resolve().parents[1]
    errors = check_container_privileges(repository_root)
    if errors:
        for error in errors:
            print(f"error: {error}")
        return 1
    print("container privilege checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
