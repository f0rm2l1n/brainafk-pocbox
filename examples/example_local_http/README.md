# Example Local HTTP

这是与 PocBox catalog 和 variant-scoped skills 格式对齐的最小参考 preset，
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

`examples/` 不属于生产 catalog，因此 BrainAFK 不会列出或执行这个 preset。
贡献新环境时，应把它复制到仓库一级，并补充
`builder/prepare` 和 manifest 的 `pocbox.prepare.v1` builder 声明；production
贡献门限不允许缺少 builder。

`guided` variant 附带两个环境 skills，`bare` variant 明确不附带 skill。消费端
接入环境 skills 时，只应物化所选 variant 列出的完整集合。

生产 builder 应从 [`runtime/server.py`](runtime/server.py) 准备扫描专属 runtime，
而不是直接修改 submodule 中的文件。

## 资源自检

```bash
python3 examples/example_local_http/runtime/server.py --self-test
```
