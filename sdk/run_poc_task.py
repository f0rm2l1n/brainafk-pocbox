#!/usr/bin/env python3
"""Run a standalone BrainAFK PoC task against this example's two-slot bundle.

The caller prepares a checkout (this example's source), one or more Markdown
vulnerability reports, and an LLM backend. The SDK starts one task, leases one
of the two slots from slots.jsonl, and drives compile/run/debug handbooks to
exercise the vulnerable kernel module and inspect its complete console log.

Usage (see the example README for the shell wrapper):

    python3 sdk/run_poc_task.py \
        --checkout /path/to/linux-kernel-misc-driver \
        --report reports/real-report.md \
        --bundle /path/to/linux-kernel-misc-driver/environment_bundle \
        --slots /path/to/linux-kernel-misc-driver/slots/slots.jsonl \
        --llm-url https://llm.example.com/v1 \
        --llm-key sk-... --llm-provider opencode --llm-model model-name \
        --llm-header 'X-Codehub={env:CODEHUB_TOKEN}' \
        --root-dir /data/brainafk/poc-task-example-01

This mirrors how brainafk_scheduler starts a standalone PoC task: the SDK is
created with its own root_dir, start_task() takes a live checkout + reports +
an external-bundle ScanEnvironmentInput, and status/result are polled until a
terminal state.

Request-header passthrough:
    --llm-header is repeatable and maps to LLMConfig.headers. Values may be
    literals or {env:VAR} references; export VAR before starting the runner.
    OpenCode writes them to the generated provider options.headers/xiaoO writes
    [llm.request_header_env]. Built-in x-engine-task-id/x-engine-task-type
    headers are added automatically and cannot be overridden.

    export CODEHUB_TOKEN='<customer-token>'
    python3 sdk/run_poc_task.py ... \
        --llm-header 'X-Codehub={env:CODEHUB_TOKEN}' \
        --llm-header 'X-Tenant=tenant-a'
"""

from __future__ import annotations

import argparse
import asyncio
import sys
from pathlib import Path

from brainafk.sdk import (
    BrainAFKPocEngine,
    LLMConfig,
    PocEngineConfig,
    PocReportInput,
    ScanEnvironmentInput,
)


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "Header example:\n"
            "  export CODEHUB_TOKEN='<customer-token>'\n"
            "  ... --llm-header 'X-Codehub={env:CODEHUB_TOKEN}' "
            "--llm-header 'X-Tenant=tenant-a'\n"
            "Values may be literal or {env:VAR}; built-in x-engine-* headers "
            "are automatic."
        ),
    )
    parser.add_argument("--checkout", type=Path, required=True, help="repo_path passed to the SDK")
    parser.add_argument("--report", action="append", default=[], help="Markdown report path (repeatable)")
    parser.add_argument("--bundle", type=Path, required=True, help="external bundle root (environment_bundle/)")
    parser.add_argument("--slots", type=Path, required=True, help="external slots.jsonl path")
    parser.add_argument("--concurrency", type=int, default=1)
    parser.add_argument("--root-dir", type=Path, required=True, help="private task root_dir")
    parser.add_argument("--llm-provider", choices=("opencode", "xiaoo"), default="opencode")
    parser.add_argument("--llm-url", required=True)
    parser.add_argument("--llm-key", required=True)
    parser.add_argument("--llm-model", default="")
    parser.add_argument(
        "--llm-header",
        action="append",
        default=[],
        metavar="NAME=VALUE",
        help=(
            "extra model request header (repeatable); use NAME={env:VAR} "
            "to resolve the value from VAR in the SDK environment"
        ),
    )
    parser.add_argument("--max-poc-attempts", type=int, default=1)
    parser.add_argument("--engine-task-id", default=None)
    parser.add_argument("--poll-interval", type=float, default=5.0)
    args = parser.parse_args()
    if not args.report:
        parser.error("at least one --report is required")
    return args


def _parse_llm_headers(values: list[str]) -> dict[str, str]:
    headers: dict[str, str] = {}
    seen: set[str] = set()
    for item in values:
        name, separator, value = item.partition("=")
        name = name.strip()
        if not separator or not name:
            raise SystemExit(f"invalid --llm-header {item!r}; expected NAME=VALUE")
        if name.casefold() in seen:
            raise SystemExit(f"duplicate --llm-header: {name}")
        seen.add(name.casefold())
        headers[name] = value
    return headers


async def _run(args: argparse.Namespace) -> int:
    bundle = args.bundle.resolve()
    slots = args.slots.resolve()
    checkout = args.checkout.resolve()
    for path in (bundle, slots, checkout):
        if not path.exists():
            raise SystemExit(f"path does not exist: {path}")
    reports = [
        PocReportInput(id=f"report-{index}", report_path=Path(p).resolve())
        for index, p in enumerate(args.report, 1)
    ]
    async with BrainAFKPocEngine(args.root_dir) as engine:
        started = await engine.start_task(
            repo_path=checkout,
            reports=reports,
            engine_type="standalone-poc-example",
            engine_task_id=args.engine_task_id,
            concurrency=args.concurrency,
            llm_config=LLMConfig(
                provider=args.llm_provider,
                url=args.llm_url,
                key=args.llm_key,
                model=args.llm_model,
                headers=_parse_llm_headers(args.llm_header),
            ),
            created_by="linux-kernel-misc-driver-example",
            engine_config=PocEngineConfig(
                environment_input=ScanEnvironmentInput(
                    input_kind="external",
                    external_bundle_path=str(bundle),
                    external_slots_jsonl_path=str(slots),
                    requested_count=args.concurrency,
                ),
                scheduler_task_max_attempts=1,
                max_poc_attempts=args.max_poc_attempts,
            ),
        )
        if not started.accepted:
            raise SystemExit(f"start_task rejected: {started.error_message}")
        print(f"task_id={started.task_id} reports={started.report_count}")
        inspect_script = Path(__file__).resolve().parent.parent / "scripts" / "inspect-poc-progress.py"
        print(
            "inspect: "
            f"python3 {inspect_script} --root-dir {args.root_dir.resolve()} --watch"
        )

        while True:
            status = await engine.get_status()
            print(status.model_dump(mode="json"))
            if status.status in {"completed", "failed", "cancelled"}:
                break
            await asyncio.sleep(args.poll_interval)

        result = await engine.get_result()
        if result.error_message:
            print(f"get_result error: {result.error_message}", file=sys.stderr)
        print(f"result_path={result.report_path}")
        print(f"counts={result.counts}")
        for report in result.reports:
            print(
                f"report={report.report_id} status={report.status} "
                f"poc_source={report.poc_source_path} summary={report.summary}"
            )
        return 0 if result.status == "completed" else 1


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
    return asyncio.run(_run(_parse_args()))


if __name__ == "__main__":
    raise SystemExit(main())
