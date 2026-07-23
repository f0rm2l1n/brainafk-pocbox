# PocBox adapter 与贡献门限路线

PocBox 的目标是让没有 `brainafk` 或 `brainafk-next` 权限的贡献者，也能在本仓库内
完成 preset、builder、runtime 资源和 skills 的开发与基础验收。

## 调用边界

BrainAFK 启动、列出 preset 或用户选择 variant 时只读取 `preset.yaml`，不得执行
builder。只有扫描进入 Phase 2、resolver 确认需要物化 preset runtime 时，才调用：

```text
builder/prepare --request <request.json> --result <result.json>
```

Builder 负责构建和验证环境，并输出 `pocbox.prepare.v1` 中立结果；BrainAFK 的通用
adapter 负责将结果转换为自己的 Runtime Contract。

合入并固定到 BrainAFK 的 PocBox revision 属于可执行的受信任发布内容。通用
adapter 会用环境变量白名单启动 builder，避免把 provider token 等无关秘密直接
继承给子进程；这不是操作系统级 sandbox。PR 中的未审核 builder 只能在无秘密的
隔离 CI runner 上执行，不能直接运行在生产 BrainAFK 节点。

平台级代理等通用变量按固定白名单传递；builder 专属运维覆盖统一使用
`BRAINAFK_POCBOX_BUILDER_` 前缀。Adapter 只识别这个命名空间，不枚举任何 preset
key 或业务变量，因此新增 builder 不需要修改 BrainAFK。

## 当前贡献门限

贡献者和 PR CI 使用同一个入口：

```bash
python3 scripts/check_contribution.py
```

该命令不依赖 BrainAFK 源码，负责检查 manifest、skills、资源语法、builder 路径和
可执行权限，并执行每个已声明 builder 的无 Docker、无网络 `--self-test`。

## 当前状态与后续 TODO

- 所有 production preset 已迁移 `pocbox.prepare.v1` builder；老 BrainAFK 的
  per-preset Python registry 已删除。
- 为 request/result schema 增加更多失败和边界 fixture。
- 确定真实 Docker、Compose、QEMU 和外部服务 smoke 的隔离 runner 与批准策略。
- 在上述真实 smoke 门限落地前，不把基础 conformance 等同于生产发布资格。

## v1 稳定性规则

- BrainAFK 在调用前删除旧 `runtime_output_path`；builder 只接受不存在的输出路径并
  从零完整创建 runtime。失败后留下的部分目录由 BrainAFK 在下一次调用前清理。
- `source.commit` 是 BrainAFK 认定的 scan commit。Builder 只能读取源码并校验
  `git rev-parse HEAD`，不得 checkout、switch、reset、fetch 或以其它方式改变源码
  revision。Result 的 `builder_observed_source_commit` 只是观察值，不能替代
  scan commit。
- `ready` 必须返回完整 runtime descriptor，并写出
  `pocbox.runtime-manifest.v1` 的 `environment_manifest.json`；`failed` 只要求
  status、reason、summary、notes 和源码观察值，可以不返回 runtime。
- 环境专属 PoC/repair 约束只通过 `runtime.poc_requirements_md` 进入 Runtime
  Contract；runtime manifest 不维护第二份 `phase5_guidance`。
- 新业务 preset、variant、资源、脚本和 builder 实现只修改 PocBox；不能要求
  BrainAFK 增加按 key 分支。
- Builder 专属环境变量必须位于 `BRAINAFK_POCBOX_BUILDER_` 命名空间；不得要求
  BrainAFK adapter 增加业务变量白名单。
- `preset.key`、`preset.builder_key`、`preset.variant_key` 分别表示产品、执行入口和
  运行面，消费端必须完整保留，不能用 builder key 覆盖产品身份。
- Docker single、Compose、Dockerfile、local directory、SSH service 和 guidance
  runtime 使用现有 typed handle；新增同类业务不扩展 adapter。
- 仅供业务审计或诊断的附加数据放在 result `extensions`，并进入
  `pocbox.extensions` 命名空间。需要改变 BrainAFK 调度、资源租约或 Runtime
  Contract 行为的数据必须升级为显式协议字段。
- 环境 skills 和后续附件按产品 preset/variant 解析，不绑定 builder key，因此未来
  接入消费端时不需要修改 prepare 调用协议。
- External 环境、全局资源配额和调度策略属于 BrainAFK 平台能力，不回流到 PocBox
  builder。
- 对现有必填字段、状态语义或 runtime kind 做不兼容修改时发布新协议版本；不要在
  `pocbox.prepare.v1` 下静默改变含义。
