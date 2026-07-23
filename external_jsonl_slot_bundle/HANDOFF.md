# 外部 JSONL Slot Bundle 内网适配 Handoff

本文面向内网适配者，说明如何把已经在本机验证过的多远端 / 多 container PoC
环境接入 BrainAFK 的 `external_jsonl_slot_bundle` preset。

## 适配目标

这个 preset 的设计前提是：

- BrainAFK 不理解你的多 SSH、多 container 拓扑。
- BrainAFK 只负责从 `slots.jsonl` 中 lease 一个当前可用 slot。
- PoC / repair agent 只看到当前 slot 的 `$BRAINAFK_ENV_SLOT_JSON`，不会看到完整
  slot pool。
- 你的外部 bundle 负责说明如何使用这个 slot 完成构建、运行、reset、cleanup 和取证。

因此不要把它改成 `ssh_service`，也不要把多远端状态伪装成可复制 runtime。它仍然是
`local_dir` 控制面：BrainAFK 在本机调用/索引 bundle，bundle 内部脚本再按 slot json
操作远端环境。

## 需要修改的仓库内 placeholder

文件：`resources/environment_presets/external_jsonl_slot_bundle/preset.yaml`

内网只需要改这两项：

```yaml
external_bundle_path: "/absolute/path/to/your/brainafk-env-bundle"
external_slots_jsonl_path: "/absolute/path/to/your/brainafk-slots.jsonl"
```

要求：

- 必须是绝对路径。
- 该目录必须存在。
- 目录下必须有 `bundle.yaml`。
- `external_slots_jsonl_path` 必须是一个存在且非空的 `slots.jsonl`。
- `slots.jsonl` 不放进 bundle 目录。

其它字段可以先不改。`exposure: hidden` 建议保留，等内网验证稳定后再决定是否公开到 UI。

## 最佳实践

- 只通过当前 session 的 `$BRAINAFK_ENV_SLOT_JSON` 读取 lease 结果，不要去读全量
  `slots.jsonl`。
- 只使用当前 slot 里声明的 build/run/reference 信息，不要跨 slot 复用资源。
- bundle 内部文档、skill 目录和脚本都尽量使用相对路径，所有相对路径都以
  `$BRAINAFK_ENV_BUNDLE_ROOT` 为基准。
- agent 写出的日志、证据和派生文件统一放到 `$BRAINAFK_ARTIFACT_ROOT`。
- `ENVIRONMENT_GUIDE.md` 只承担当前环境的操作入口，不承担 BrainAFK 框架解释。

## 外部 bundle 推荐目录

示例：

```text
/absolute/path/to/your/brainafk-env-bundle/
  bundle.yaml
  docs/
    ENVIRONMENT_GUIDE.md
  handbooks/
    build-target/
      SKILL.md
      scripts/
      references/
    run-target/
      SKILL.md
      scripts/
      references/
    reset-env/
      SKILL.md
      scripts/
      references/
    collect-evidence/
      SKILL.md
      scripts/
      references/
  scripts/
    check-env.sh
    cleanup-bundle.sh
```

这些文件保留在内网 bundle 里，不需要复制进 BrainAFK 仓库。

仓库内保留了一个面向后续 v2 raw schema 的 SSH 服务环境参考 bundle：

```text
resources/external_environment_bundles/examples/ssh_service/
```

这个 example 用 `agent` / `framework` / `operator` 三个责任区分说明未来契约方向。
当前 builder 仍以本文下面的 v1 schema 为准，直到代码显式支持 v2。

## bundle.yaml schema

当前 builder 支持如下最小 schema：

```yaml
schema_version: brainafk.external_environment_bundle.v1
name: hm-multi-container
display_name: HM 多容器远程环境

documents:
  guide:
    - docs/ENVIRONMENT_GUIDE.md

skills:
  - handbooks/build-target
  - handbooks/run-target
  - handbooks/reset-env
  - handbooks/collect-evidence

helpers:
  check: scripts/check-env.sh
  cleanup: scripts/cleanup-bundle.sh
```

规则：

- `documents` / `skills` / `helpers` 建议都写成相对路径；builder 会以 bundle 根目录为
  基准解析。只有跨目录或特殊场景才用绝对路径。
- `documents` 描述环境交互材料，不按 `poc` / `repair` 分组。
- `skills` 是环境 skill 包入口。每个条目可以是 skill 目录，也可以是该目录下的
  `SKILL.md`；builder 会校验入口存在。
- skill 包内部的 `scripts/`、`references/` 由该 skill 自己维护，不需要提升到 bundle
  一级。
- `helpers` 是 agent / operator 可按 guide 调用的脚本索引；当前 v1 builder 只校验路径
  存在，不会自动执行。
- 当前 v1 不会自动跑 `check` / `reset` / `cleanup`。后续 v2 raw schema 会用
  `framework.hooks.cleanup_on_release` 这类显式 hook 表达 BrainAFK 可自动执行的
  生命周期脚本。
- `documents.guide` 是必需的 agent 可读入口；也可以把 `ENVIRONMENT_GUIDE.md` 放在
  bundle 根目录作为约定入口。
- BrainAFK 会把这份 guide 原样写入每个 session 的 `$BRAINAFK_ENV_GUIDE`，不会再根据
  `documents` / `skills` / `helpers` 自动拼接一份说明。
- `documents.poc` / `documents.repair` 不再作为推荐输入；新配置只写统一环境文档索引。

## 脚本规范

- `check` 脚本只做环境可用性检查和路径校验，不做破坏性修改。
- `cleanup` 脚本必须幂等，允许重复执行，且只清理当前 lease 对应的 slot 资源。
- 任何 helper 脚本都应默认使用 `set -euo pipefail`。
- helper 脚本应优先读取 `$BRAINAFK_ENV_SLOT_JSON`、`$BRAINAFK_ENV_BUNDLE_ROOT` 和
  `$BRAINAFK_ARTIFACT_ROOT`，不要依赖手工拼接的绝对路径。
- 除非脚本本身就是 bundle/framework 级入口，否则不要在脚本里读取全量 slot pool。
- 脚本成功与否只看退出码：`0` 表示成功，非 `0` 表示失败；`stdout/stderr` 只用于
  输出诊断信息。
- `check` 失败时应如实返回非 `0`，供 agent 或人工判断环境不可用。
- 当前 v1 不会因为 helper 失败自动 block 单个 slot；后续若接入
  `framework.hooks.cleanup_on_release`，非 `0` 返回应使当前 slot 被标记为 blocked。

示例：

```bash
#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:?missing BRAINAFK_ENV_SLOT_JSON}"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:?missing BRAINAFK_ENV_BUNDLE_ROOT}"

slot_id="$(jq -r '.slot_id // .payload.slot_id' "$slot_json")"
build_repo="$(jq -r '.build.repo // .payload.build.repo // empty' "$slot_json")"
run_service_port="$(jq -r '.run.service_port // .payload.run.service_port // empty' "$slot_json")"

test -n "$slot_id"
test -d "$bundle_root"
test -n "$build_repo"
test -n "$run_service_port"
printf 'slot=%s build_repo=%s run_port=%s\n' "$slot_id" "$build_repo" "$run_service_port"
```

```bash
#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:?missing BRAINAFK_ENV_SLOT_JSON}"
artifact_root="${BRAINAFK_ARTIFACT_ROOT:?missing BRAINAFK_ARTIFACT_ROOT}"
slot_id="$(jq -r '.slot_id // .payload.slot_id' "$slot_json")"

mkdir -p "$artifact_root"
rm -f "$artifact_root/leftover.pid" "$artifact_root/leftover.sock"
printf 'cleaned slot %s\n' "$slot_id" > "$artifact_root/cleanup.log"
```

说明：

- `check` 只验证“当前 slot 是否可用、关键路径是否存在、必要命令是否能解析”。
- `cleanup` 只做“把当前 slot 恢复到可复用状态”，不要求它去处理全量 slot pool。
- 如果清理对象已经不存在，`cleanup` 可以把这种情况当成成功，但不能静默跳过真正的脏状态。
- `slots.jsonl` 由 `external_slots_jsonl_path` 单独提供，和 bundle 目录解耦。

## slots.jsonl schema

每一行是一个完整、互不冲突、可并发使用的远程组合。v1 只强制要求：

- 每行是 JSON object。
- 必须有唯一非空 `slot_id`。

其它字段原样透传到当前 session 的 `$BRAINAFK_ENV_SLOT_JSON`。

示例：

```jsonl
{"slot_id":"hm-a","build":{"ssh":"builder-a","container":"build-a","repo":"/work/src"},"run":{"ssh":"runner-a","container":"run-a","service_port":18080},"reference_repo":{"path":"/work/ref/linux"}}
{"slot_id":"hm-b","build":{"ssh":"builder-b","container":"build-b","repo":"/work/src"},"run":{"ssh":"runner-b","container":"run-b","service_port":18080},"reference_repo":{"path":"/work/ref/linux"}}
```

建议字段：

- `build`：构建机 / 构建 container / 源码路径 / 编译命令入口。
- `run`：运行机 / 运行 container / 服务启动入口 / 日志路径 / 端口。
- `reference_repo`：给 agent 参考 PoC 写法或目标上下文的只读代码库。
- `credentials_ref`：凭据引用名，不建议直接写明文密码。
- `notes`：该 slot 的特殊限制。

不要在 guide 中要求 agent 读取完整 `slots.jsonl`。agent 只能使用当前 lease 的
`$BRAINAFK_ENV_SLOT_JSON`。

## Agent 可见入口

PoC / repair agent 主要看到这些环境变量：

- `$BRAINAFK_ENV_GUIDE`：本次 session 生成的环境指南。
- `$BRAINAFK_ENV_SLOT_JSON`：当前 lease 的动态 slot 参数。
- `$BRAINAFK_ARTIFACT_ROOT`：证据、日志、生成 PoC 文件输出目录。
- `$BRAINAFK_ENV_BUNDLE_ROOT`：外部 bundle 根目录。

`environment.json` 仍会生成，但它是 BrainAFK framework/debug metadata，不应作为
agent 默认工作流入口。

## 外部脚本约定

helper scripts 建议直接读取环境变量，不要求 agent 手工传长参数：

```bash
#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:?missing BRAINAFK_ENV_SLOT_JSON}"
artifact_root="${BRAINAFK_ARTIFACT_ROOT:?missing BRAINAFK_ARTIFACT_ROOT}"

slot_id="$(jq -r '.payload.slot_id // .slot_id' "$slot_json")"
build_ssh="$(jq -r '.payload.build.ssh' "$slot_json")"
run_ssh="$(jq -r '.payload.run.ssh' "$slot_json")"

mkdir -p "$artifact_root"
echo "slot=$slot_id build=$build_ssh run=$run_ssh" > "$artifact_root/env-summary.txt"
```

注意：

- `$BRAINAFK_ENV_SLOT_JSON` 是本机路径。远端 shell 不会自动看到这个路径。
- 如果脚本需要远端执行命令，应在本机解析 slot json，再把必要参数传给远端命令。
- 脚本输出应写入 `$BRAINAFK_ARTIFACT_ROOT`，便于 PoC/repair 证据收集。

## ENVIRONMENT_GUIDE.md 应写什么

bundle 里的主 guide 应该写给 agent，而不是写给 BrainAFK 框架。

推荐内容：

- 当前环境的目标和边界。
- 必须先读取 `$BRAINAFK_ENV_SLOT_JSON`。
- slot json 中关键字段的含义。
- 环境 skill 入口：应先读哪些 `SKILL.md`，再如何按相对路径访问该 skill 的
  `scripts/` 和 `references/`。
- bundle/framework 级 helper scripts 的用途和调用顺序。
- 成功判据、失败/blocked 判据、证据输出要求。
- 禁止事项：不要读取完整 slot pool，不要切换 slot，不要在 host 上绕过环境验证。

不推荐写：

- BrainAFK 内部 DB / lease / runtime contract 解释。
- 其它 slot 的地址或凭据。
- 大段和当前环境无关的通用安全分析方法。

## 当前 v1 限制

- 不自动执行 per-slot `check/reset`。
- 不会因为 helper 失败自动 block 单个 slot。
- 不提供 UI 中的 slot payload 展示。
- 不复制外部 bundle 内容进 BrainAFK artifact，只索引路径并生成当前 session guide。
- 如果 `slots.jsonl` 删除了某个 slot，BrainAFK 会把旧的 available slot 标记为 blocked；
  已经 leased 的旧 slot 不会被强行打断。

## 快速自检

配置好 `external_bundle_path` 后，先确认：

```bash
python - <<'PY'
import json
from pathlib import Path
import yaml

preset = yaml.safe_load(Path("resources/environment_presets/external_jsonl_slot_bundle/preset.yaml").read_text())
root = Path(preset["external_bundle_path"]).expanduser()
assert root.is_absolute() and root.is_dir(), root
slots = Path(preset["external_slots_jsonl_path"]).expanduser()
assert slots.is_absolute() and slots.is_file(), slots
seen = set()
for line in slots.read_text().splitlines():
    if not line.strip():
        continue
    obj = json.loads(line)
    slot_id = obj.get("slot_id")
    assert slot_id and slot_id not in seen, slot_id
    seen.add(slot_id)
print(f"ok: {root}, slots={len(seen)}")
PY
```

然后用一个小扫描验证生成的 agent prompt / `ENVIRONMENT_GUIDE.md` / `slot.json`：

- prompt 里应该只引导读取 `$BRAINAFK_ENV_GUIDE` 和 `$BRAINAFK_ENV_SLOT_JSON`。
- `slot.json.payload` 应该只包含当前 lease 的一个 slot。
- `$BRAINAFK_ENV_GUIDE` 内容应该等于 bundle 提供的 guide；环境文档、skill 入口和
  bundle helper scripts 应由这份 guide 自己说明。
