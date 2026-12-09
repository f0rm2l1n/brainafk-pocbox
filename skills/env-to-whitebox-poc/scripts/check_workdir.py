#!/usr/bin/env python3
"""Check a level-3 white-box PoC work directory layout.

This validates structure, not script logic: README, baseline, the five helper
scripts, executable bits, and a few obviously dangerous patterns.

Usage:
    python3 scripts/check_workdir.py /srv/poc/demo
"""

from __future__ import annotations

import argparse
import os
import stat
import sys
from pathlib import Path

REQUIRED_SCRIPTS = (
    "create-workspace.sh",
    "cleanup-workspace.sh",
    "reset-runtime.sh",
    "stop-runtime.sh",
    "healthcheck.sh",
)

OPTIONAL_SCRIPTS = ("global-lock.sh",)

DANGEROUS_PATTERNS = (
    ("rm -rf /", "removes the filesystem root"),
    ("rm -rf $HOME", "removes the home directory"),
    ("rm -rf ${HOME}", "removes the home directory"),
    ("chmod -R 777 /", "makes the filesystem world-writable"),
)

WARNING_PATTERNS = (
    ('pkill -f "$runtime"', "may match the script itself; use a pid file or exact process tag"),
    ("pkill -f qemu", "broad process match can kill other tasks"),
    ("pkill qemu", "broad process match can kill other tasks"),
)


def _executable(path: Path) -> bool:
    try:
        return bool(path.stat().st_mode & stat.S_IXUSR)
    except OSError:
        return False


def _code_lines(text: str) -> str:
    """Ignore comments so examples in comments do not trigger pattern checks."""
    return "\n".join(
        line for line in text.splitlines() if not line.lstrip().startswith("#")
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workdir", type=Path)
    args = parser.parse_args()

    root = args.workdir.resolve()
    errors: list[str] = []
    warnings: list[str] = []

    if not root.is_dir():
        print(f"workdir not found: {root}", file=sys.stderr)
        return 2

    readme = root / "README.md"
    if not readme.is_file() or not readme.read_text(encoding="utf-8", errors="replace").strip():
        errors.append("README.md is missing or empty")
    else:
        text = readme.read_text(encoding="utf-8", errors="replace")
        if "并发" not in text and "concurrent" not in text.lower():
            warnings.append("README.md does not mention concurrency")

    baseline = root / "baseline"
    if not baseline.is_dir():
        errors.append("baseline/ is missing")

    bin_dir = root / "bin"
    if not bin_dir.is_dir():
        errors.append("bin/ is missing")
    else:
        for name in REQUIRED_SCRIPTS:
            path = bin_dir / name
            if not path.is_file():
                hint = ""
                if name == "stop-runtime.sh" and (bin_dir / f"{name}.example").is_file():
                    hint = "; rename the .example file and implement it"
                errors.append(f"bin/{name} is missing{hint}")
            elif not _executable(path):
                errors.append(f"bin/{name} is not executable")
            else:
                text = _code_lines(path.read_text(encoding="utf-8", errors="replace"))
                for pattern, reason in DANGEROUS_PATTERNS:
                    if pattern in text:
                        errors.append(f"bin/{name} contains {pattern!r} ({reason})")
                for pattern, reason in WARNING_PATTERNS:
                    if pattern in text:
                        warnings.append(f"bin/{name} contains {pattern!r}: {reason}")

        for name in OPTIONAL_SCRIPTS:
            path = bin_dir / name
            if path.is_file() and not _executable(path):
                warnings.append(f"bin/{name} is not executable")

    work = root / "work"
    if not work.is_dir():
        warnings.append("work/ does not exist yet; create-workspace.sh will create it")
    elif not os.access(work, os.W_OK):
        errors.append(f"work/ is not writable: {work}")

    machines = root / "MACHINES.md"
    if machines.is_file() and machines.stat().st_mode & 0o004:
        warnings.append("MACHINES.md is world-readable; chmod 600 it")

    for item in warnings:
        print(f"warning: {item}")
    for item in errors:
        print(f"error: {item}")

    if errors:
        print(f"invalid: {len(errors)} error(s), {len(warnings)} warning(s)")
        return 1
    print(f"ok: {len(warnings)} warning(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
