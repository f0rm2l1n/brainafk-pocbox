# Preset 格式

本仓库采用 `brainafk` 和 `brainafk-next` 当前共同支持的 preset 格式，不另外定义
执行协议。两个消费端都会扫描：

```text
resources/environment_presets/<preset_key>/preset.yaml
```

因此本仓库作为该目录的 submodule 时，preset 必须直接位于仓库一级：

```text
<preset_key>/
  preset.yaml
  README.md
  runtime/
  recipe/
```

`runtime/` 和 `recipe/` 都是可选目录，由对应 BrainAFK builder 按需读取。

## Manifest 字段

推荐 manifest：

```yaml
preset_key: my_project_docker
display_name: My Project
category: 用户态
exposure: hidden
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
- `variants`：可选运行面。未填写时两个消费端都会生成一个 `default` variant；
  显式填写时最多只能有一个默认项。
- `builder_preset_key`：仅在某个 variant 复用另一个已注册 builder 时填写。
- `skills`：当前 variant 最终附带的环境 skill 目录列表；缺失或空数组表示不附带。

完整校验规则见
[`schemas/preset.schema.json`](../schemas/preset.schema.json)。

环境 skill 的目录、命名、绑定和阶段边界见
[`docs/environment-skills.md`](environment-skills.md)。

## 当前执行边界

Manifest 只负责 catalog 和 variant 解析，不会自动执行 `runtime/` 下的脚本。
两个 BrainAFK 当前都会把最终的 `builder_preset_key` 交给各自主仓库中的静态
`preset_builders.registry`。如果 registry 没有该 key，扫描部署阶段会报
`unknown deterministic environment preset`。

因此当前贡献分为两类：

1. 已有 builder 的资源或 variant 更新，可以只修改本仓库并更新 submodule。
2. 全新的执行类型，需要 BrainAFK 维护者先在两个消费端接入 builder。

未来如果 BrainAFK 提供通用 scripted adapter，应由 BrainAFK 定义版本化执行协议；
本仓库再按照该正式协议扩展 manifest，避免提前维护一套无人消费的字段。
