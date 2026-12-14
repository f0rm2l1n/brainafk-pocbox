# 最小可用示例（4 个文件跑通契约自检）

> **注意**：[assets/minimal-example/](../assets/minimal-example/) 使用本地 `work_dir`（`local-slot-1`），**仅用于 4 个文件的最小契约自检与 `validate_deliverables.py` 冒烟演示**。由于 Zhongjing 部署在独立远程服务器上，**真实接入 Zhongjing 时不要直接交付这种本地路径 slot，而应按下方“扩展到远程 Zhongjing 环境”加上容器/VM 隔离与 `ssh` 远程入口**（参考 [assets/slots-row.json](../assets/slots-row.json)）。

如果你只是想先看清 `bundle` 和 `slots.jsonl` 最少需要什么，直接看 [assets/minimal-example/](../assets/minimal-example/)。它只包含 **4 个文件**，不依赖 Docker 或远端 SSH 就能在本机直接跑通校验、健康检查模拟与 ZIP 导出：

```text
assets/minimal-example/
├── bundle/
│   ├── bundle.yaml                     # 声明 guide 和 healthcheck_on_lease
│   ├── docs/ENVIRONMENT_GUIDE.md       # agent 进场先读的指南
│   └── scripts/healthcheck-on-lease.sh # +x 可执行，只依赖 4 个 BRAINAFK_* 变量
└── slots.jsonl                         # 独立文件：{"slot_id":"local-slot-1","work_dir":"..."}
```

## 为什么这 4 个文件就够了

- `handbooks/`、`activate_on_lease`、`cleanup_on_release` 都是**可选的**；最小闭环只需要一个 `guide` 和一个 `healthcheck_on_lease`。
- `slots.jsonl` 平台只强制要求每行是 JSON 对象且 `slot_id` 非空唯一；其他字段（如 `work_dir`、`ssh`）由你自己的脚本决定。
- `healthcheck-on-lease.sh` 只使用上传检查阶段也会注入的 4 个变量（`BRAINAFK_ENV_SLOT_JSON`、`BRAINAFK_ENV_BUNDLE_ROOT`、`BRAINAFK_ENV_GUIDE`、`BRAINAFK_ARTIFACT_ROOT`），因此无论走 Web 上传还是 SDK 都不会因缺少运行期变量而失败。

## 立即试跑

在 `env-to-zhongjing-poc` 目录下执行：

```bash
python3 scripts/validate_deliverables.py \
  --bundle-root assets/minimal-example/bundle \
  --slots assets/minimal-example/slots.jsonl \
  --run-healthcheck \
  --export-zip /tmp/minimal-bundle.zip
```

执行后会看到：
1. `healthcheck[local-slot-1]: PASSED healthy slot=local-slot-1`
2. 导出独立的 `/tmp/minimal-bundle.zip`（用于 Web 上传时，把 `/tmp/minimal-bundle.zip` 和 `assets/minimal-example/slots.jsonl` 两个文件分别上传；用于 Python SDK 时，直接把 `assets/minimal-example/bundle` 目录路径和 `assets/minimal-example/slots.jsonl` 文件路径传给 `ScanEnvironmentInput`）。

## 扩展到真实环境

从最小示例往真实环境扩展时，按需叠加：
1. **SSH / 远端机器**：在 `slots.jsonl` 中加入 `ssh` 字段（私钥写相对路径如 `"ssh/id_ed25519"`，脚本里拼 `"$BRAINAFK_ENV_BUNDLE_ROOT/..."`），并在 `healthcheck-on-lease.sh` 中增加 SSH 连通性与工具链检查。
2. **多任务并行不串状态**：在 `bundle.yaml` 增加 `cleanup_on_release`（幂等清理单槽），在 `slots.jsonl` 为每个隔离槽位各写一行。
3. **固定操作步骤**：需要引导 agent 按固定脚本编译/运行/收集证据时，再添加 `handbooks/<action>/SKILL.md` 并在 `ENVIRONMENT_GUIDE.md` 中写出它的相对路径。
