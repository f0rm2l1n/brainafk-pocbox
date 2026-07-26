"""Protocol helpers shared by PocBox prepare builders."""

from __future__ import annotations

import json
import os
import shlex
import stat
import subprocess
from pathlib import Path
from typing import Any


PROTOCOL_VERSION = "pocbox.prepare.v1"
RUNTIME_MANIFEST_PROTOCOL = "pocbox.runtime-manifest.v1"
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
    """Create the runtime root after verifying the adapter ownership contract.

    The adapter must remove any prior output before invoking a builder. Builders
    own the new tree completely, but never clean a path left by an earlier run.
    """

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
        raise ValueError(
            "runtime_output_path must not exist when the builder is invoked"
        )
    for child in ("toolchain", "customization", "scripts", "logs", "artifacts"):
        (runtime_root / child).mkdir(parents=True, exist_ok=True)
    for child in ("reproducers", "stderr", "logs"):
        (runtime_root / "artifacts" / child).mkdir(parents=True, exist_ok=True)
    return runtime_root


def validate_owned_tree(
    *roots: Path,
    expected_uid: int | None = None,
    expected_gid: int | None = None,
) -> None:
    """Require builder-owned trees to remain owned and manageable by the caller."""

    uid = os.geteuid() if expected_uid is None else expected_uid
    gid = os.getegid() if expected_gid is None else expected_gid
    violations: list[str] = []
    for root in roots:
        if not root.exists():
            continue
        paths = [root]
        walk_errors: list[OSError] = []
        for directory, child_directories, child_files in os.walk(
            root,
            followlinks=False,
            onerror=walk_errors.append,
        ):
            paths.extend(
                Path(directory) / child
                for child in (*child_directories, *child_files)
            )
        for error in walk_errors:
            violations.append(f"{root}: cannot inspect ownership: {error}")
        for path in paths:
            try:
                metadata = path.lstat()
            except OSError as exc:
                violations.append(f"{path}: cannot inspect ownership: {exc}")
                continue
            if metadata.st_uid != uid or metadata.st_gid != gid:
                violations.append(
                    f"{path}: owner={metadata.st_uid}:{metadata.st_gid}, expected={uid}:{gid}"
                )
            if stat.S_ISDIR(metadata.st_mode) and not metadata.st_mode & stat.S_IWUSR:
                violations.append(f"{path}: owner write bit is required")
            if len(violations) >= 20:
                break
        if len(violations) >= 20:
            break
    if violations:
        raise PermissionError(
            "PocBox builder produced a tree that the caller does not own:\n"
            + "\n".join(violations)
        )


def observe_source_commit(request: dict[str, Any], *, self_test: bool) -> str:
    """Observe and verify the source revision without changing the checkout."""

    if self_test:
        return ""
    source = request.get("source")
    if not isinstance(source, dict):
        raise ValueError("source must be an object")
    source_root = Path(str(source.get("path") or "")).resolve()
    if not source_root.is_dir():
        raise ValueError(f"source.path is not a directory: {source_root}")
    completed = subprocess.run(
        ["git", "-C", str(source_root), "rev-parse", "HEAD"],
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if completed.returncode:
        raise ValueError(
            "source.path must be a readable Git checkout: "
            f"{completed.stderr.strip() or source_root}"
        )
    observed = completed.stdout.strip()
    expected = str(source.get("commit") or "").strip()
    if expected and observed != expected:
        raise ValueError(
            "source checkout does not match the scan commit: "
            f"expected {expected}, observed {observed}"
        )
    return observed


def write_runtime_manifest(runtime_root: Path, manifest: dict[str, Any]) -> Path:
    """Write the single versioned runtime manifest owned by the builder."""

    manifest_path = runtime_root / "environment_manifest.json"
    payload = {
        **manifest,
        "protocol_version": RUNTIME_MANIFEST_PROTOCOL,
    }
    temporary = manifest_path.with_suffix(".json.tmp")
    temporary.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    temporary.replace(manifest_path)
    return manifest_path


def detect_kernel_qemu_runtime(
    runtime_root: Path,
    *,
    kernel_image_paths: tuple[str, ...],
) -> dict[str, object]:
    """Return the stable kernel/QEMU artifact contract for a prepared runtime."""

    def existing(relative_paths: tuple[str, ...]) -> list[str]:
        return [
            relative
            for relative in relative_paths
            if (runtime_root / relative).is_file()
        ]

    launchers = existing(("start-qemu.sh", "run-qemu.sh"))
    kernels = existing(kernel_image_paths)
    rootfs = existing(("rootfs.cpio", "rootfs.cpio.gz"))
    modules = [
        path.relative_to(runtime_root).as_posix()
        for path in sorted(runtime_root.rglob("*.ko"))[:100]
    ]
    vmlinux = existing(("vmlinux", "build/vmlinux"))
    missing = []
    if not launchers:
        missing.append("qemu_launcher")
    if not kernels:
        missing.append("kernel_image")
    if not rootfs:
        missing.append("rootfs_or_initramfs")
    detected = bool(launchers or kernels or rootfs or modules)
    return {
        "detected": detected,
        "ready": detected and not missing,
        "launcher_paths": launchers,
        "kernel_image_paths": kernels,
        "rootfs_paths": rootfs,
        "module_paths": modules,
        "vmlinux_paths": vmlinux,
        "missing_required": missing if detected else [],
    }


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
