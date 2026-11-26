# Standalone PoC SDK 参数

本页说明 wheel 暴露的 `BrainAFKPocEngine` Python API。它描述 SDK 本身能配置什么；命令行 runner 只是这个 API 的一个示例调用方。

## API 入口

用独立的 `root_dir` 创建 engine，再调用一次 `start_task()`。一个 `BrainAFKPocEngine` 实例只能启动一个 task；结束后通过 `get_status()` 和 `get_result()` 查询状态与导出结果，也可以调用 `cancel()` 取消。

```python
from brainafk.sdk import (
    BrainAFKPocEngine,
    LLMConfig,
    PocEngineConfig,
    PocReportInput,
    ScanEnvironmentInput,
)


async with BrainAFKPocEngine(root_dir="/data/brainafk/task-001") as engine:
    started = await engine.start_task(
        repo_path="/work/linux-kernel-misc-driver",
        reports=[PocReportInput(id="report-1", report_path="reports/issue.md")],
        engine_type="standalone-poc-example",
        concurrency=1,
        llm_config=LLMConfig(
            provider="xiaoo",
            url="https://llm.example.com/v1",
            key=api_key,
            model="model-name",
        ),
        engine_config=PocEngineConfig(
            environment_input=ScanEnvironmentInput(
                input_kind="external",
                external_bundle_path="environment_bundle",
                external_slots_jsonl_path="slots/slots.jsonl",
                requested_count=1,
            ),
        ),
    )
    if not started.accepted:
        raise RuntimeError(started.error_message)
```

`root_dir` 是 SDK 私有运行目录，SDK 在这里保存数据库、日志、task metadata 和 workspace。若目录中有 `brainafk.toml`，engine 会从中读取基础运行配置。同一个 `root_dir` 不应同时交给多个 engine 使用。

## `start_task()` 参数

| 参数 | 必需 | 作用 |
|---|---|---|
| `repo_path` | 是 | 本地目标仓库 checkout。 |
| `repo_branch` | 否 | 预期的当前分支名。SDK 只校验 checkout 当前分支是否匹配，不会执行 checkout 或切换分支。 |
| `reports` | 是 | `PocReportInput` 列表；每项由非空 `id` 和 Markdown `report_path` 构成。每份报告针对同一个仓库独立验证。 |
| `engine_type` | 是 | 调用方的任务类型标签，记录到 task metadata；它不是 LLM provider。 |
| `concurrency` | 是 | 同时运行的报告任务数，必须是大于等于 1 的整数。 |
| `llm_config` | 是 | 一份 `LLMConfig`，指定模型 provider 和连接信息。 |
| `engine_config` | 是 | `PocEngineConfig`，配置环境和 PoC workflow。 |
| `engine_task_id` | 否 | 调用方自己的 task ID，用于和外部系统关联；不传时 SDK 使用内部 task ID。 |
| `skill_path` | 否 | 导入项目级 Skills 的目录。SDK 会从该目录导入 Skills。 |
| `created_by` | 否 | 调用方标识，记录到 task metadata。 |

Standalone PoC API 固定使用完整 scan mode 和 PoC workflow；不接受通用 `BrainAFKEngine.start_task()` 的 scan mode、scan scope 或 MCP 参数。

## `LLMConfig`

| 字段 | 默认值 | 作用 |
|---|---|---|
| `provider` | `None` | provider。可选 `claude`、`codex`、`opencode`、`xiaoo`；省略时使用 `brainafk.toml` 中的 provider。 |
| `url` | 必填 | 模型 API base URL。 |
| `key` | 必填 | 模型 API key。 |
| `model` | `""` | 模型名；空字符串时使用 provider 配置或 CLI 默认值。 |
| `headers` | `{}` | 附加模型请求头，值为普通字符串或 `{env:VAR}` 引用；支持 `opencode` / `opencode2` / `xiaoo`。 |
| `context_limit_tokens` | `None` | 模型上下文 token 上限。 |
| `max_output_tokens` | `16384` | 模型输出 token 上限。 |

若要覆盖 token 限制，`context_limit_tokens` 与 `max_output_tokens` 必须一起设置。API key 作为 Python 字符串传给 SDK；不要把密钥写入源码或提交到仓库。

### 自定义模型请求头

`headers` 用于访问要求额外 header 的模型网关。例如：

```python
LLMConfig(
    provider="opencode",
    url="https://llm.example.com/v1",
    key=api_key,
    model="model-name",
    headers={
        "X-Codehub": "{env:CODEHUB_TOKEN}",
        "X-Tenant": "tenant-a",
    },
)
```

- `X-Codehub` 使用 `{env:CODEHUB_TOKEN}`，实际值从 SDK 进程环境读取，避免写进配置或命令行。
- OpenCode 会把字面量写入生成的 provider 配置；xiaoO 统一写入 `[llm.request_header_env]`，字面量由 SDK 通过子进程环境变量传入。
- `x-engine-task-id` / `x-engine-task-type` 由 SDK 内置管理，禁止在 `headers` 中覆盖。
- xiaoO 还要求 headers 对应的 provider 是 OpenAI-compatible，并拒绝 `Authorization`、`Content-Type` 等保留头。

透传链路：

```text
runner --llm-header
  -> LLMConfig.headers
  -> ScanProviderProfile.headers
  -> OpenCode provider options.headers / xiaoO [llm.request_header_env]
```

runner 用法：

```bash
export CODEHUB_TOKEN='<customer-token>'
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --root-dir /tmp/brainafk-poc-task \
  --llm-provider opencode \
  --llm-url "$LLM_URL" --llm-key "$LLM_KEY" --llm-model "$LLM_MODEL" \
  --llm-header 'X-Codehub={env:CODEHUB_TOKEN}' \
  --llm-header 'X-Tenant=tenant-a'
```

`--llm-header` 可重复，每个参数是 `NAME=VALUE`。`{env:VAR}` 读取启动 runner 的进程环境，
不会自动读取某个 `.env` 文件；普通字符串也可以，但会以明文进入命令行历史。

## `PocEngineConfig`

| 字段 | 默认值 | 作用 |
|---|---|---|
| `environment_input` | 必填 | 环境来源，类型为 `ScanEnvironmentInput`。 |
| `scheduler_task_max_attempts` | `1` | scheduler task 层的最大尝试次数。 |
| `always_retry` | `False` | 控制 scheduler 对失败 task 的重试策略；与 PoC 的业务尝试次数分开。 |
| `max_poc_attempts` | `5` | 每份报告的 PoC 业务尝试上限。每次尝试内 Agent 仍可多次编译或运行 PoC。 |
| `enable_poc_adaptive_retry` | `True` | 让 Review 判断是否存在能补充动态证据的不同执行路径，并决定是否请求下一次尝试；受 `max_poc_attempts` 限制。 |
| `enable_poc_execute_skip` | `True` | 启用 Execute 阶段的 skip 控制。只有项目中导入了 `poc-skip-guidance` Skill 时，才会授权 Agent 按该 Skill 的规则 skip。 |
| `timeout_seconds` | `None` | Agent 工作任务的执行超时覆盖值；未设置时使用 BrainAFK 基础配置。它不等同于 runner 的轮询时长。 |
| `idle_timeout_seconds` | `None` | Agent 工作任务无输出时的空闲超时覆盖值；若同时设置执行超时，该值不得大于 `timeout_seconds`。 |
| `poc_extra_prompt` | `""` | 追加给 PoC workflow 的任务指引。 |
| `enable_poc_tell` | `False` | 在 Execute 前启用 PoC Tell 阶段，用于处理可复用的 PoC 知识。不能与外部 Customer PoC Service 同时启用。 |
| `poc_knowledge_import_path` | `None` | 导入 PoC 知识的路径；必须与 `poc_knowledge_project_id` 一起设置，且要求启用 `enable_poc_tell`。 |
| `poc_knowledge_project_id` | `None` | 上述 PoC 知识所属的项目 ID。 |

这里有两层重试配置：`scheduler_task_max_attempts` / `always_retry` 管 scheduler task 失败重试；`max_poc_attempts` / `enable_poc_adaptive_retry` 管 PoC Execute/Review 的业务尝试。一次业务尝试里的多次 shell 编译和 guest 运行，不会分别消耗 `max_poc_attempts`。

## `ScanEnvironmentInput`

`input_kind` 支持 `preset`、`generic`、`external`。本例使用 `external` bundle：

```python
ScanEnvironmentInput(
    input_kind="external",
    external_bundle_path="environment_bundle",
    external_slots_jsonl_path="slots/slots.jsonl",
    requested_count=1,
)
```

`requested_count` 是向环境申请的 slot 数量，最小为 1。对于 external 输入，以下来源只能选择一种：

- `external_bundle_path` 与 `external_slots_jsonl_path`：本例使用的 bundle + slot inventory。
- `description_text`：用文字描述外部环境。
- `external_environment_upload_id`：引用已经上传的外部环境。
- `external_runtime`：提供类型化 runtime；当前公开类型为可复用的单 Docker image。
- `poc_service`：连接客户管理的 PoC Service。

`preset` 输入必须设置 `preset_key`，可选 `variant_key`；`generic` 输入必须设置 `template_key`。与本例 external bundle 无关的字段无需配置。

## 本例 runner 的透传

[`sdk/run_poc_task.py`](sdk/run_poc_task.py) 的主要透传关系如下：

| runner 参数 | SDK 目标 |
|---|---|
| `--root-dir` | `BrainAFKPocEngine(root_dir)` |
| `--checkout` | `start_task(repo_path)` |
| 每个 `--report` | 一个 `PocReportInput`；runner 自动生成 `report-1`、`report-2` 等 ID |
| `--concurrency` | `start_task(concurrency)`，同时也用作 `ScanEnvironmentInput.requested_count` |
| `--bundle`、`--slots` | external `ScanEnvironmentInput` 的 bundle 与 slot inventory 路径 |
| `--llm-provider`、`--llm-url`、`--llm-key`、`--llm-model` | `LLMConfig` |
| `--llm-header NAME=VALUE` | `LLMConfig.headers`（可重复；`{env:VAR}` 从进程环境解析） |
| `--max-poc-attempts` | `PocEngineConfig.max_poc_attempts` |
| `--engine-task-id` | `start_task(engine_task_id)` |

runner 为保持示例简单，固定 `engine_type`、`created_by`、`scheduler_task_max_attempts=1` 和 `input_kind="external"`；它也把 `concurrency` 同时用作 `requested_count`。runner 没有命令行选项覆盖 `repo_branch`、`skill_path`、LLM token 上限、超时、adaptive retry 或其他 `PocEngineConfig` 字段。直接集成 SDK 的用户可在 Python 调用中设置这些参数。

需要特别区分默认值：SDK 的 `PocEngineConfig.max_poc_attempts` 默认是 `5`，而本例 runner 的 `--max-poc-attempts` 默认是 `1`。runner 显式传入这个值，因此通过 runner 启动时实际使用 `1`。

runner 的 `--poll-interval` 只控制本地轮询间隔，不是 SDK task 超时配置。runner 目前只开放 `opencode` 和 `xiaoo`；wheel 的 provider 类型还包括 `claude` 和 `codex`，但使用它们还需要相应 CLI 和运行环境配置。

## 查看 Agent 对话进度

runner 启动后会打印一条 `inspect:` 命令。也可以手动运行：

```bash
python3 scripts/inspect-poc-progress.py --root-dir /tmp/brainafk-poc-task --watch
```

脚本会从正在运行的 `opencode run` 进程或 `brainafk-poc-tools-*` 临时目录定位 OpenCode
`opencode.db`，显示 session token、reasoning/text/tool 事件和 step 状态。任务结束后临时 DB 会被
清理，脚本会自动回退到 `agent_logs/<phase>/*.jsonl`；需要保留原始 DB 时使用
`--snapshot /tmp/poc-opencode.db`，之后通过 `--db` 查看快照。
