# BrainAFK PocBox

PocBox 是 BrainAFK 定制化 POC 环境的独立资源仓库。客户可以只 fork
本仓库，提交环境定义、运行资源和验证脚本，而不需要访问 BrainAFK 主仓库。

当前目录格式与 `brainafk`、`brainafk-next` 的
`resources/environment_presets` 保持一致。两个消费端都从一级子目录的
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

Preset 直接放在仓库一级。未来本仓库作为
`brainafk/resources/environment_presets` 的 submodule 时，BrainAFK 可以直接扫描
`<preset_key>/preset.yaml`，不需要复制资源或维护第二份列表。

当前生产 catalog 是仓库一级包含 `preset.yaml` 的目录；`examples/` 不属于生产
catalog。目录清单由 manifest 扫描产生，不在 README 或 BrainAFK 另维护一份静态
展示列表。BrainAFK 目前仍保留 builder registry，用于决定哪些 preset 能实际构建。

## 示例

[`example_local_http`](examples/example_local_http/) 是一个不依赖 Docker 和外网的最小
示例 preset。它包含两个 BrainAFK 都能读取的 manifest、环境说明和一个可独立
自检的运行资源，并展示由 variant 选择多个 PoC/repair 环境 skills。

示例位于 `examples/`，不会被生产 catalog 扫描；它同时设置为 `hidden`，复制到
仓库一级进行开发时也不会意外进入普通用户的公开 preset 列表。

需要注意：当前两个 BrainAFK 都仍通过主仓库中的静态 builder registry 执行
deterministic preset。本仓库中的新目录可以被 catalog 解析，但在对应 builder
接入前不能用于真实扫描。后续通用 adapter 应替代这一步，而不是由本仓库预先
定义一套尚无消费者的执行协议。

## 本地验证

需要 Python 3.12 或更高版本，与两个 BrainAFK 仓库一致。

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
.venv/bin/python scripts/validate_presets.py
.venv/bin/python scripts/check_resource_syntax.py
.venv/bin/python -m pytest -q
sha256sum --check third_party/busybox/SHA256SUMS
.venv/bin/python examples/example_local_http/runtime/server.py --self-test
```

当前环境如果已经安装 PyYAML 和 jsonschema，也可以直接使用 `python3`。

## 开始贡献

先阅读：

- [贡献指南](CONTRIBUTING.md)
- [Preset 格式](docs/preset-format.md)
- [环境 Skills](docs/environment-skills.md)
- [合入与发布流程](docs/release-workflow.md)
- [迁移基线](docs/migration-baseline.md)

Preset 合入本仓库不等于立刻上线。它还需要经过 PocBox 发布、BrainAFK
submodule 指针更新、runtime 构建部署，以及仲景管理员启用。

## 许可

本仓库的第一方内容采用
[BrainAFK PocBox Customer Collaboration License](LICENSE)，面向获得书面授权的
客户进行私有 fork、适配和贡献，不允许公开再分发。第三方组件继续适用各自许可，
详见 [第三方声明](THIRD_PARTY_NOTICES.md)。
