# BrainAFK PocBox

PocBox 是 BrainAFK 定制化 POC 环境的独立资源仓库。客户可以只 fork
本仓库，提交环境定义、运行资源和验证脚本，而不需要访问 BrainAFK 主仓库。

本仓库以 submodule 形式固定在 `brainafk`、`brainafk-next` 的
`resources/environment_presets`。两个消费端都从本仓库一级子目录的
`preset.yaml` 读取 catalog 信息，并从同目录读取 builder 所需资源。

## 仓库布局

```text
<preset_key>/
  preset.yaml
  README.md
  runtime/
    scripts/
    ...
  skills/
    <skill-id>/
      SKILL.md
examples/
docs/
schemas/
scripts/
```

Preset 直接放在仓库一级。BrainAFK 直接扫描 `<preset_key>/preset.yaml`，不复制资源，
也不在消费端维护第二份 preset 列表。每个 BrainAFK revision 通过 gitlink 固定一个
经过验证的 PocBox revision。

当前生产 catalog 是仓库一级包含 `preset.yaml` 的目录；`examples/` 不属于生产
catalog。目录清单由 manifest 扫描产生，不在 README 或 BrainAFK 另维护一份静态
展示列表。

## 示例

[`example_local_http`](examples/example_local_http/) 是一个不依赖 Docker 和外网的最小
示例 preset。它包含两个 BrainAFK 都能读取的 manifest、环境说明和一个可独立
自检的运行资源，并展示由 variant 选择多个 PoC/repair 环境 skills。

示例位于 `examples/`，不会被生产 catalog 扫描；它同时设置为 `hidden`，复制到
仓库一级进行开发时也不会意外进入普通用户的公开 preset 列表。

老 BrainAFK 已使用单一 `pocbox.prepare.v1` 通用 adapter；所有 production preset
都在扫描 Phase 2 执行本仓库 builder，消费端不再维护按 key 注册的 legacy builder。
BrainAFK 启动、catalog 读取和用户选择 variant 都不会执行 builder。

消费端首次克隆后必须初始化 submodule：

```bash
git submodule update --init --recursive
```

未初始化时 BrainAFK 会明确报错，不会把空目录误判为“当前没有 preset”。

## 本地验证

需要 Python 3.12 或更高版本，与两个 BrainAFK 仓库一致。

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
.venv/bin/python scripts/validate_presets.py
.venv/bin/python scripts/check_resource_syntax.py
.venv/bin/python scripts/check_contribution.py --all
.venv/bin/python -m pytest -q
sha256sum --check third_party/busybox/SHA256SUMS
.venv/bin/python examples/example_local_http/runtime/server.py --self-test
```

当前环境如果已经安装 PyYAML 和 jsonschema，也可以直接使用 `python3`。
外部贡献者应优先运行 `scripts/check_contribution.py --all`；它已经包含 manifest
和资源语法检查，不依赖 BrainAFK 源码，并与 PR CI 使用相同的基础 conformance
门限。上面的单项命令主要用于定位具体失败。

## 开始贡献

先阅读：

- [贡献指南](CONTRIBUTING.md)
- [Preset 格式](docs/preset-format.md)
- [环境 Skills](docs/environment-skills.md)
- [合入与发布流程](docs/release-workflow.md)
- [迁移基线](docs/migration-baseline.md)
- [Adapter 与贡献门限路线](docs/adapter-roadmap.md)

Preset 合入本仓库不等于立刻上线。它还需要经过 PocBox 发布、BrainAFK
submodule 指针更新、runtime 构建部署，以及仲景管理员启用。

## 许可

本仓库的第一方内容采用
[BrainAFK PocBox Customer Collaboration License](LICENSE)，面向获得书面授权的
客户进行私有 fork、适配和贡献，不允许公开再分发。第三方组件继续适用各自许可，
详见 [第三方声明](THIRD_PARTY_NOTICES.md)。
