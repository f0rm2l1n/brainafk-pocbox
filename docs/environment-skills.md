# 环境 Skills

Environment Guide 负责说明环境整体能力、入口和生命周期。环境 skill 是随 preset
发布的补充能力，用于特定问题的 PoC 复现、输入构造、运行步骤和证据收集。它不能
代替 Environment Guide，也不能改变 BrainAFK 对环境和 slot 生命周期的所有权。

## 目录

每个 skill 属于一个 preset family，不允许跨 preset 引用：

```text
<preset_key>/
  preset.yaml
  skills/
    <skill-id>/
      SKILL.md
      scripts/       # optional
      references/    # optional
      assets/        # optional
```

`SKILL.md` 必须使用标准 frontmatter：

```markdown
---
name: my-project-docker-reproduce
description: 仅在使用 my_project_docker 的 PoC 或 repair 回归验证任务时使用，用于复现特定问题。
---
```

`name` 必须等于目录名。Skill ID 使用 preset 前缀：把 `preset_key` 中的下划线转换
为连字符后作为前缀，例如 `my_project_docker` 的 skill 应命名为
`my-project-docker-reproduce`。名称只能包含小写字母、数字和单个连字符，不能以
连字符开头或结尾，也不能包含连续连字符，最长 64 个字符。所有生产和示例 skill
ID 在 PocBox 内全局唯一。

## Variant 绑定

每个 variant 的 `skills` 都是完整最终集合，不存在 preset 级隐式继承：

```yaml
variants:
  - variant_key: asan
    display_name: ASAN
    description: 带 ASAN 复现辅助能力。
    default: true
    skills:
      - skills/my-project-docker-reproduce
      - skills/my-project-docker-collect-evidence

  - variant_key: minimal
    display_name: Minimal
    description: 不注入环境 skills。
    skills: []
```

引用必须是相对当前 preset 根目录的 `skills/<skill-id>` 目录。不能引用
`SKILL.md` 文件、其它 preset、绝对路径、symlink 或包含 `..` 的路径。
`builder_preset_key` 不改变 skill 的归属；即使 variant 复用其它 builder，skill
仍从声明该 variant 的 product preset family 解析。

## 生效边界

后续 BrainAFK 接入后，被选中的 skills 只对以下任务可见：

- PoC 执行和 PoC 复核。
- repair 后重新执行 PoC、回归检查和相关验证。

它们不进入 prepare、hunt/audit、普通 verify、report，也不导入长期 project
knowledge。消费端应把选中目录作为 session-local provider skill overlay；如果和
内置、项目或其它环境 skill 同名，必须报错，不能按优先级静默覆盖。

## 编写要求

- `description` 要同时说明适用的 preset/variant、PoC/repair 阶段和具体触发条件。
- Frontmatter 只使用标准字段：`name`、`description`、`license`、
  `allowed-tools` 和 `metadata`；description 不超过 1024 个字符且不含尖括号。
- 优先引用 `$BRAINAFK_ENV_GUIDE` 和 `$BRAINAFK_ARTIFACT_ROOT`，不要复制整份环境说明。
- 脚本和引用文件必须留在本 skill 目录内，不得依赖贡献者机器的绝对路径。
- 不得包含凭据、真实客户数据或绕过 BrainAFK 环境 lease/cleanup 的指令。
- 未被任何 variant 引用的 skill 会被校验器拒绝，避免发布不可达附件。
