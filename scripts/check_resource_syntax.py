#!/usr/bin/env python3
"""Run non-executing syntax checks over files shipped by presets."""

from __future__ import annotations

import ast
import subprocess
import sys
from pathlib import Path

import yaml

if __package__:
    from .validate_presets import REPOSITORY_ROOT, find_manifests
else:
    from validate_presets import REPOSITORY_ROOT, find_manifests


BASH_SHEBANGS = ("#!/bin/bash", "#!/usr/bin/bash", "#!/usr/bin/env bash")
POSIX_SHELL_SHEBANGS = ("#!/bin/sh", "#!/usr/bin/sh", "#!/usr/bin/env sh")


def shell_interpreter(path: Path) -> str | None:
    try:
        first_line = path.open(encoding="utf-8").readline().strip()
    except (OSError, UnicodeError):
        return None
    if first_line in POSIX_SHELL_SHEBANGS:
        return "sh"
    if first_line in BASH_SHEBANGS:
        return "bash"
    if path.suffix == ".sh":
        return "bash"
    return None


def check_resource_syntax(repository_root: Path) -> list[str]:
    production, examples = find_manifests(repository_root)
    errors: list[str] = []

    for manifest in [*production, *examples]:
        for path in sorted(manifest.parent.rglob("*")):
            if not path.is_file() or path.is_symlink():
                continue
            try:
                interpreter = shell_interpreter(path)
                if interpreter is not None:
                    result = subprocess.run(
                        [interpreter, "-n", str(path)],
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
