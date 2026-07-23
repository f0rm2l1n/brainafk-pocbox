# Example Local HTTP

这是与 `brainafk`、`brainafk-next` 当前资源目录格式对齐的最小参考 preset，
不是生产漏洞验证环境。

## 能做什么

- 在随机 `127.0.0.1` 端口启动一个 Python 标准库 HTTP 服务。
- 通过 `/health` 验证真实服务响应。
- 通过 `/echo?message=hello` 演示后续 POC 与 runtime 交互。

## 不能做什么

- 不编译或运行被测项目源码。
- 不模拟 Docker、QEMU、真实硬件或外部服务。
- `/health` 成功只证明示例运行资源本身可用。

## 当前接入状态

两个 BrainAFK 都能解析这个 `preset.yaml`，并把它解析成
`builder_preset_key=example_local_http`。但两个主仓库目前都没有注册该 builder，
所以这个示例不会被用于真实扫描。

`guided` variant 附带两个环境 skills，`bare` variant 明确不附带 skill。当前
BrainAFK 会忽略尚未支持的 `skills` 字段；后续消费端接入时只应物化所选 variant
列出的完整集合。

未来 builder 接入后，应从 [`runtime/server.py`](runtime/server.py) 准备扫描专属
runtime，而不是直接修改 submodule 中的文件。

## 资源自检

```bash
python3 examples/example_local_http/runtime/server.py --self-test
```
