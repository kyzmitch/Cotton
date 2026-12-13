#!/usr/bin/env python3
"""Local HLS fixture server for spike 9.1.2 (stdlib only).

Serves fixtures from ./fixtures with Range support, logs one JSON line per request,
and exposes gated paths that return 403 unless Cookie, Referer, or User-Agent match.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Optional
from urllib.parse import unquote

DEFAULT_FIXTURES_DIR = Path(__file__).resolve().parent / "fixtures"
LOG_PATH = Path(__file__).resolve().parent / "requests.log"

CONTENT_TYPES = {
    ".m3u8": "application/vnd.apple.mpegurl",
    ".ts": "video/mp2t",
    ".m4s": "video/iso.segment",
    ".mp4": "video/mp4",
    ".key": "application/octet-stream",
}

# Fixed test values for criterion 1 (task 9.1.4).
EXPECTED_COOKIE = "spike_session=fixture"
EXPECTED_REFERER_SUFFIX = "/gate/referer/"
EXPECTED_USER_AGENT = "HLSSpikeTestUA/1.0"


def _log_request(
    method: str,
    path: str,
    headers: dict[str, str],
    status: int,
    log_file: Path,
) -> None:
    entry = {
        "time": datetime.now(timezone.utc).isoformat(),
        "method": method,
        "path": path,
        "range": headers.get("Range"),
        "cookie": headers.get("Cookie"),
        "referer": headers.get("Referer"),
        "user_agent": headers.get("User-Agent"),
        "status": status,
    }
    line = json.dumps(entry, ensure_ascii=False)
    print(line, flush=True)
    with log_file.open("a", encoding="utf-8") as fh:
        fh.write(line + "\n")


def _gate_allowed(path: str, headers: dict[str, str]) -> Optional[int]:
    """Return HTTP status if gated path fails, else None (allow)."""
    if path.startswith("/gate/cookie/"):
        cookie = headers.get("Cookie", "")
        if EXPECTED_COOKIE not in cookie:
            return HTTPStatus.FORBIDDEN
    if path.startswith("/gate/referer/"):
        referer = headers.get("Referer", "")
        if EXPECTED_REFERER_SUFFIX not in referer:
            return HTTPStatus.FORBIDDEN
    if path.startswith("/gate/ua/"):
        if headers.get("User-Agent") != EXPECTED_USER_AGENT:
            return HTTPStatus.FORBIDDEN
    return None


def _resolve_file(url_path: str) -> Optional[Path]:
    # Strip leading slash and map to fixtures tree.
    rel = unquote(url_path.lstrip("/"))
    if rel.startswith("gate/"):
        # /gate/cookie/smoke-ts/index.m3u8 → smoke-ts/index.m3u8
        parts = rel.split("/", 2)
        if len(parts) >= 3:
            rel = parts[2]
        else:
            return None
    root = HLSRequestHandler.fixtures_root
    candidate = (root / rel).resolve()
    try:
        candidate.relative_to(root.resolve())
    except ValueError:
        return None
    if candidate.is_file():
        return candidate
    return None


class HLSRequestHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    log_path = LOG_PATH
    fixtures_root = DEFAULT_FIXTURES_DIR

    def log_message(self, format: str, *args) -> None:  # noqa: A003
        # Suppress default stderr logging; we emit structured JSON instead.
        pass

    def do_GET(self) -> None:  # noqa: N802
        self._serve("GET")

    def do_HEAD(self) -> None:  # noqa: N802
        self._serve("HEAD", head_only=True)

    def _serve(self, method: str, head_only: bool = False) -> None:
        path = self.path.split("?", 1)[0]
        headers = {k: v for k, v in self.headers.items()}

        gate_status = _gate_allowed(path, headers)
        if gate_status is not None:
            _log_request(method, path, headers, gate_status, self.log_path)
            self.send_response(gate_status)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            if not head_only:
                self.wfile.write(b"Forbidden\n")
            return

        file_path = _resolve_file(path)
        if file_path is None:
            _log_request(method, path, headers, HTTPStatus.NOT_FOUND, self.log_path)
            self.send_error(HTTPStatus.NOT_FOUND)
            return

        data = file_path.read_bytes()
        total = len(data)
        content_type = CONTENT_TYPES.get(file_path.suffix.lower(), "application/octet-stream")

        start = 0
        end = total - 1
        status = HTTPStatus.OK
        range_header = self.headers.get("Range")
        if range_header:
            match = re.match(r"bytes=(\d+)-(\d*)", range_header)
            if match:
                start = int(match.group(1))
                end = int(match.group(2)) if match.group(2) else total - 1
                end = min(end, total - 1)
                status = HTTPStatus.PARTIAL_CONTENT

        chunk = data[start : end + 1]
        _log_request(method, path, headers, status, self.log_path)

        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(len(chunk)))
        if status == HTTPStatus.PARTIAL_CONTENT:
            self.send_header("Content-Range", f"bytes {start}-{end}/{total}")
        self.end_headers()
        if not head_only:
            self.wfile.write(chunk)


def main() -> int:
    parser = argparse.ArgumentParser(description="HLS spike fixture server")
    parser.add_argument("--host", default="0.0.0.0", help="Bind address (default: 0.0.0.0)")
    parser.add_argument("--port", type=int, default=8765, help="TCP port (default: 8765)")
    parser.add_argument(
        "--fixtures",
        type=Path,
        default=DEFAULT_FIXTURES_DIR,
        help="Directory with generated fixtures",
    )
    parser.add_argument("--log", type=Path, default=LOG_PATH, help="JSON log file path")
    args = parser.parse_args()

    fixtures_dir = args.fixtures.resolve()
    if not fixtures_dir.is_dir():
        print(f"Fixtures directory not found: {fixtures_dir}", file=sys.stderr)
        print("Run make-fixtures.sh first.", file=sys.stderr)
        return 1

    args.log.parent.mkdir(parents=True, exist_ok=True)
    HLSRequestHandler.log_path = args.log
    HLSRequestHandler.fixtures_root = fixtures_dir

    server = ThreadingHTTPServer((args.host, args.port), HLSRequestHandler)
    print(f"Serving {fixtures_dir} at http://{args.host}:{args.port}/", flush=True)
    print(f"Smoke playlist: http://127.0.0.1:{args.port}/smoke-ts/index.m3u8", flush=True)
    print(f"Cookie-gated:   http://127.0.0.1:{args.port}/gate/cookie/smoke-ts/index.m3u8", flush=True)
    print(f"Expected Cookie: {EXPECTED_COOKIE}", flush=True)
    print(f"Expected UA:     {EXPECTED_USER_AGENT}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())