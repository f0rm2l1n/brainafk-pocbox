#!/usr/bin/env python3
"""Inspect a running or finished BrainAFK PoC task's agent conversation.

Two data sources are supported:

* live OpenCode SQLite store (``opencode.db``) discovered from the running
  ``opencode run`` process or ``/tmp/brainafk-poc-tools-*``;
* durable BrainAFK ``agent_logs/<phase>/*.jsonl`` records after the task ends.

Examples:

    # live view while the task is running
    python3 scripts/inspect-poc-progress.py --root-dir /tmp/brainafk-poc-task --watch

    # save a consistent copy of the live OpenCode DB for later analysis
    python3 scripts/inspect-poc-progress.py \
        --root-dir /tmp/brainafk-poc-task --snapshot /tmp/poc-opencode.db

    # inspect a finished task (falls back to agent_logs automatically)
    python3 scripts/inspect-poc-progress.py --root-dir /tmp/brainafk-poc-task

The output can contain report text and command output; review it before sharing.
"""

from __future__ import annotations

import argparse
import json
import os
import sqlite3
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any


def _proc_environ(pid: str) -> dict[str, str]:
    try:
        raw = Path(f"/proc/{pid}/environ").read_bytes()
    except OSError:
        return {}
    result: dict[str, str] = {}
    for item in raw.split(b"\0"):
        if b"=" not in item:
            continue
        key, value = item.split(b"=", 1)
        result[key.decode("utf-8", "replace")] = value.decode("utf-8", "replace")
    return result


def _proc_cmdline(pid: str) -> str:
    try:
        raw = Path(f"/proc/{pid}/cmdline").read_bytes()
    except OSError:
        return ""
    return raw.replace(b"\0", b" ").decode("utf-8", "replace")


def _active_opencode_databases() -> list[Path]:
    found: list[Path] = []
    proc = Path("/proc")
    if not proc.is_dir():
        return found
    for entry in proc.iterdir():
        if not entry.name.isdigit():
            continue
        command = _proc_cmdline(entry.name)
        if "opencode" not in command or " run" not in f" {command}":
            continue
        data_home = _proc_environ(entry.name).get("XDG_DATA_HOME")
        if not data_home:
            continue
        candidate = Path(data_home) / "opencode" / "opencode.db"
        if candidate.is_file():
            found.append(candidate)
    return found


def _candidate_databases(root_dir: Path | None) -> list[Path]:
    candidates: list[Path] = []
    if root_dir is not None and root_dir.is_dir():
        candidates.extend(root_dir.rglob("opencode.db"))
    candidates.extend(_active_opencode_databases())
    candidates.extend(
        Path("/tmp").glob("brainafk-poc-tools-*/opencode/.local/share/opencode/opencode.db")
    )
    unique: dict[Path, None] = {}
    for path in candidates:
        try:
            if path.is_file():
                unique[path.resolve()] = None
        except OSError:
            continue
    return sorted(unique, key=lambda item: item.stat().st_mtime, reverse=True)


def _short(value: Any, limit: int = 220) -> str:
    text = str(value or "").replace("\r", " ").replace("\n", " ")
    text = " ".join(text.split())
    if len(text) > limit:
        return text[: limit - 1] + "…"
    return text


def _clock(milliseconds: int | None) -> str:
    if not milliseconds:
        return "--:--:--"
    return datetime.fromtimestamp(milliseconds / 1000).strftime("%H:%M:%S")


def _load_json(raw: str) -> dict[str, Any]:
    try:
        value = json.loads(raw)
    except (TypeError, ValueError):
        return {}
    return value if isinstance(value, dict) else {}


def _part_lines(data: dict[str, Any], stamp: str) -> list[str]:
    kind = str(data.get("type") or "?")
    if kind == "text":
        return [f"{stamp} TEXT     {_short(data.get('text'))}"]
    if kind == "reasoning":
        return [f"{stamp} THINK    {_short(data.get('text'))}"]
    if kind == "tool":
        state = data.get("state") or {}
        status = state.get("status") or "?"
        tool = data.get("tool") or "?"
        payload = state.get("input") or {}
        detail = ""
        if isinstance(payload, dict):
            for key in ("description", "command", "filePath", "path", "pattern", "name"):
                if payload.get(key):
                    detail = _short(payload[key], 180)
                    break
        if not detail:
            detail = _short(payload, 180)
        lines = [f"{stamp} TOOL     {tool:<10} {status:<10} {detail}"]
        if status == "error":
            lines.append(f"{'':10} error: {_short(state.get('error'))}")
        return lines
    if kind == "step-finish":
        tokens = data.get("tokens") or {}
        return [f"{stamp} STEP     finish={data.get('reason')} total={tokens.get('total', '?')}"]
    if kind == "step-start":
        return [f"{stamp} STEP     start"]
    return [f"{stamp} {kind.upper():<8} {_short(data)}"]


def _print_db(db: Path, limit: int, snapshot: Path | None) -> int:
    if not db.is_file():
        print(f"opencode database not found: {db}", file=sys.stderr)
        return 2
    try:
        conn = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=2.0)
        conn.row_factory = sqlite3.Row
        conn.execute("pragma query_only=on")
    except sqlite3.Error as exc:
        print(f"cannot open {db}: {exc}", file=sys.stderr)
        return 2
    try:
        if snapshot is not None:
            snapshot.parent.mkdir(parents=True, exist_ok=True)
            target = sqlite3.connect(str(snapshot))
            try:
                conn.backup(target)
            finally:
                target.close()
            print(f"snapshot: {snapshot}")
        sessions = list(
            conn.execute(
                "select id, title, time_created, time_updated, cost, "
                "tokens_input, tokens_output, tokens_reasoning "
                "from session order by time_updated desc"
            )
        )
        if not sessions:
            print(f"db: {db}")
            print("no OpenCode sessions yet")
            return 0
        session = sessions[0]
        print(f"db: {db}")
        print(f"session: {session['id']}  title={session['title']}")
        print(
            "updated: {clock}  tokens: input={inp} output={out} reasoning={reason} cost={cost}".format(
                clock=_clock(session["time_updated"]),
                inp=session["tokens_input"],
                out=session["tokens_output"],
                reason=session["tokens_reasoning"],
                cost=session["cost"],
            )
        )
        counts = {
            str(row[0]): row[1]
            for row in conn.execute(
                "select json_extract(data, '$.type') as kind, count(*) "
                "from part where session_id = ? group by kind order by kind",
                (session["id"],),
            )
        }
        if counts:
            print("events: " + "  ".join(f"{key}={value}" for key, value in sorted(counts.items())))
        print()
        rows = list(
            conn.execute(
                "select time_created, data from part where session_id = ? "
                "order by time_created desc limit ?",
                (session["id"], limit),
            )
        )
        for row in reversed(rows):
            for line in _part_lines(_load_json(row["data"]), _clock(row["time_created"])):
                print(line)
    finally:
        conn.close()
    return 0


def _agent_log_events(root_dir: Path) -> list[tuple[str, str, dict[str, Any]]]:
    events: list[tuple[str, str, dict[str, Any]]] = []
    for path in sorted(root_dir.glob("**/agent_logs/*/*.jsonl")):
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except OSError:
            continue
        for raw in lines:
            try:
                record = json.loads(raw)
            except ValueError:
                continue
            part = (record.get("payload") or {}).get("part")
            if not isinstance(part, dict):
                continue
            timestamp = str(record.get("timestamp") or "")
            phase = str(record.get("phase") or path.parent.name)
            events.append((timestamp, phase, part))
    events.sort(key=lambda item: item[0])
    return events


def _print_agent_logs(root_dir: Path, limit: int) -> int:
    events = _agent_log_events(root_dir)
    if not events:
        print(f"no agent_logs/*.jsonl events under {root_dir}", file=sys.stderr)
        return 2
    phases: dict[str, int] = {}
    tools: dict[str, int] = {}
    for _, phase, part in events:
        phases[phase] = phases.get(phase, 0) + 1
        if part.get("type") == "tool":
            tool = str(part.get("tool") or "?")
            tools[tool] = tools.get(tool, 0) + 1
    print(f"agent_logs: {root_dir}")
    print("phases: " + "  ".join(f"{key}={value}" for key, value in sorted(phases.items())))
    if tools:
        print("tools:  " + "  ".join(f"{key}={value}" for key, value in sorted(tools.items())))
    print()
    for timestamp, phase, part in events[-limit:]:
        try:
            clock = datetime.fromisoformat(timestamp).strftime("%H:%M:%S")
        except ValueError:
            clock = "--:--:--"
        for line in _part_lines(part, clock):
            print(f"{phase:<11} {line}")
    return 0


def _render(root_dir: Path | None, db: Path | None, limit: int, snapshot: Path | None) -> int:
    candidates = [db] if db is not None else _candidate_databases(root_dir)
    if candidates:
        return _print_db(candidates[0], limit, snapshot)
    if root_dir is not None and root_dir.is_dir():
        return _print_agent_logs(root_dir, limit)
    print("no OpenCode database or agent_logs found; pass --db or --root-dir", file=sys.stderr)
    return 2


def _configure_stdio_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(encoding="utf-8", errors="replace")
            except (OSError, ValueError):
                pass


def main() -> int:
    _configure_stdio_utf8()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root-dir", type=Path, help="SDK root_dir (searches opencode.db/agent_logs)")
    parser.add_argument("--db", type=Path, help="explicit opencode.db path")
    parser.add_argument("--snapshot", type=Path, help="write a consistent copy of the DB here")
    parser.add_argument("--limit", type=int, default=20, help="latest events to show")
    parser.add_argument("--watch", action="store_true", help="refresh continuously")
    parser.add_argument("--interval", type=float, default=2.0, help="refresh interval for --watch")
    args = parser.parse_args()

    if not args.watch:
        return _render(args.root_dir, args.db, args.limit, args.snapshot)

    try:
        while True:
            if os.environ.get("TERM"):
                os.system("clear")
            _render(args.root_dir, args.db, args.limit, args.snapshot)
            time.sleep(max(args.interval, 0.5))
    except KeyboardInterrupt:
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
