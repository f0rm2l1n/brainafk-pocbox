# CivetWeb (OSS-Fuzz) Shared Library PoC Example

这是一个基于真实 OSS-Fuzz C 项目 **CivetWeb v1.16**（提交 `d7ba35bb`）的用户态 `.so` 示例：无需 Docker、SSH 或 QEMU，直接在本机用两个隔离工作区 slot（`civetweb-slot-1`、`civetweb-slot-2`，分别分配端口 `18081`、`18082`）演示 `environment_bundle` + `slots.jsonl` 的完整契约。

目标漏洞是 CivetWeb `read_websocket()` 处理 `permessage-deflate`（`RSV1`）压缩帧时的真实堆缓冲区越界写（CWE-787），同时支持 Agent 在 slot 内对 `src/civetweb.c` 进行插桩重编 `libcivetweb.so`、编译 C PoC、运行与 ASan 诊断。

## 目录结构

- `src/`、`include/`、`Makefile`：CivetWeb v1.16 核心源码与 `libcivetweb.so` 构建配置（启用 ASan 与 zlib）
- `reports/real-report.md`：输入给 SDK 的真实漏洞报告
- `environment_bundle/`：
  - `bundle.yaml`：声明 `guide` 和 3 个生命周期 hooks
  - `docs/ENVIRONMENT_GUIDE.md`：Agent 进场必读指南
  - `handbooks/`：`compile-lib`（插桩重编 `libcivetweb.so`）、`compile-poc`、`run-poc`、`debug-poc`
  - `scripts/`：`activate-on-lease.sh`、`healthcheck-on-lease.sh`、`cleanup-slot.sh`
- `scripts/`：`setup-slots.sh`、`validate-example.sh`、`smoke-test.sh`、`teardown-slots.sh`

## 准备与本地验证

宿主机需已安装 `gcc`、`make`、`jq` 以及 `zlib` 开发头文件（如 `zlib-devel` / `zlib1g-dev`）：

```bash
cd examples/civetweb-shared-lib
./scripts/setup-slots.sh
./scripts/validate-example.sh
./scripts/smoke-test.sh
```

- `setup-slots.sh` 编译干净基线 `libcivetweb.so`，创建两个隔离 slot 工作目录，并生成 `slots/slots.jsonl`。
- `validate-example.sh` 调用 `skills/env-to-zhongjing-poc/scripts/validate_deliverables.py` 校验 bundle 契约并模拟逐槽执行 `healthcheck-on-lease.sh`。
- `smoke-test.sh` 验证生命周期预检、对 `read_websocket()` 插桩重编（`compile-lib`）、编译运行 C PoC 触发 `AddressSanitizer: heap-buffer-overflow` 以及 `cleanup-slot.sh` 基线恢复。

## 运行 Standalone PoC SDK

先在仓库根目录完成 `./scripts/install.sh`，并设置 `LLM_URL`、`LLM_KEY`、`LLM_MODEL`：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 2 \
  --root-dir /tmp/brainafk-poc-civetweb-task \
  --llm-provider opencode \
  --llm-url "$LLM_URL" --llm-key "$LLM_KEY" --llm-model "$LLM_MODEL"
```

## 清理

```bash
./scripts/teardown-slots.sh
```
