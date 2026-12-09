#!/usr/bin/env python3
"""Validate a Zhongjing/BrainAFK external slot inventory (slots.jsonl).

For full deliverable validation (bundle.yaml, framework.hooks, handbooks,
healthcheck simulation, and ZIP export), use scripts/validate_deliverables.py.

Usage:
    python3 scripts/validate_slots.py slots.jsonl
    python3 scripts/validate_slots.py slots.jsonl --bundle-root environment_bundle
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from validate_deliverables import validate_slots_file


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory", type=Path, help="path to slots.jsonl")
    parser.add_argument(
        "--bundle-root",
        type=Path,
        help="optional bundle root used to check relative ssh.* files",
    )
    args = parser.parse_args()

    errors: list[str] = []
    warnings: list[str] = []
    bundle_root = args.bundle_root.resolve() if args.bundle_root else None
    if bundle_root is not None and not bundle_root.is_dir():
        print(f"bundle root not found: {bundle_root}", file=sys.stderr)
        return 1

    slots = validate_slots_file(
        args.inventory.resolve(),
        bundle_root=bundle_root,
        errors=errors,
        warnings=warnings,
    )

    for item in warnings:
        print(f"warning: {item}")
    for item in errors:
        print(f"error: {item}", file=sys.stderr)

    if errors:
        print(f"invalid: {len(slots)} slot(s), {len(errors)} error(s), {len(warnings)} warning(s)")
        return 1
    print(f"ok: {len(slots)} slot(s), {len(warnings)} warning(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
