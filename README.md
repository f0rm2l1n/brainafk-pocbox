# BrainAFK Standalone PoC SDK Example

本仓库演示如何制作、转化并运行 **BrainAFK Standalone PoC** 所需的外部环境（`environment_bundle` + `slots.jsonl`），并提供从入门到进阶的可运行示例、环境转化文档以及配套 Agent Skills。

## 目录总览

- **设计理念与演进故事**：[从一份产品源码到可并发的 PoC 与修复环境（以 `civetweb-shared-lib` 为例）](docs/PRODUCT_TO_RUNTIME_STORY.md)
- **环境制作与转化教程**：[如何制作和转化 BrainAFK PoC 环境](docs/ENV_CONVERSION_GUIDE.md)
- **依赖与内网源清单**：[各示例依赖与镜像源配置清单](docs/DEPENDENCIES.md)
- **配套 Skills**：[`skills/`](skills/)
  - [`skills/env-to-zhongjing-poc/`](skills/env-to-zhongjing-poc/SKILL.md)：把已有手工验证环境转化为 `environment_bundle` + `slots.jsonl`（附带契约校验器 `validate_deliverables.py`）
  - [`skills/env-to-whitebox-poc/`](skills/env-to-whitebox-poc/SKILL.md)：整理白盒 PoC 表单与隔离工作区
  - [`skills/zhongjing-versus-whitebox/`](skills/zhongjing-versus-whitebox/SKILL.md)：在白盒 PoC 与 Zhongjing `bundle + slots` 之间互相迁移
- **可运行示例**：
  1. **入门示例（OSS-Fuzz 用户态 `.so` 库：`CivetWeb`）**：[`examples/civetweb-shared-lib/`](examples/civetweb-shared-lib/README.md)
     - 基于真实 OSS-Fuzz C 项目 CivetWeb v1.16（`libcivetweb.so`），无需 Docker / QEMU，在本机用两个隔离目录 slot 演示 `bundle + slots.jsonl`。
     - 启用 ASan，支持 Agent 修改/插桩 `src/civetweb.c` 重编 `libcivetweb.so`（`compile-lib`）、编译 PoC（`compile-poc`）、运行（`run-poc`）与日志诊断（`debug-poc`）。
  2. **进阶示例（openEuler 6.6 URMA + UMDK 混合环境）**：[`examples/openeuler-urma-umdk-qemu/`](examples/openeuler-urma-umdk-qemu/README.md)
     - 整合 openEuler OLK-6.6 ARM64 KASAN 内核（URMA 模块 + `urma_sim.ko`）与 UMDK 用户态/内核态 overlay（`ums.ko`）。
     - 同一套底层双槽 QEMU 池（`slots/slots.jsonl`）挂接两套视角不同的 `environment_bundle`：[`bundles/urma-kernel/`](examples/openeuler-urma-umdk-qemu/bundles/urma-kernel/docs/ENVIRONMENT_GUIDE.md)（内核态 URMA 视角）与 [`bundles/umdk-overlay/`](examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md)（UMDK 用户态 + `ums.ko` 视角）。
     - 支持基于 `olk_urma_kmod_sdk` 重编/插桩 `.ko` 模块（`compile-module`），以及通过 `./scripts/build-from-source.sh` 拉取最新 openEuler `OLK-6.6` 与 `UMDK` 源码构建，不将大体积内核源码放进 Git。

## 准备与运行

从干净主机安装 Python SDK、OpenCode 和 xiaoO、导入 Debian base image、启动示例 slot 并运行 PoC task，请按[安装指南](INSTALL.md)操作。运行时可用 `--llm-provider opencode` 或 `--llm-provider xiaoo` 选择 agent CLI；只使用 xiaoO 时可通过 `./scripts/install.sh --provider xiaoo` 安装，不需要 Node.js/npm。

```bash
./scripts/install.sh
```

Standalone PoC 的 Python SDK 参数、重试层级和本例 runner 的透传关系见[SDK 参数说明](SDK_PARAMETERS.md)。

模型网关要求 `X-Codehub` 等额外请求头时，runner 支持可重复的 `--llm-header 'NAME=VALUE'`，并推荐用 `{env:VAR}` 引用环境变量中的密钥。该能力需要本仓库 `resources/` 中当前版本的 BrainAFK wheel。

任务运行期间可以用 `scripts/inspect-poc-progress.py` 查看 OpenCode 对话进度：

```bash
python3 scripts/inspect-poc-progress.py --root-dir /tmp/brainafk-poc-task --watch
```

任务结束后会自动回退到 `agent_logs/`，也可以加 `--snapshot` 保存运行中的原始 DB。

环境准备的两个常见默认值（Docker SSH 示例）：

- SDK 与 Docker 主机同机时，`POCENV_PUBLIC_HOST` 直接使用默认的 `127.0.0.1`；只有 SDK 在另一台机器/容器时才需要覆盖。
- 以 root 运行 setup 时，脚本会自动把容器内的 `pocenv` 映射到 UID/GID `1000`，无需手动处理。
