from pathlib import Path

import pytest


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]


@pytest.mark.parametrize(
    (
        "relative_path",
        "source_application",
        "first_network_operation",
        "expected_occurrences",
    ),
    [
        (
            "civetweb_web_docker/runtime/Dockerfile",
            's|http://archive.ubuntu.com/ubuntu|${ubuntu_mirror}|g',
            "apt-get update;",
            1,
        ),
        (
            "libxml2_userspace_asan_docker/runtime/Dockerfile",
            's|http://archive.ubuntu.com/ubuntu|${ubuntu_mirror}|g',
            "apt-get update;",
            1,
        ),
        (
            "umdk_userspace_asan_docker/runtime/Dockerfile",
            's|http://archive.ubuntu.com/ubuntu|${ubuntu_mirror}|g',
            "apt-get update;",
            1,
        ),
        (
            "linux_rxrpc_kasan_qemu/runtime/toolchain.Dockerfile",
            's|http://archive.ubuntu.com/ubuntu|${ubuntu_mirror}|g',
            "apt-get update;",
            1,
        ),
        (
            "euler_urma_kasan_qemu/runtime/builder/Dockerfile",
            'use_mirror "$archive_mirror" "$ports_mirror";',
            "apt-get update;",
            1,
        ),
        (
            "umdk_urma_overlay_qemu/runtime/builder/Dockerfile",
            'use_mirror "$mirror";',
            "apt-get update;",
            1,
        ),
        (
            "opengauss_openeuler_docker/runtime/Dockerfile",
            'baseurl=${BRAINAFK_DNF_BASEURL:-}|g',
            "dnf install -y ca-certificates",
            2,
        ),
    ],
)
def test_configured_package_source_is_applied_before_network_access(
    relative_path: str,
    source_application: str,
    first_network_operation: str,
    expected_occurrences: int,
) -> None:
    dockerfile = (REPOSITORY_ROOT / relative_path).read_text(encoding="utf-8")
    source_offsets = [
        offset
        for offset in range(len(dockerfile))
        if dockerfile.startswith(source_application, offset)
    ]
    network_offsets = [
        offset
        for offset in range(len(dockerfile))
        if dockerfile.startswith(first_network_operation, offset)
    ]

    assert len(source_offsets) == expected_occurrences
    assert len(network_offsets) == expected_occurrences
    assert all(source < network for source, network in zip(source_offsets, network_offsets))
