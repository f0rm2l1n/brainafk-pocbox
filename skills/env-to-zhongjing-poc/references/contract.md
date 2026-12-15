# BrainAFK External Bundle / Slot 真实契约参考

本文档严格对齐 `brainafk-next` 源码中的真实校验与调度行为，说明 `bundle` 和 `slots.jsonl` 如何被加载、检查和执行。

## 两个独立交付产物

| 交付方式 | 产物 1（Bundle） | 产物 2（Slots） |
|---|---|---|
| **Web / HTTP 上传** (`POST /api/projects/{project_id}/environment-uploads`) | `bundle_zip`（`.zip`，≤ 100 MiB，解压 ≤ 500 MiB，成员 ≤ 10,000，禁止 symlink，有且仅有一个 `bundle.yaml`） | `slots_jsonl`（`.jsonl`，≤ 10 MiB，≤ 1000 行） |
| **Python SDK** (`BrainAFKPocEngine`) | `ScanEnvironmentInput.external_bundle_path`（宿主机本地绝对目录路径） | `ScanEnvironmentInput.external_slots_jsonl_path`（宿主机本地绝对文件路径） |

> 如果先通过 Web 上传拿到 `upload_id` 并健康检查通过，也可在 `ScanEnvironmentInput` 中传 `external_environment_upload_id`（与前两个本地路径互斥）。SDK 本身**不执行** Web 上传流程。

## `bundle.yaml` 契约

```yaml
schema_version: brainafk.external_environment_bundle.v2
name: my-environment
display_name: My Environment

documents:
  guide:
    - docs/ENVIRONMENT_GUIDE.md

framework:
  hooks:
    activate_on_lease: scripts/activate-on-lease.sh
    healthcheck_on_lease: scripts/healthcheck-on-lease.sh
    cleanup_on_release: scripts/cleanup-slot.sh
```

- `documents.guide`：字符串或字符串列表，相对 `bundle_root` 解析且禁止路径逃逸。为空时回退到根目录 `ENVIRONMENT_GUIDE.md`。
- `framework.hooks`：键为 hook 名，值为相对 `bundle_root` 的脚本路径（必须存在且禁止路径逃逸）：
  - `healthcheck_on_lease`：**Web 上传模式强制要求声明**，否则上传记录直接标记为 `failed`；SDK 预检时作为权威健康判定。
  - `activate_on_lease`：可选，在槽位认领预检阶段执行。
  - `cleanup_on_release`：可选，在槽位认领预检阶段执行（best-effort）。
- 导出扫描 bundle 时（`export_bundle.py`），平台按 `bundle.yaml` 中声明的 `documents`、`skills`、`helpers`、`framework`（如有）及 `handbooks/` 复制材料；上传 ZIP 则是完整解压（除 symlink 外）。

## `slots.jsonl` 契约

按行解析 UTF-8 JSONL（空行跳过），核心校验只有三条：

1. 每行必须是 JSON 对象；
2. `slot_id` 去除首尾空白后非空；
3. `slot_id` 在同一文件内不重复。

其余字段完全由 bundle 内的脚本自行解释。

**重要约束**：
- **平台不会展开 `${...}` 占位符**：`external_contract.py` 与 `environment_uploads.py` 会将每行 JSON 原样写入单槽 `environment-slot.json`（权限 `0600`）。**不要使用不存在的 `${POCENV_ENV_BUNDLE_ROOT}`**。引用 bundle 内资产（如 SSH key）时，建议在 JSON 里存相对路径（如 `"ssh/id_ed25519"`），由脚本拼上 `"$BRAINAFK_ENV_BUNDLE_ROOT/"`。
- **敏感字段自动脱敏**：键名命中 `password`、`passwd`、`token`、`secret`、`private_key`、`credential`、`key`、`api_key`、`apikey` 或以 `_*` 对应后缀结尾的字段，其值在健康检查摘要输出中会被自动替换为 `<redacted>`。仍严禁把真实密钥硬编码进 `bundle.yaml`、guide 或脚本。

## 环境变量注入边界（上传检查 vs 运行期）

不同阶段注入的环境变量不同，**不要在上传阶段依赖运行期变量**：

| 变量 | Web 上传健康检查 | 预检 Hook & Agent 运行期 | 含义 |
|---|---|---|---|
| `BRAINAFK_ENV_SLOT_JSON` | 有 | 有 | 本次检查/租用的单行 JSON 文件路径（权限 `0600`） |
| `BRAINAFK_ENV_BUNDLE_ROOT` | 有 | 有 | 解压/挂载后的 bundle 根目录 |
| `BRAINAFK_ENV_GUIDE` | 有 | 有 | 本次生成/加载的 guide 文件路径 |
| `BRAINAFK_ARTIFACT_ROOT` | 有 | 有 | 本次检查或 attempt 的临时/本地产物目录 |
| `BRAINAFK_ENV_BUNDLE_GUIDE` | 无 | 可选 | bundle 原始 guide 路径 |
| `BRAINAFK_RUNTIME_ROOT` | 无 | 可选 | 本地控制面 `deploy_runtime` 路径 |

## `healthcheck` 与 Hook 的真实调用时机

### 1. Web 上传健康检查链路（`ExternalEnvironmentUploadStore`）

1. 调用 `POST /api/projects/{project_id}/environment-uploads` 上传 `bundle_zip` 与 `slots_jsonl`（也可随后调用 `POST .../health-check` 重新触发）。
2. 后端检查 `framework.hooks.healthcheck_on_lease` 是否存在；存在则入队后台任务 `run_health_check()`。
3. 使用线程池（最多 `HEALTHCHECK_MAX_WORKERS = 4` 并发）逐槽调用 `run_runtime_hook(healthcheck_on_lease, timeout_seconds=60)`：
   - **直接运行 `healthcheck_on_lease`，不会先跑 `cleanup_on_release` 或 `activate_on_lease`**；
   - 超时时间固定为 **60 秒**；
   - 返回码 `0` 计为 `passed`，否则 `failed`（输出取 `stderr` 或 `stdout`，截断并脱敏）。
4. 只有当**所有**槽位都 `passed` 且 `materialized_digest` 未变化时，发起扫描时的 `require_ready()` 才会放行。

### 2. SDK / 扫描任务运行期链路（`preflight_external_inventory_runtime`）

1. 部署阶段（`materialize_external_contract`）在 `deploy_runtime/` 下生成 `environment_manifest.json`（小写）、`ENVIRONMENT_GUIDE.md` 和 `agent_skills/`，并将全部槽位写入环境资源池。
2. 任务领取一个空闲槽位（lease claim）后，调度器在 `preflight_external_inventory_runtime()` 中按顺序执行三个 hook（直接执行文件，cwd 为 hook 所在目录，继承宿主机 env + `BRAINAFK_ENV_*`）：
   - `cleanup_on_release`（best-effort：失败仅记入 `notes`，不阻断流程）
   - `activate_on_lease`（best-effort：失败仅记入 `notes`，不阻断流程）
   - `healthcheck_on_lease`（**权威判定**：返回非 0 或异常则将 `prep_status` 标为 `failed`、抛 `RuntimeError`，调度器释放租约并换槽重试；若所有可用槽位均失败，对应报告收束为 `blocked` 并报错“所有 external slots 均不可用”）
3. 任务释放槽位（external inventory 模式）时只将租约标记为 `not_needed` 并归还 `available`；真正的重置依赖**下一次领取前**的 `cleanup_on_release` + `activate_on_lease`。因此口径必须统一为：
   - **`cleanup_on_release` 尽量把槽位“救活”**：精确清理本槽残留进程（按 pidfile 或 `work_dir` 路径精确匹配）、清除残留锁/临时文件、从只读基线重建干净工作目录（用 `|| true` 防止单步清理阻塞后续恢复）；
   - **`activate_on_lease` 做兜底自愈与启动**：缺失工作目录/基线副本时自动补齐、需要服务/容器时拉起就绪；
   - **`healthcheck_on_lease` 尽量宽松**：只校验无法自愈的硬条件（`slot_id`、SSH/网络连通、关键工具/只读基线存在），**不要**对残留脏文件或可由 `cleanup`/`activate` 恢复的状态报错，以免把本可救活的槽位全判不可用。

## `handbooks/*/SKILL.md` 物化规则

只有 `handbooks/` 的**直接非符号链接子目录**且包含 `SKILL.md` 的才会被加载：

1. Frontmatter 必须是合法 YAML 映射，且键只能属于：`name`、`description`、`license`、`allowed-tools`、`metadata`；
2. `name` 非空、≤ 64 字符、匹配 `^[a-z0-9]+(?:-[a-z0-9]+)*$`；
3. `description` 非空、不能以 `[TODO:` 开头、**不能包含 `<` 或 `>`**；
4. 平台会在 `description` 后追加一段使用限制文本（含 `bundle_root` 路径与 guide 相对路径），**拼接后总长不能超过 1024 字符**（建议原始 `description` 控制在 **500 字符以内**）；
5. 任何一条不满足，该 handbook 会被**静默跳过**，不会报错；
6. 物化生成的 wrapper `brainafk-ext-<scan>-<name>-<hash>` 要求 agent 先读 `$BRAINAFK_ENV_GUIDE` 且 guide 明确引用该 `handbooks/<action>/SKILL.md`。
