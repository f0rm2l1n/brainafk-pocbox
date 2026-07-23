#!/usr/bin/env python3
"""Run non-executing syntax checks over files shipped by presets."""

from __future__ import annotations

import ast
import subprocess
import sys
from pathlib import Path

import yaml

from validate_presets import REPOSITORY_ROOT, find_manifests


SHELL_SHEBANGS = ("#!/bin/sh", "#!/bin/bash", "#!/usr/bin/env bash")


def is_shell_script(path: Path) -> bool:
    if path.suffix == ".sh":
        return True
    try:
        first_line = path.open(encoding="utf-8").readline().strip()
    except (OSError, UnicodeError):
        return False
    return first_line in SHELL_SHEBANGS


def check_resource_syntax(repository_root: Path) -> list[str]:
    production, examples = find_manifests(repository_root)
    errors: list[str] = []

    for manifest in [*production, *examples]:
        for path in sorted(manifest.parent.rglob("*")):
            if not path.is_file() or path.is_symlink():
                continue
            try:
                if is_shell_script(path):
                    result = subprocess.run(
                        ["bash", "-n", str(path)],
                        capture_output=True,
                        check=False,
                        text=True,
                    )
                    if result.returncode:
                        detail = result.stderr.strip() or "bash -n failed"
                        errors.append(f"{path}: {detail}")
                elif path.suffix == ".py":
                    ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
                elif path.suffix in {".yaml", ".yml"}:
                    yaml.safe_load(path.read_text(encoding="utf-8"))
            except (OSError, UnicodeError, SyntaxError, yaml.YAMLError) as exc:
                errors.append(f"{path}: {exc}")
    return errors


def main() -> int:
    errors = check_resource_syntax(REPOSITORY_ROOT)
    if errors:
        for error in errors:
            print(f"error: {error}", file=sys.stderr)
        return 1
    print("resource syntax checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
