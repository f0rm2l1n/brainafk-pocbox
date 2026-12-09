# CivetWeb (OSS-Fuzz) Shared Library ASan 环境指南

## 环境与 slot

本例使用真实的 OSS-Fuzz C 库目标 **CivetWeb v1.16**（`libcivetweb.so`，提交 `d7ba35bb`），无需 Docker 或 QEMU，直接在本机用两个彼此隔离的本地工作区 slot（`civetweb-slot-1`、`civetweb-slot-2`）演示 `environment_bundle` + `slots.jsonl`。

每次任务只租用其中一个 slot，调度器通过 `$BRAINAFK_ENV_SLOT_JSON` 提供所选 slot 的信息（含 `work_dir`、`shared_dir`、`ws_port`）。Agent 和 handbooks 只操作该 slot 的 `work_dir` 与分配端口 `ws_port`，严禁访问其他 slot 或修改只读基线。

每个 slot 拥有独立的：

- `src/` 与 `include/`：可编辑的 CivetWeb 源码副本（`src/civetweb.c`、`include/civetweb.h`、`Makefile` 等，支持插桩重编 `.so`）
- `build/`：编译产出的 `libcivetweb.so` 与 C PoC 可执行文件 `poc`
- `run/`：单次运行日志 `run.log` 与退出码 `run.exit`
- `evidence/`：slot 内部临时证据目录

## 目标与诊断

目标库是 `libcivetweb.so`（启用 `-fsanitize=address -DNO_SSL -DUSE_WEBSOCKET -DUSE_ZLIB -DMG_EXPERIMENTAL_INTERFACES`），源码位于 checkout 的 `src/civetweb.c` 与 `include/civetweb.h`。

Agent 可以：
1. 如需在 `src/civetweb.c` 中加入调试插桩以观察 WebSocket 帧解析路径或变量，先修改当前 slot 源码并用 `compile-lib` 重编 `libcivetweb.so`；
2. 编写 C PoC（调用 `mg_start()` 启动本地端口 `ws_port` 的 WebSocket 服务并连接发送压缩帧，链接当前 slot 的 `libcivetweb.so`），用 `compile-poc` 编译后运行；
3. 或直接运行 Python PoC 客户端（若 C harness 已作为测试服务端运行）；
4. 检查 `run.log` 中的 ASan 报告（`ERROR: AddressSanitizer: heap-buffer-overflow`）与 `read_websocket` 调用栈。

## 工作流（Handbook 路径）

1. `handbooks/compile-lib/SKILL.md`：（可选）对当前 slot 的 `src/civetweb.c` 插桩或打补丁后重编 `libcivetweb.so`。
2. `handbooks/compile-poc/SKILL.md`：编译 C PoC 并链接当前 slot 的 `build/libcivetweb.so`（启用 ASan）。
3. `handbooks/run-poc/SKILL.md`：在当前 slot 中运行 `build/poc`（或自定义命令）并记录完整输出到 `run.log`。
4. `handbooks/debug-poc/SKILL.md`：收集完整运行日志与 ASan 摘要到 `$BRAINAFK_ARTIFACT_ROOT`。

## 成功信号

- 编译阶段输出 `built=` 且无编译错误。
- 运行阶段成功触发漏洞时，日志中出现 `ERROR: AddressSanitizer: heap-buffer-overflow` 及包含 `read_websocket` 的调用栈。
- 进程非 0 退出码需结合 `run.log` 判断（ASan abort 也会返回非 0）。

## 产物

需要跨任务保留的日志与摘要必须保存在 `$BRAINAFK_ARTIFACT_ROOT`：

- `$BRAINAFK_ARTIFACT_ROOT/compile-lib.log`
- `$BRAINAFK_ARTIFACT_ROOT/compile.log`
- `$BRAINAFK_ARTIFACT_ROOT/run.log`
- `$BRAINAFK_ARTIFACT_ROOT/evidence-status.txt`

## 生命周期

- `activate_on_lease`：确保当前 slot 运行目录存在。
- `healthcheck_on_lease`：只读检查当前 slot 的 `work_dir`、`libcivetweb.so`、`gcc`/`make`/`jq` 与 `zlib` 开发库是否就绪，且无残留运行锁。
- `cleanup_on_release`：幂等重建当前 slot 的 `src/`、`include/`、`Makefile` 与 `build/libcivetweb.so` 基线，清空 `build/poc`、`run/` 与 `evidence/`。

## Agent 环境变量

- `$BRAINAFK_ENV_SLOT_JSON`：本次租用的单行 slot JSON（含 `ws_port`）。
- `$BRAINAFK_ENV_BUNDLE_ROOT`：已解包的 bundle 根目录。
- `$BRAINAFK_ARTIFACT_ROOT`：本地 attempt 产物目录。
- `$BRAINAFK_ENV_GUIDE`：本文件路径。
