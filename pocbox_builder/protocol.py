"""Protocol helpers shared by PocBox prepare builders."""

from __future__ import annotations

import json
import os
import shlex
import shutil
from pathlib import Path
from typing import Any


PROTOCOL_VERSION = "pocbox.prepare.v1"
BUILDER_ENV_PREFIX = "BRAINAFK_POCBOX_BUILDER_"
PROXY_KEYS = (
    "HTTP_PROXY",
    "HTTPS_PROXY",
    "NO_PROXY",
    "ALL_PROXY",
    "http_proxy",
    "https_proxy",
    "no_proxy",
    "all_proxy",
)


def builder_env(name: str, default: str = "") -> str:
    """Read an optional host override from the adapter-approved namespace."""

    return os.environ.get(f"{BUILDER_ENV_PREFIX}{name}", default)


def load_request(path: Path) -> dict[str, Any]:
    value = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise ValueError("prepare request root must be an object")
    if value.get("protocol_version") != PROTOCOL_VERSION:
        raise ValueError(
            f"unsupported protocol_version: {value.get('protocol_version')!r}"
        )
    return value


def write_result(path: Path, result: dict[str, Any]) -> None:
    if result.get("protocol_version") != PROTOCOL_VERSION:
        raise ValueError("prepare result must use pocbox.prepare.v1")
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(
        json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    temporary.replace(path)


def prepare_runtime_root(request: dict[str, Any]) -> Path:
    workspace = request.get("workspace")
    if not isinstance(workspace, dict):
        raise ValueError("workspace must be an object")
    workspace_root = Path(str(workspace.get("path") or "")).resolve()
    runtime_root = Path(str(workspace.get("runtime_output_path") or "")).resolve()
    if not runtime_root.is_relative_to(workspace_root):
        raise ValueError("runtime_output_path must stay inside workspace.path")
    if runtime_root == workspace_root:
        raise ValueError("runtime_output_path must not equal workspace.path")
    if runtime_root.exists():
        if runtime_root.is_symlink():
            raise ValueError("runtime_output_path must not be a symlink")
        shutil.rmtree(runtime_root)
    for child in ("toolchain", "customization", "scripts", "logs", "artifacts"):
        (runtime_root / child).mkdir(parents=True, exist_ok=True)
    for child in ("reproducers", "stderr", "logs"):
        (runtime_root / "artifacts" / child).mkdir(parents=True, exist_ok=True)
    return runtime_root


def empty_handle() -> dict[str, Any]:
    return {
        "path": "",
        "guidance_text": "",
        "ssh": {
            "alias": "",
            "remote_root": "",
            "env_script": "",
            "healthcheck_command": "",
            "scratch_root": "",
        },
        "docker": {"reference_type": "", "reference": ""},
        "dockerfile_path": "",
        "docker_build_context": "",
        "docker_build_target": "",
        "docker_build_args": {},
        "compose_file": "",
        "project_dir": "",
        "workspace_dir": "",
        "code_path": "",
        "copyable": None,
        "reusable": None,
        "services": [],
        "ports": [],
        "service_relations": [],
        "notes": "",
    }


def _sanitize_tag_component(value: str | None, *, fallback: str) -> str:
    raw = (value or fallback).strip() or fallback
    component = "".join(ch.lower() if ch.isalnum() else "-" for ch in raw)
    component = "-".join(part for part in component.split("-") if part)
    return component or fallback


def scan_unique_tag_component(request: dict[str, Any]) -> str:
    execution = (
        request.get("execution") if isinstance(request.get("execution"), dict) else {}
    )
    source = request.get("source") if isinstance(request.get("source"), dict) else {}
    environment = _sanitize_tag_component(
        str(execution.get("environment_id") or ""),
        fallback="environment",
    )
    commit = _sanitize_tag_component(
        str(source.get("commit") or "workspace")[:12],
        fallback="workspace",
    )
    scan = _sanitize_tag_component(
        str(execution.get("scan_id") or ""),
        fallback="scanless",
    )
    return f"{environment}-{commit}-{scan}"


def shell_exports(request: dict[str, Any]) -> str:
    settings = request.get("settings")
    build_sources = settings.get("build_sources") if isinstance(settings, dict) else {}
    if not isinstance(build_sources, dict):
        build_sources = {}
    environment = build_sources.get("environment")
    if not isinstance(environment, dict):
        environment = {}
    lines = [
        f"export {key}={shlex.quote(str(value))}"
        for key, value in sorted(environment.items())
        if value
    ]
    lines.extend(
        [
            "brainafk_docker_proxy_args=()",
            "brainafk_docker_use_host_network=0",
        ]
    )
    if bool(build_sources.get("forward_proxy_env", True)):
        joined_keys = " ".join(PROXY_KEYS)
        lines.extend(
            [
                f"for key in {joined_keys}; do",
                '  value="${!key:-}"',
                '  if [[ -n "$value" ]]; then',
                '    brainafk_docker_proxy_args+=(--build-arg "$key=$value")',
                '    if [[ "$value" == http://127.0.0.1:* '
                '|| "$value" == https://127.0.0.1:* '
                '|| "$value" == http://localhost:* '
                '|| "$value" == https://localhost:* ]]; then',
                "      brainafk_docker_use_host_network=1",
                "    fi",
                "  fi",
                "done",
            ]
        )
    network = str(build_sources.get("docker_build_network") or "auto")
    if network == "host":
        lines.append("brainafk_docker_use_host_network=1")
    elif network == "default":
        lines.append("brainafk_docker_use_host_network=0")
    lines.extend(
        [
            'brainafk_docker_build_options=("${brainafk_docker_proxy_args[@]}")',
            'if [[ "$brainafk_docker_use_host_network" == "1" ]]; then',
            "  brainafk_docker_build_options=(--network host "
            '"${brainafk_docker_build_options[@]}")',
            "fi",
            "brainafk_source_build_args=(",
        ]
    )
    for key, value in sorted(environment.items()):
        if value:
            lines.append(f"  --build-arg {shlex.quote(str(key) + '=' + str(value))}")
    lines.append(")")
    return "\n".join(lines)


def docker_build_options(request: dict[str, Any]) -> list[str]:
    settings = request.get("settings")
    build_sources = settings.get("build_sources") if isinstance(settings, dict) else {}
    if not isinstance(build_sources, dict):
        build_sources = {}
    environment = build_sources.get("environment")
    if not isinstance(environment, dict):
        environment = {}
    options: list[str] = []
    use_host_network = (
        str(build_sources.get("docker_build_network") or "auto") == "host"
    )
    if bool(build_sources.get("forward_proxy_env", True)):
        for key in PROXY_KEYS:
            value = os.environ.get(key)
            if not value:
                continue
            options.extend(["--build-arg", f"{key}={value}"])
            if str(
                build_sources.get("docker_build_network") or "auto"
            ) == "auto" and value.startswith(
                (
                    "http://127.0.0.1:",
                    "https://127.0.0.1:",
                    "http://localhost:",
                    "https://localhost:",
                )
            ):
                use_host_network = True
    if use_host_network:
        options[:0] = ["--network", "host"]
    for key, value in sorted(environment.items()):
        if value:
            options.extend(["--build-arg", f"{key}={value}"])
    return options
