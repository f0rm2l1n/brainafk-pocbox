#!/usr/bin/env python3
"""Validate a white-box PoC form draft before pasting it into the browser.

The draft is JSON (see assets/form-template.json). The script does not connect
to any machine; it only checks required fields, port ranges, work-directory
safety, and the auth-service three-part rule.

Usage:
    python3 scripts/validate_form.py form.json
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from urllib.parse import urlparse

DANGEROUS_WORKDIRS = {"/", "/tmp", "/var/tmp", "/root", "/home"}


def _text(value: object) -> str:
    return value.strip() if isinstance(value, str) else ""


def _check_workdir(value: object, label: str, errors: list[str], warnings: list[str]) -> None:
    text = _text(value)
    if not text:
        errors.append(f"{label}: workdir is required")
        return
    path = Path(text)
    if not path.is_absolute():
        errors.append(f"{label}: workdir must be absolute: {text}")
        return
    if ".." in path.parts:
        errors.append(f"{label}: workdir must not contain '..': {text}")
    if str(path) in DANGEROUS_WORKDIRS:
        errors.append(f"{label}: workdir is too broad: {text}")
    if len(path.parts) == 3 and path.parts[1] == "home":
        warnings.append(f"{label}: workdir looks like a user home root: {text}")
    if len(path.parts) <= 2 and str(path) not in DANGEROUS_WORKDIRS:
        warnings.append(f"{label}: workdir is very broad: {text}")


def _check_host(value: object, label: str, errors: list[str]) -> None:
    text = _text(value)
    if not text:
        errors.append(f"{label}: host is required")
    if any(char.isspace() for char in text):
        errors.append(f"{label}: host must not contain spaces: {text!r}")


def _check_port(value: object, label: str, errors: list[str]) -> None:
    if isinstance(value, bool) or not isinstance(value, int):
        errors.append(f"{label}: port must be an integer")
        return
    if not 1 <= value <= 65535:
        errors.append(f"{label}: port must be 1..65535, got {value}")


def _check_machine(
    data: object,
    label: str,
    *,
    required: bool,
    errors: list[str],
    warnings: list[str],
) -> None:
    if data is None:
        if required:
            errors.append(f"{label}: missing section")
        return
    if not isinstance(data, dict):
        errors.append(f"{label}: must be an object")
        return
    if not required and not data.get("enabled"):
        return
    _check_host(data.get("host"), label, errors)
    _check_port(data.get("port"), label, errors)
    if not _text(data.get("user")):
        errors.append(f"{label}: user is required")
    if not _text(data.get("credential")):
        warnings.append(f"{label}: credential is empty; fill it in the browser form")
    _check_workdir(data.get("workdir"), label, errors, warnings)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("form", type=Path, help="path to the JSON form draft")
    args = parser.parse_args()

    if not args.form.is_file():
        print(f"form not found: {args.form}", file=sys.stderr)
        return 2
    try:
        data = json.loads(args.form.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        print(f"invalid JSON: {exc}", file=sys.stderr)
        return 2
    if not isinstance(data, dict):
        print("form must be a JSON object", file=sys.stderr)
        return 2

    errors: list[str] = []
    warnings: list[str] = []

    level = data.get("level")
    if level not in (1, 2, 3):
        errors.append("level must be 1, 2, or 3")

    _check_machine(data.get("run"), "run", required=True, errors=errors, warnings=warnings)
    _check_machine(data.get("build"), "build", required=False, errors=errors, warnings=warnings)

    auth = data.get("auth")
    if auth is not None and not isinstance(auth, dict):
        errors.append("auth: must be an object")
    else:
        auth = auth or {}
        url = _text(auth.get("url"))
        username = _text(auth.get("username"))
        password = _text(auth.get("password"))
        filled = [bool(url), bool(username), bool(password)]
        if any(filled) and not all(filled):
            errors.append("auth: url, username, and password must be all set or all empty")
        if url:
            parsed = urlparse(url)
            if parsed.scheme not in {"http", "https"} or not parsed.netloc:
                errors.append(f"auth: url must be http(s): {url}")

    description = _text(data.get("description"))
    if not description:
        errors.append("description: is required")
    elif len(description) < 80:
        warnings.append("description: looks short; include runtime, run steps, success signal, cleanup")

    topology_file = _text(data.get("topology_file"))
    if topology_file:
        if not Path(topology_file).is_absolute():
            errors.append(f"topology_file must be absolute: {topology_file}")
        if "machines" not in description.lower() and "机器清单" not in description:
            warnings.append(
                "topology_file is set but description does not mention MACHINES.md/机器清单"
            )

    workdir_root = _text(data.get("workdir_root"))
    if level == 3:
        if not workdir_root:
            errors.append("level 3 requires workdir_root")
        else:
            _check_workdir(workdir_root, "level 3", errors, warnings)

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
