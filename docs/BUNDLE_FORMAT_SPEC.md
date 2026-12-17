# `environment_bundle` 与 `bundle.yaml` 格式规范

本文是 `environment_bundle` 的结构与字段参考手册，集中说明 `bundle.yaml`、`handbooks/`、`docs/ENVIRONMENT_GUIDE.md` 和生命周期脚本的格式要求与平台加载规则。如何一步步维护和增强环境能力，请看 [环境维护与增强指南](ENV_MAINTENANCE_AND_ENHANCEMENT.md)。

---

## 1. 标准目录结构

一个完整的 `environment_bundle/` 目录通常包含以下内容（不能直接把 `slots.jsonl` 放进 bundle 里）：

```text
environment_bundle/
├── bundle.yaml                     # 必填且唯一：声明指南路径和生命周期钩子
├── docs/
│   └── ENVIRONMENT_GUIDE.md        # 必填：Agent 进场后必读的说明书
├── handbooks/                      # 可选：按能力拆分的操作技能目录
│   └── <skill-name>/               # 必须是一级普通子目录（禁止软链接）
│       ├── SKILL.md                # 必填：技能描述与用法
│       └── scripts/                # 可选：配套执行脚本（+x）
├── scripts/                        # 生命周期钩子脚本（+x）
│   ├── healthcheck-on-lease.sh     # 必填：健康检查
│   ├── activate-on-lease.sh        # 可选：租用前自愈/拉起服务
│   └── cleanup-slot.sh             # 强烈建议：幂等清理/重置槽位
└── ssh/                            # 远程环境常用：SSH 私钥与 known_hosts
    ├── id_ed25519
    └── known_hosts
```

---

## 2. `bundle.yaml` 格式说明

`bundle.yaml` 必须位于 bundle 根目录且全局唯一（不能出现第二份 `bundle.yaml`）：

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

字段说明：

| 字段 | 是否必填 | 说明 |
|---|---|---|
| `schema_version` | 必填 | 固定为 `brainafk.external_environment_bundle.v2`。 |
| `name` | 必填 | bundle 标识名（小写字母、数字和连字符 `-`）。 |
| `display_name` | 推荐 | 便于人类阅读的展示名称。 |
| `documents.guide` | 必填 | 指南文件的相对路径列表（**不能越出 bundle 根目录**）。注意：**平台运行时只读取列表中的第一份文件**（`guide[0]`），不要依赖多个文件自动拼接。 |
| `framework.hooks.healthcheck_on_lease` | **必填** | Web 上传校验和 SDK 预检的权威健康检查脚本路径。 |
| `framework.hooks.activate_on_lease` | 可选 | 租用槽位前的激活/自愈脚本路径。 |
| `framework.hooks.cleanup_on_release` | 强烈建议 | 槽位清理/重置脚本路径。 |

所有路径均以 bundle 根目录为基准，不允许使用 `..` 逃逸出 bundle 目录。

---

## 3. `handbooks/<skill-name>/SKILL.md` 格式与加载规则

### 3.1 发现规则
- 平台会自动扫描 `handbooks/` 下的**一级普通子目录**（不递归二级目录，**跳过任何 symlink 目录**），无需在 `bundle.yaml` 中单独注册。
- 子目录中必须直接包含 `SKILL.md` 才会被识别。

### 3.2 Frontmatter 校验（不合规范会被静默跳过）
每个 `SKILL.md` 顶部的 YAML frontmatter 必须严格满足以下要求，**任何一条不通过都会被平台静默忽略（启动不报错，但技能不会加载）**：

```yaml
---
name: my-skill-name
description: 用一两句简洁的话说明这个技能何时使用、做什么。
---
```

1. **允许的键**：顶层只允许 `name`、`description`、`license`、`allowed-tools`、`metadata`，不要自己发明额外键名。
2. **`name` 格式**：非空、不超过 `64` 字符，且只允许小写字母、数字和连字符 `-`（匹配 `^[a-z0-9]+(?:-[a-z0-9]+)*$`）。
3. **`description` 禁用内容**：非空、不能以 `[TODO:` 开头、**不能包含 `<` 或 `>`**。
4. **`description` 长度上限**：平台生成受限 wrapper 时，会在 `description` 后面自动拼接一段含 `bundle_root` 绝对路径与限制说明的文本（通常占 250–400 字符）；**拼接后总长超过 `1024` 字符会被静默丢弃**。因此原始 `description` 务必控制在 **400 字符以内**。

### 3.3 Guide 引用门控
- 平台会在运行目录物化受限 wrapper，并在其中强制要求：**仅当 `$BRAINAFK_ENV_GUIDE` 明确引用 `handbooks/<skill-name>/SKILL.md` 时才可使用该技能**。
- 因此，新增任何 handbook 后，必须在 `docs/ENVIRONMENT_GUIDE.md`（且是 `documents.guide` 的第一个文件）里写出精确的相对路径（例如 `handbooks/ums-clc-handshake/SKILL.md`）。

---

## 4. 生命周期脚本的输入与约束

所有 hook 脚本必须具备可执行权限（`chmod +x`）和 shebang（如 `#!/usr/bin/env bash`），平台执行时工作目录为脚本所在目录。

| 阶段 | 执行顺序与失败语义 |
|---|---|
| **Web 上传检查** | 仅并发运行 `healthcheck_on_lease`（固定 `60s` 超时），不先跑 `cleanup` 或 `activate`；全池通过才允许发起扫描。 |
| **任务领取槽位** | 调度器按顺序执行：`cleanup_on_release`（尽力而为，失败只记日志）→ `activate_on_lease`（尽力而为）→ `healthcheck_on_lease`（**权威判定**，非 0 则判该槽不可用并换槽重试）。 |

`healthcheck_on_lease` 只允许依赖以下 4 个框架注入变量：
- `$BRAINAFK_ENV_SLOT_JSON`：本次选中槽位的单行 JSON 文件路径（权限 `0600`）
- `$BRAINAFK_ENV_BUNDLE_ROOT`：当前 bundle 根目录
- `$BRAINAFK_ENV_GUIDE`：渲染后的环境指南路径
- `$BRAINAFK_ARTIFACT_ROOT`：当前任务的持久产物目录

---

## 5. `slots.jsonl` 最小约束

- 与 `environment_bundle/` 独立存放（文件 ≤ 10 MiB、≤ 1000 行）。
- 每行是一个 JSON 对象，平台只强制要求 **`slot_id` 非空且不重复**。
- **不会展开 `${...}` 占位符**：引用 bundle 内文件（如 SSH 私钥 `"ssh/id_ed25519"`）时在 JSON 中写相对路径，并在脚本里通过 `"$BRAINAFK_ENV_BUNDLE_ROOT/<相对路径>"` 拼接。

---

## 6. 一键校验工具

修改任何 `bundle.yaml`、`SKILL.md` 或 hook 后，直接运行仓库自带校验器做静态规则、健康检查与 ZIP 打包验证：

```bash
python3 skills/env-to-zhongjing-poc/scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl \
  --run-healthcheck \
  --export-zip /tmp/environment_bundle.zip
```
