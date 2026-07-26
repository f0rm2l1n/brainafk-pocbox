# Preset 格式

本仓库维护 preset catalog 格式，并为确定性环境定义版本化
`pocbox.prepare.v1` 执行协议。消费端扫描：

```text
resources/environment_presets/<preset_key>/preset.yaml
```

因此本仓库作为该目录的 submodule 时，preset 必须直接位于仓库一级：

```text
<preset_key>/
  preset.yaml
  README.md
  builder/
    prepare
  runtime/
  skills/
  recipe/
```

`builder/`、`runtime/`、`skills/` 和 `recipe/` 均由 manifest 按需声明或使用。

## Manifest 字段

推荐 manifest：

```yaml
preset_key: my_project_docker
display_name: My Project
category: 用户态
exposure: hidden
builder:
  protocol: pocbox.prepare.v1
  entrypoint: builder/prepare
variants:
  - variant_key: default
    display_name: Docker
    description: 面向 My Project 的 Docker 运行环境。
    default: true
    skills:
      - skills/my-project-docker-reproduce
description: 为 My Project 准备可复用的 Docker 环境。
phase2_guidance: |
  说明 builder 必须准备什么，以及后续 PoC/repair 如何使用和验证该环境。
```

字段含义：

- `preset_key`：稳定唯一的 key，必须与目录名一致。
- `display_name`：用户可见名称。
- `category`：用户可见分类。
- `exposure`：`public`、`internal` 或 `hidden`。新 preset 应先使用 `hidden`。
- `description`：catalog 中的简短说明；为空时两个消费端都会拒绝载入。
- `phase2_guidance`：环境准备约束。`brainafk` 直接读取该字段，
  `brainafk-next` 也兼容该字段，因此本仓库统一使用这个名称。
- `builder`：可选的确定性准备入口；当前协议固定为 `pocbox.prepare.v1`，entrypoint
  必须是 preset 目录内可执行、非符号链接的相对路径。
- `variants`：可选运行面。未填写时两个消费端都会生成一个 `default` variant；
  显式填写时最多只能有一个默认项。
- `builder_preset_key`：仅在某个 variant 复用另一个已注册 builder 时填写。
- `skills`：当前 variant 最终附带的环境 skill 目录列表；缺失或空数组表示不附带。

完整校验规则见
[`schemas/preset.schema.json`](../schemas/preset.schema.json)。

环境 skill 的目录、命名、绑定和阶段边界见
[`docs/environment-skills.md`](environment-skills.md)。

## 当前执行边界

Manifest 负责 catalog、variant 和可选 builder 声明。BrainAFK 启动、列出 catalog
或用户选择 variant 时不会执行 builder；只有扫描进入 Phase 2 且 resolver 选择
`materialize_runtime + preset_builder` 时，通用 adapter 才会调用：

```text
builder/prepare --request <request.json> --result <result.json>
```

贡献分为两类：

1. 已有 builder 的资源或 variant 更新，可以只修改本仓库并更新 submodule。
2. 全新的执行类型，在本仓库实现 `pocbox.prepare.v1` builder，并通过
   `scripts/check_contribution.py`；不再为新 key 增加 BrainAFK 私有 registry。

所有 production preset 都必须声明该协议。消费端只维护通用 adapter，不接受按
preset key 新增私有 Python registry 分支。

`runtime.poc_requirements_md` 是 builder result 的必填字段，用于把环境特有的 PoC
安全边界和证据要求传递给 Phase5/repair；没有额外要求时显式返回空字符串。

Request 只携带 preset/variant 身份、源码与 workspace 路径、用户提供的
`preset_hint_text`，以及平台统一的构建源配置。`preset.key` 是用户选择的产品
preset，`preset.builder_key` 是实际执行的 builder；variant 复用 builder 时两者
不得混为一谈。这样 skills 和其它附件始终归属于产品 preset/variant。

External bundle 和平台 Docker 配额不属于 PocBox 协议：前者由 BrainAFK 核心物化，
后者由 managed runtime 统一控制。

Builder 如需平台管理员提供运维覆盖，只读取
`BRAINAFK_POCBOX_BUILDER_` 命名空间；具体变量由对应 preset 文档定义。BrainAFK
adapter 不维护 preset 专属白名单。普通用户输入应优先通过
`inputs.preset_hint_text` 中的明确 `KEY=value` 约定传入。

Result 中会影响 BrainAFK 行为的字段必须显式建模，例如
`kernel_qemu_runtime`。`extensions` 只用于 PocBox 自有的附加诊断信息，消费端会把
它放进 `pocbox.extensions` 命名空间，不允许它覆盖 BrainAFK metadata。

## Prepare v1 所有权与版本边界

BrainAFK 调用 builder 前已经准备好 `source.path`，其中 `source.commit` 是扫描源码
版本的权威值；PocBox submodule 自己的 commit 则决定 builder 和资源版本，两者彼此
独立。Builder 不得改变源码 revision。公共 CLI 会读取 `git rev-parse HEAD`：
一致时写入 `builder_observed_source_commit`，不一致时直接失败，绝不自行 checkout。

BrainAFK 同时保证 `workspace.runtime_output_path` 在调用时不存在。Builder 从零创建
并完整拥有该目录；公共 helper 遇到已有路径会拒绝执行，不会替 adapter 清理旧产物。
因此 retry 的旧产物清理由调用方负责，builder 失败时可以保留部分文件用于诊断。

Builder 的权限边界同样属于协议契约：系统依赖只能在镜像构建的准备层以 root
安装；编译、验证、PoC 和运行服务必须使用非 root 用户。向
`workspace.path`、`runtime_output_path` 或其它宿主 bind mount 写入的文件和目录，
必须保持为调用 builder 的宿主 UID/GID 所有，以保证失败后的 retry、resume 和清理
不需要 sudo 或事后 `chown`。通用 CLI 会在 ready result 提交前校验 runtime
ownership；复杂 builder 还应校验其独立 build workspace。

`ready` result 必须提供完整 runtime descriptor，并在 runtime 根目录写出
`environment_manifest.json`。其 `protocol_version` 和 result 中的
`runtime.manifest_protocol` 都固定为 `pocbox.runtime-manifest.v1`。环境使用约束的
唯一来源是 `runtime.poc_requirements_md`，manifest 不再复制 `phase5_guidance`。

`failed` result 只需返回结构化的 `status_reason`、`summary`、`notes` 和
`builder_observed_source_commit`，可以省略 `runtime`。这使构建失败原因能原样进入
BrainAFK Runtime Contract，而不会被 ready runtime 的 handle/文件完整性检查覆盖。
