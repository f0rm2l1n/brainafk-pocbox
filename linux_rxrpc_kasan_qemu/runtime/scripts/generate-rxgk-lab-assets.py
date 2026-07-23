#!/usr/bin/env python3
"""Generate deterministic RxGK lab assets for the Linux RxRPC QEMU preset."""

from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path


SERVICE_ID = 7001
SECURITY_INDEX_YFS_RXGK = 6
KVNO = 1
ENCTYPE_AES128_CTS_HMAC_SHA1_96 = 0x0011
SECURITY_LEVEL_PLAIN = 0
CELL = b"brainafk.local"
CLIENT_KEY_DESC = "brainafk@local"


def _xdr_u32(value: int) -> bytes:
    return struct.pack(">I", value)


def _xdr_u64(value: int) -> bytes:
    return struct.pack(">Q", value)


def _xdr_opaque(data: bytes) -> bytes:
    padding = (-len(data)) % 4
    return _xdr_u32(len(data)) + data + (b"\0" * padding)


def _build_client_token_xdr(server_key: bytes) -> bytes:
    token_container = (
        _xdr_u32(KVNO)
        + _xdr_u32(ENCTYPE_AES128_CTS_HMAC_SHA1_96)
        + _xdr_opaque(_build_default_yfs_ticket(server_key))
    )

    token_body = b"".join(
        [
            _xdr_u64(0),  # begintime: unset
            _xdr_u64(0),  # endtime: no parser-side expiry
            _xdr_u64(SECURITY_LEVEL_PLAIN),
            _xdr_u64(0),  # lifetime
            _xdr_u64(0),  # bytelife
            _xdr_u64(ENCTYPE_AES128_CTS_HMAC_SHA1_96),
            _xdr_opaque(server_key),
            _xdr_opaque(token_container),
        ]
    )
    token = _xdr_u32(SECURITY_INDEX_YFS_RXGK) + token_body
    return (
        _xdr_u32(0)
        + _xdr_opaque(CELL)
        + _xdr_u32(1)
        + _xdr_u32(len(token))
        + token
    )


def _build_default_yfs_ticket(session_key: bytes) -> bytes:
    # Default YFS ticket shape consumed by rxgk_yfs_decode_ticket() after the
    # token container is decrypted. This fixture is intentionally plaintext;
    # it gives PoC authors the exact structure to encrypt with the server key.
    words = [
        SECURITY_LEVEL_PLAIN,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
    ]
    ticket = _xdr_u32(ENCTYPE_AES128_CTS_HMAC_SHA1_96) + _xdr_opaque(session_key)
    ticket += b"".join(_xdr_u32(word) for word in words)
    return ticket


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("output_dir", type=Path)
    args = parser.parse_args()

    out = args.output_dir
    out.mkdir(parents=True, exist_ok=True)
    (out / "bin").mkdir(exist_ok=True)
    (out / "payloads").mkdir(exist_ok=True)

    server_key = bytes(range(16))
    server_desc = (
        f"{SERVICE_ID}:{SECURITY_INDEX_YFS_RXGK}:{KVNO}:"
        f"{ENCTYPE_AES128_CTS_HMAC_SHA1_96}"
    )
    client_payload = _build_client_token_xdr(server_key)

    (out / "payloads" / "rxgk-server-aes128.key").write_bytes(server_key)
    (out / "payloads" / "rxgk-client-token.xdr").write_bytes(client_payload)
    (out / "payloads" / "rxgk-default-yfs-ticket.plain").write_bytes(
        _build_default_yfs_ticket(server_key)
    )
    (out / "constants.json").write_text(
        json.dumps(
            {
                "service_id": SERVICE_ID,
                "security_index": SECURITY_INDEX_YFS_RXGK,
                "kvno": KVNO,
                "enctype": ENCTYPE_AES128_CTS_HMAC_SHA1_96,
                "security_level": SECURITY_LEVEL_PLAIN,
                "server_key_description": server_desc,
                "client_key_description": CLIENT_KEY_DESC,
                "server_key_payload": "payloads/rxgk-server-aes128.key",
                "client_key_payload": "payloads/rxgk-client-token.xdr",
                "plain_default_yfs_ticket": "payloads/rxgk-default-yfs-ticket.plain",
            },
            indent=2,
            sort_keys=True,
        )
        + "\n",
        encoding="utf-8",
    )
    (out / "README.md").write_text(
        "\n".join(
            [
                "# BrainAFK RxGK lab assets",
                "",
                "Deterministic test materials for Linux 7.0-rc3 RxGK PoCs.",
                "",
                "- `payloads/rxgk-server-aes128.key` is the server `rxrpc_s` key",
                "  payload for description `7001:6:1:17`.",
                "- `payloads/rxgk-client-token.xdr` is a parser-valid client",
                "  `rxrpc` YFS-RxGK key payload.",
                "- `payloads/rxgk-default-yfs-ticket.plain` is the plaintext",
                "  default YFS ticket structure used as a fixture for PoCs that",
                "  need to generate a real encrypted RXGK_TokenContainer.",
                "",
                "Run `/opt/brainafk/rxgk-lab/bin/rxgk-load-keys` in the guest",
                "to load the server keyring and client key through the real",
                "kernel key parsers. This helper does not claim a full encrypted",
                "RxGK handshake by itself.",
                "",
            ]
        ),
        encoding="utf-8",
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
