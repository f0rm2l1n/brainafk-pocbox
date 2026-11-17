# BrainAFK Standalone PoC SDK Example

本仓库用一个可运行的 C PoC 示例展示 Standalone SDK 如何接入 external 环境和 slot inventory。

## 示例

[Linux misc driver](examples/linux-kernel-misc-driver/README.md) 提供一份漏洞报告、一个 ARM64
内核模块和两个独立 QEMU 目标。Agent 编译 C PoC 为静态 ELF，在选中的目标上运行，并用内核
KASAN 日志作为证据。

当前拓扑是一台 Docker SSH 主机容器承载两个 QEMU guest；它演示两个可租用环境的 slot
合同，不代表两台物理设备。接入真机时，为每台设备提供一行 slot，并实现对应的连接、健康检查
和清理 hooks。

## 运行

```bash
cd examples/linux-kernel-misc-driver
./scripts/check-deps.sh
POCENV_PUBLIC_HOST=<执行器可访问的IP或DNS> ./scripts/setup-devices.sh
./scripts/validate-example.sh
SLOT_ID=qemu-kasan-slot-1 ./scripts/smoke-test.sh
```

SDK 运行需要可用的 LLM endpoint 和 key：

```bash
python3 -m pip install ../../resources/brainafk-*.whl
python3 ../../sdk/run_poc_task.py \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-example-task \
  --llm-url <URL> --llm-key <KEY> --llm-model <MODEL>
```

Bundle 只包含 `compile-poc`、`run-poc`、`debug-poc` 三个 handbook。目标使用内核 KASAN；它
不同于给用户态 C PoC 加 `-fsanitize=address`。详见[环境指南](examples/linux-kernel-misc-driver/environment_bundle/docs/ENVIRONMENT_GUIDE.md)。
