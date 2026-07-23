#!/usr/bin/env python3
"""Tiny loopback-only HTTP resource used by the example preset."""

from __future__ import annotations

import argparse
import json
import threading
import urllib.request
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse


class RequestHandler(BaseHTTPRequestHandler):
    server_version = "PocBoxExample/1"

    def send_json(self, status: HTTPStatus, payload: dict[str, object]) -> None:
        body = json.dumps(payload, sort_keys=True).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        request = urlparse(self.path)
        if request.path == "/health":
            self.send_json(
                HTTPStatus.OK,
                {"status": "ok"},
            )
            return
        if request.path == "/echo":
            message = parse_qs(request.query).get("message", [""])[0]
            self.send_json(HTTPStatus.OK, {"message": message})
            return
        self.send_json(HTTPStatus.NOT_FOUND, {"error": "not found"})

    def log_message(self, format_string: str, *args: object) -> None:
        print(
            f"{self.address_string()} - {format_string % args}",
            flush=True,
        )


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--self-test", action="store_true")
    return parser.parse_args()


def self_test() -> int:
    server = ThreadingHTTPServer(("127.0.0.1", 0), RequestHandler)
    thread = threading.Thread(target=server.serve_forever)
    thread.start()
    try:
        host, port = server.server_address
        with urllib.request.urlopen(
            f"http://{host}:{port}/health",
            timeout=2,
        ) as response:
            payload = json.load(response)
        expected = {"status": "ok"}
        if payload != expected:
            raise RuntimeError(f"unexpected health response: {payload!r}")
    finally:
        server.shutdown()
        server.server_close()
        thread.join()
    print("example resource self-test passed")
    return 0


def main() -> int:
    args = parse_args()
    if args.self_test:
        return self_test()
    server = ThreadingHTTPServer((args.host, args.port), RequestHandler)
    host, port = server.server_address
    print(f"serving on http://{host}:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
