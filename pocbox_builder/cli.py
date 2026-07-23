"""Command-line wrapper for PocBox prepare builders."""

from __future__ import annotations

import argparse
import tempfile
from collections.abc import Callable
from pathlib import Path
from typing import Any

from .protocol import PROTOCOL_VERSION, load_request, write_result


Prepare = Callable[[dict[str, Any], bool], dict[str, Any]]


def run_builder_cli(prepare: Prepare) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--request", type=Path)
    parser.add_argument("--result", type=Path)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        with tempfile.TemporaryDirectory(
            prefix="pocbox-builder-self-test-"
        ) as temporary:
            root = Path(temporary)
            source = root / "source"
            workspace = root / "workspace"
            source.mkdir()
            workspace.mkdir()
            request = {
                "protocol_version": PROTOCOL_VERSION,
                "preset": {
                    "key": "self_test",
                    "builder_key": "self_test",
                    "variant_key": "default",
                },
                "execution": {
                    "environment_id": "self-test-environment",
                    "scan_id": "self-test-scan",
                    "requested_count": 1,
                },
                "source": {"path": str(source), "commit": "self-test"},
                "workspace": {
                    "path": str(workspace),
                    "runtime_output_path": str(workspace / "deploy_runtime"),
                },
                "inputs": {
                    "preset_hint_text": "",
                },
                "settings": {"build_sources": {}},
            }
            result = prepare(request, True)
            if result.get("protocol_version") != PROTOCOL_VERSION:
                raise ValueError("self-test returned the wrong protocol version")
            if result.get("status") != "ready":
                raise ValueError("self-test did not return a ready result")
            if args.result is not None:
                write_result(args.result, result)
        return 0

    if args.request is None or args.result is None:
        parser.error("--request and --result are required unless --self-test is used")
    request = load_request(args.request)
    result = prepare(request, False)
    write_result(args.result, result)
    return 0
