---
name: env-to-zhongjing-poc
description: 把一个已有的手工调试或验证环境转换成 Zhongjing/BrainAFK external PoC 所需的两个独立交付产物：environment_bundle（可打包为 bundle.zip）和 slots.jsonl。适用于把现有环境接入平台 Web 上传或 Python SDK（BrainAFKPocEngine）；不适用于直接执行 PoC 或修改漏洞代码。
---

# 从现有环境转换成 Zhongjing Bundle + Slots

本 skill **只是一个转换器**：不重写用户的调试/验证逻辑，也不替平台执行 PoC，而是把现有环境的连接方式、操作说明和生命周期脚本，转换成 Zhongjing/BrainAFK external 契约要求的**两个独立产物**。

> **核心前提（远程可达优先）**：Zhongjing 平台部署在独立的远程服务器上，远程 Agent 只能通过网络访问你提供的槽位。因此，**除仅用于本机 `BrainAFKPocEngine` 单机调试的场景外，所有交付给 Zhongjing 的槽位都必须做到“远程可访问 + 环境隔离”**（推荐：**每槽独立容器 / VM + SSH**，或独立远端测试机/开发板）。不要直接把开发者本机裸目录（如 `/tmp/...`、`/home/...`）当作生产 slot 交付给远程 Zhongjing。

## 两个独立交付产物

转换完成后，必须产出**彼此独立**的两样东西（不要把 `slots.jsonl` 塞进 `bundle` 里，也不要把本 skill 目录打包进去）：

1. **`environment_bundle/`**（目录；用于 Web 上传时打包为 **`bundle.zip`**）
   ```text
   environment_bundle/
   ├── bundle.yaml                  # 声明 guide 与 framework.hooks（唯一，禁止多份）
   ├── docs/ENVIRONMENT_GUIDE.md    # agent 进入任务后必读的环境说明
   ├── handbooks/<action>/SKILL.md  # 可选：按动作拆分的操作手册与脚本
   └── scripts/
       ├── healthcheck-on-lease.sh  # 上传/预检必需：验证单槽可用性（+x + shebang）
       ├── activate-on-lease.sh     # 可选：租用前激活/启动服务
       └── cleanup-slot.sh          # 可选但强烈建议：幂等清理/重置单槽
   ```
2. **`slots.jsonl`**（独立的 JSONL 文件，每行一个隔离槽位，至少包含唯一 `slot_id`）

### 两种交付用法

| 交付方式 | 传入形态 | 健康检查如何触发 |
|---|---|---|
| **Web / HTTP 上传** | 分别上传 `bundle.zip` 与 `slots.jsonl` | 上传时后端自动并发检查全池槽位（每槽 60s 超时，**不经过** cleanup/activate）；全部通过才可发起扫描 |
| **Python SDK**（`BrainAFKPocEngine`） | 直接传宿主机本地绝对路径 `external_bundle_path` + `external_slots_jsonl_path`（或先 Web 上传再传 `external_environment_upload_id`） | 不走 Web 上传；在任务领取槽位时由调度器按 `cleanup_on_release` → `activate_on_lease` → `healthcheck_on_lease` 顺序预检（见 [references/contract.md](references/contract.md)） |

## 转换工作流

### 1. 盘点现有环境、远程入口与并发边界

记录现有手工验证的最小闭环：入口方式（**远程 SSH + 容器 / VM / 开发板**；仅单机 SDK 调试才用本地隔离目录）、构建/运行命令、成功信号、产物路径、以及**真实可并发的隔离单元数量**。

- **如果用户当前只在开发机本地手工跑通**：不要直接把本机目录硬转成 `work_dir` 完事——先将其封装为远程可达的隔离单元（推荐每槽一个独立容器或 VM，仅暴露 SSH 端口；在 `ENVIRONMENT_GUIDE.md` 中只描述标准 SSH/构建运行入口，**不要让 Agent 感知宿主机 Docker**）。
- **网络可达性**：`ssh.host` / `port` 必须填写 **Zhongjing 远程服务器可直接访问到的 IP/域名与端口**（除非目标容器明确与 Zhongjing 部署在同一台宿主机上，否则不要写 `127.0.0.1`）。
- **必须预置 Zhongjing PoC Worker 公钥**：无论是 Docker 容器还是 VM，都必须把 Zhongjing PoC Worker 默认公钥（`brainafk-sdk-worker-default`）写入目标登录用户的 `~/.ssh/authorized_keys`（目录权限 `700`，文件权限 `600`）：
  ```text
  ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDJfR0Dnc6OVReBzeFmFFzjzb7mlccXBI8cwT5gyCNar brainafk-sdk-worker-default
  ```
- 每个真实隔离单元对应 `slots.jsonl` 的一行；不确定并发能力时先只写 1 个槽位。
- 不要为了凑数写多个共享同一内核状态或同一可写目录的槽位。隔离方案选型见 [references/isolation-patterns.md](references/isolation-patterns.md)。

### 2. 设计 `slots.jsonl`（默认包含远程 SSH 字段，不要自造平台占位符）

- 平台仅强制校验：**每行是 JSON 对象、`slot_id` 非空且不重复**（文件 ≤ 10 MiB、≤ 1000 行）。
- 面向远程 Zhongjing 平台时，每行应包含 `transport: {"kind": "ssh"}` 与 `ssh` 连接信息（`host`、`port`、`user`、`identity_file`、`known_hosts_file`）。
- **平台不会展开 `slots.jsonl` 里的 `${...}` 环境变量**，而是原样投影为单行 `$BRAINAFK_ENV_SLOT_JSON`（权限 `0600`）。需要引用 bundle 内文件（如 SSH 私钥）时，请在 `slots.jsonl` 中写**相对于 bundle 根目录的相对路径**（如 `"ssh/id_ed25519"`），并在脚本中用 `"$BRAINAFK_ENV_BUNDLE_ROOT/<relpath>"` 解析；**不要使用不存在的 `${POCENV_ENV_BUNDLE_ROOT}`**。
- 槽位结构模板见 [assets/slots-row.json](assets/slots-row.json)。

### 3. 编写 `bundle.yaml` 与 `framework.hooks`

- 在 `bundle.yaml` 中声明 `documents.guide` 和 `framework.hooks`（模板见 [assets/bundle.yaml](assets/bundle.yaml)）。
- **Web 上传强制要求声明 `framework.hooks.healthcheck_on_lease`**，否则上传状态直接失败；SDK 预检同样依赖它做权威健康判定。
- 三个 hook 的编写规范（**核心原则：宽松 `healthcheck`，强力自愈 `cleanup` + `activate`，避免误报“所有 external slots 均不可用”**）：
  - 必须有 shebang（如 `#!/usr/bin/env bash`）和可执行权限（`chmod +x`），平台直接执行文件本身，工作目录（`cwd`）为 hook 所在目录。
  - **`cleanup_on_release`（救活 + 幂等清理）**：调度器在每次领取槽位前先执行它（best-effort）。务必按 `slot_id` / `work_dir` 精确杀掉本槽残留进程（如遗留的 PoC、QEMU、服务进程，严禁无条件宽匹配 `pkill` 误杀其他槽）、清理锁文件与临时产物、并从只读基线重建干净 `work_dir`；单步非致命清理失败用 `|| true` 兜底继续执行后续恢复，确保幂等返回 0。
  - **`activate_on_lease`（兜底自愈 + 启动就绪）**：在 `cleanup` 之后、`healthcheck` 之前运行。负责检查并**自动补齐**缺失的 `work_dir` 子目录/基线文件、清理陈旧锁、拉起容器或常驻服务，确保环境处于可运行状态。
  - **`healthcheck_on_lease`（尽量宽松，只查硬条件）**：**只能依赖上传检查阶段注入的 4 个环境变量**：`BRAINAFK_ENV_SLOT_JSON`、`BRAINAFK_ENV_BUNDLE_ROOT`、`BRAINAFK_ENV_GUIDE`、`BRAINAFK_ARTIFACT_ROOT`；必须在 **60 秒**内结束、只读探测。**只检查不可自愈的硬前置条件**（`slot_id` 合法、SSH/网络可达、核心工具链与只读基线存在）；**不要**因为存在残留临时文件/日志、或可通过 `cleanup`/`activate` 自动补齐的可写目录状态而报错退出，避免全池被判不可用。

### 4. 编写 `ENVIRONMENT_GUIDE.md` 与 `handbooks/`

- `docs/ENVIRONMENT_GUIDE.md` 是 agent 进场必读指南，模板见 [assets/environment-guide.md](assets/environment-guide.md)。如果使用了 `handbooks/`，**必须在 guide 中明确写出每个 handbook 的相对路径**（例如 `handbooks/compile-poc/SKILL.md`），否则平台物化出的受限 skill wrapper 不会被使用。
- `handbooks/<action>/SKILL.md`（模板见 [assets/handbook-skill.md](assets/handbook-skill.md)）必须严格遵守平台物化规则（详见 [references/contract.md](references/contract.md)）：
  - 不允许 symlink 目录；
  - frontmatter 仅允许 `name`、`description`、`license`、`allowed-tools`、`metadata`；
  - `description` 不能含 `<` 或 `>`，且不能以 `[TODO:` 开头；平台会拼接限制说明，拼接后总长不能超过 1024 字符（**建议控制在 500 字符以内**），超长会被**静默跳过**。
- 需要跨 task 保留的证据、编译日志等，必须写入 `$BRAINAFK_ARTIFACT_ROOT`；槽位工作目录在下一次领取时可能被 `cleanup` 重建。

### 5. 校验、模拟运行并导出独立产物

转换完成后，使用本 skill 自带的校验与打包脚本（不要手动裸压缩）：

```bash
# 1. 校验 bundle + slots.jsonl 是否符合 BrainAFK 真实契约（含 hooks、handbooks、ZIP 规则）
python3 scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl

# 2. 用最小环境变量模拟平台调用 healthcheck_on_lease（逐槽验证）
python3 scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl \
  --run-healthcheck

# 3. 如需走 Web 上传，导出独立的 environment_bundle.zip（自动校验无 symlink、唯一 bundle.yaml 等）
python3 scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl \
  --export-zip /path/to/output/environment_bundle.zip
```

## 参考资料

- 最小可用示例（4 个文件直接跑通）：[references/minimal-example.md](references/minimal-example.md) 与 [assets/minimal-example/](assets/minimal-example/)
- 平台真实契约、Hook 生命周期与 SDK/Web 调用差异：[references/contract.md](references/contract.md)
- 隔离架构选型：[references/isolation-patterns.md](references/isolation-patterns.md)
- 完整端到端示例（AArch64 QEMU + KASAN 驱动）：[references/linux-ioctl-example.md](references/linux-ioctl-example.md)
