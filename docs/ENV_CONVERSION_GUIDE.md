# 如何制作和转化 BrainAFK PoC 环境（Bundle + Slots 指南）

本文面向需要把**现有手工调试/验证环境**接入 BrainAFK Standalone PoC SDK（`BrainAFKPocEngine`）或平台 Web 上传的开发者，说明如何从零构建或从已有环境转化为标准的 `environment_bundle/` + `slots.jsonl`。

仓库内同时维护了配套的 Agent Skills（位于 [`skills/`](../skills/)），可直接交由 AI 编程助手辅助完成环境转化与校验。

> **重要前提（远程 Zhongjing 架构要求）**：Zhongjing 平台部署在独立的远程服务器上，远程 Agent 需要通过网络访问你搭建好的执行环境。因此，**真实接入 Zhongjing 时，槽位必须做成“远程 SSH 可达 + 容器/VM 隔离”**（推荐每槽一个独立容器或 VM，仅暴露 SSH 端口，`slots.jsonl` 填写 Zhongjing 可达的 `ssh.host` / `port` 与相对路径私钥）。仓库内 `examples/` 默认使用本机目录 slot，仅用于单机跑通 SDK 契约与构建流程演示；上平台部署时请务必按 [隔离方式选型](../skills/env-to-zhongjing-poc/references/isolation-patterns.md) 封装为远程 SSH 槽位。

---

## 一、先选参考示例：从简到繁

本仓库提供两个从简到繁的完整可运行示例：

| 示例 | 隔离形态 | 适用场景 | 核心能力 |
|---|---|---|---|
| [`examples/civetweb-shared-lib/`](../examples/civetweb-shared-lib/README.md) | 本机多目录 slot（无 Docker / QEMU） | **入门首选（OSS-Fuzz 真实项目）**：CivetWeb v1.16 `.so` 库、WebSocket 堆溢出 | ASan 检测、支持对 `src/civetweb.c` **源码插桩重编**（`compile-lib`）、`compile-poc`、`run-poc`、`debug-poc` |
| [`examples/openeuler-urma-umdk-qemu/`](../examples/openeuler-urma-umdk-qemu/README.md) | 本地多槽 ARM64 KASAN QEMU（共享同一套 `slots.jsonl`，支持双 Bundle 视角） | **进阶混合场景**：openEuler OLK-6.6 URMA 内核 + UMDK 用户态/`ums.ko` | KASAN 内核诊断、静态 ARM64 PoC、基于 `olk_urma_kmod_sdk` 重编插桩 `.ko`、`urma-kernel` 与 `umdk-overlay` 双视角 Bundle |

> 建议首次接触时，先阅读 [从一份产品源码到可并发的 PoC 与修复环境](PRODUCT_TO_RUNTIME_STORY.md)（内附实操录屏 [env-to-poc.mp4](assets/env-to-poc.mp4)），再跑通 `examples/civetweb-shared-lib/` 的 `./scripts/setup-slots.sh`、`./scripts/validate-example.sh` 和 `./scripts/smoke-test.sh`，理解 `bundle + slots.jsonl` 契约后再对照自身环境改造。

---

## 二、核心概念：两个独立交付产物

BrainAFK external 环境只要求**两个彼此独立**的交付物（不要把 `slots.jsonl` 放进 `environment_bundle/`）：

1. **`environment_bundle/`**（目录；Web 上传时打包为 `bundle.zip`）
   ```text
   environment_bundle/
   ├── bundle.yaml                  # 声明 guide 路径与 framework.hooks（唯一，禁止多份）
   ├── docs/ENVIRONMENT_GUIDE.md    # Agent 进入任务后必读的环境总说明
   ├── handbooks/<action>/          # 可选：按动作拆分的操作手册与脚本
   │   ├── SKILL.md
   │   └── scripts/...
   └── scripts/
       ├── healthcheck-on-lease.sh  # 必需：验证单槽可用性（+x + shebang）
       ├── activate-on-lease.sh     # 可选：租用前激活/启动服务
       └── cleanup-slot.sh          # 强烈建议：幂等清理并恢复单槽基线
   ```
2. **`slots.jsonl`**（独立的 JSONL 文件，每行代表一个独立隔离槽位，至少包含唯一 `slot_id`）

---

## 三、五步把现有环境转化为 Bundle + Slots

### 第 1 步：盘点最小闭环、远程入口与并发隔离边界

先记录手工验证时实际执行的最小步骤：
- **远程入口与隔离形态**：**生产接入 Zhongjing 默认要求远程 SSH + 容器 / 独立 VM / 物理开发板**（确保远程服务器上的 Agent 可直接 SSH 接入）；仅在本机用 `BrainAFKPocEngine` 调试时才使用本机隔离目录。
- **预置 Zhongjing Worker 公钥**：无论目标槽位是容器还是 VM，都必须将 Zhongjing PoC Worker 默认公钥（`brainafk-sdk-worker-default`）写入对应登录用户的 `~/.ssh/authorized_keys`（`chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys`）：
  ```text
  ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDJfR0Dnc6OVReBzeFmFFzjzb7mlccXBI8cwT5gyCNar brainafk-sdk-worker-default
  ```
- **构建/插桩方式**：需要编译 PoC，还是也需要重编目标二进制 / `.so` / `.ko` 以支持插桩？
- **成功信号**：日志里出现什么才算触发漏洞（如 `ERROR: AddressSanitizer:`、`BUG: KASAN:`、特定返回码）？
- **真实并发上限**：有多少个**彼此不共享可写目录、不共享内核状态、不抢占同一端口**的独立执行单元？
  - 有 N 个真正隔离的单元，就在 `slots.jsonl` 写 N 行；
  - 不确定时先只写 1 行，避免多任务并发踩脏状态。

### 第 2 步：设计 `slots.jsonl`

- 平台仅强制校验：**每行是合法 JSON 对象、存在非空且不重复的 `slot_id`**（单个文件 ≤ 10 MiB、≤ 1000 行）。
- 面向远程 Zhongjing 部署时，每行应包含 `"transport": {"kind": "ssh"}` 与 `"ssh": {"host": ..., "port": ..., "user": ..., "identity_file": "ssh/id_ed25519", "known_hosts_file": "ssh/known_hosts"}`，且 `host` 必须为 Zhongjing 服务器网络可达的地址（其余字段如 `work_dir`、`shared_dir` 由你的 hook 与 handbook 脚本自定义读取）。
- **重要避坑**：平台**不会展开 `slots.jsonl` 里的 `${...}` 环境变量**。如果脚本需要引用 bundle 内文件（如 SSH 私钥 `ssh/id_ed25519`），请在 `slots.jsonl` 中写相对于 bundle 根目录的相对路径，然后在脚本中用 `"$BRAINAFK_ENV_BUNDLE_ROOT/<相对路径>"` 拼接。

### 第 3 步：编写 `bundle.yaml` 与 3 个生命周期 Hook

在 `bundle.yaml` 中声明：

```yaml
schema_version: brainafk.external_environment_bundle.v2
name: my-target-env
display_name: My Target Environment

documents:
  guide:
    - docs/ENVIRONMENT_GUIDE.md

framework:
  hooks:
    activate_on_lease: scripts/activate-on-lease.sh
    healthcheck_on_lease: scripts/healthcheck-on-lease.sh
    cleanup_on_release: scripts/cleanup-slot.sh
```

编写 Hook 必须遵守的契约（**统一口径：宽松 `healthcheck`，强力自愈 `cleanup` + `activate`**）：
- **必须有 shebang（如 `#!/usr/bin/env bash`）和可执行权限（`chmod +x`）**。
- **`cleanup-slot.sh` 负责强力救活与幂等重置**：每次任务领取槽位前由调度器优先执行。按当前 `slot_id` / `work_dir` 精确杀掉本槽残留进程（严禁无条件宽匹配 `pkill` 误杀其他槽）、删除残留锁文件/临时文件、从只读基线重建干净 `work_dir`（单步非致命清理用 `|| true` 兜底，保证幂等返回 0）。
- **`activate-on-lease.sh` 负责兜底自愈与启动**：在 `cleanup` 之后、`healthcheck` 之前运行；若 `work_dir` 缺失基线副本/子目录则自动补齐，若需容器/常驻服务则拉起就绪。
- **`healthcheck-on-lease.sh` 尽量宽松（只查硬条件），避免误报“所有 external slots 均不可用”**：
  - 只能依赖 4 个环境变量：`BRAINAFK_ENV_SLOT_JSON`、`BRAINAFK_ENV_BUNDLE_ROOT`、`BRAINAFK_ENV_GUIDE`、`BRAINAFK_ARTIFACT_ROOT`，必须在 **60 秒**内结束、只读探测；
  - 只校验真正不可自愈的硬前置条件（`slot_id` 合法、SSH/网络可达、核心工具链与只读基线存在）；**不要**因为历史临时文件、或可由 `cleanup`/`activate` 补齐的可写目录状态而报错退出。

### 第 4 步：编写 `ENVIRONMENT_GUIDE.md` 与 `handbooks/`

- **`docs/ENVIRONMENT_GUIDE.md`** 是 Agent 进场后读的第一份文件，需要写清：
  1. 目标是什么、如何构建/插桩、如何运行、成功信号是什么；
  2. 每个 `handbooks/<action>/SKILL.md` 的**显式相对路径**（如果不写，平台物化出的受限 skill wrapper 不会被 Agent 使用）；
  3. 明确告知产物应保存到 `$BRAINAFK_ARTIFACT_ROOT`（slot 内工作目录在下一次租约前会被 `cleanup` 重建）。
- **`handbooks/<action>/SKILL.md`** 规范：
  - 不能使用 symlink 目录；
  - YAML frontmatter 只允许 `name`、`description`、`license`、`allowed-tools`、`metadata`；
  - `description` 不能包含 `<` 或 `>`，不能以 `[TODO:` 开头，建议控制在 **500 字符以内**（平台拼接限制说明后总长不得超过 1024 字符，超长会被静默跳过）。
- **如果需要支持 Agent 对目标代码插桩**：
  - 在每个 slot 的 `work_dir` 下维护一份可写源码副本（如 `work_dir/src/`），并提供单独的构建 handbook（参考 `civetweb-shared-lib/environment_bundle/handbooks/compile-lib/` 或 `openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/compile-module/`）；
  - 每次 `cleanup_on_release` 时从只读恢复基线重建 `work_dir/src/` 与目标产物，保证不会污染仓库 checkout 和其他 slot。

### 第 5 步：校验、模拟健康检查并端到端运行

使用仓库自带的校验脚本（来自 [`skills/env-to-zhongjing-poc/`](../skills/env-to-zhongjing-poc/SKILL.md)）：

```bash
# 1. 校验 bundle 结构、hooks、handbooks 与 slots.jsonl
python3 skills/env-to-zhongjing-poc/scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl

# 2. 用最小环境变量模拟平台逐槽调用 healthcheck_on_lease
python3 skills/env-to-zhongjing-poc/scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl \
  --run-healthcheck

# 3. 若用于 Web 上传，导出独立 ZIP（自动检查 symlink 与唯一 bundle.yaml）
python3 skills/env-to-zhongjing-poc/scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl \
  --export-zip /tmp/environment_bundle.zip
```

校验通过后，即可用仓库根目录的 `./scripts/run-poc-task.sh`（或直接在 Python 中调用 `BrainAFKPocEngine`）发起 Standalone PoC 任务。

---

## 四、使用仓库内的 Skills 辅助转化

本仓库 [`skills/`](../skills/) 目录直接维护了以下 3 个技能：

- [`skills/env-to-zhongjing-poc/`](../skills/env-to-zhongjing-poc/SKILL.md)：把已有调试/验证环境转换成 BrainAFK external `environment_bundle` + `slots.jsonl`，附带完整模板与 `validate_deliverables.py`。
- [`skills/env-to-whitebox-poc/`](../skills/env-to-whitebox-poc/SKILL.md)：把验证环境整理为融合引擎白盒 PoC 表单与分级隔离工作区。
- [`skills/zhongjing-versus-whitebox/`](../skills/zhongjing-versus-whitebox/SKILL.md)：在白盒 PoC 表单与 Zhongjing `bundle + slots` 之间互相迁移。

---

## 五、格式参考与后续强化

- **字段与格式细则**：[`environment_bundle` 与 `bundle.yaml` 格式规范](BUNDLE_FORMAT_SPEC.md)
- **持续维护与增强**：[环境维护与能力增强指南](ENV_MAINTENANCE_AND_ENHANCEMENT.md)（沉淀领域状态机 Skill、增加插桩重编能力、加固坏槽自愈以及同底座拆出多视角 Bundle）
