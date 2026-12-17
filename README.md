# BrainAFK PocBox（External Environments）

本仓库用于集中维护 **BrainAFK Standalone PoC** 各类目标的外部运行时环境（`environment_bundle` + `slots.jsonl`），覆盖从用户态共享库到内核/混合仿真环境的制作、构建、插桩与并发验证能力，并配套环境转化文档、Agent Skills 以及内网依赖清单。

> 仓库定位：本仓库只维护可复用、可并发的 **runtime / 构建环境与案例模板**，不包含具体业务问题单或漏洞 PoC。

## 构建故事与演示视频

如果你是第一次把平时研发编译的产品源码接入 BrainAFK，建议先看这一篇演进故事与实操录屏：

- **构建演进故事**：[从一份产品源码到可并发的 PoC 与修复环境（以 `civetweb-shared-lib` 为例）](docs/PRODUCT_TO_RUNTIME_STORY.md) — 讲清楚“只给运行时（Runtime-Only）”与“运行时 + 构建能力（Runtime + Build）”的本质差异，以及如何从一份源码拆出只读基线、多槽并发隔离和标准化入口，同时支撑高质量 PoC 与动态修复闭环。
- **实操演示视频**：[env-to-poc.mp4](docs/assets/env-to-poc.mp4) — 演示针对一份产品源码，如何加载仓库内 [`skills/`](skills/) 自动产出一套完整的 `environment_bundle` + `slots.jsonl`。

## 目录总览

- **设计理念与演进故事**：[从一份产品源码到可并发的 PoC 与修复环境（以 `civetweb-shared-lib` 为例）](docs/PRODUCT_TO_RUNTIME_STORY.md)
- **环境制作与转化教程**：[如何制作和转化 BrainAFK PoC 环境](docs/ENV_CONVERSION_GUIDE.md)
- **环境维护与增强指南**：[怎么把环境维护好、养得更强（领域 Skill / 重编插桩 / 坏槽自愈）](docs/ENV_MAINTENANCE_AND_ENHANCEMENT.md)
- **Bundle 与 `bundle.yaml` 格式规范**：[`environment_bundle` 与 `bundle.yaml` 结构说明](docs/BUNDLE_FORMAT_SPEC.md)
- **依赖与内网源清单**：[各环境依赖与镜像源配置清单](docs/DEPENDENCIES.md)
- **配套 Skills**：[`skills/`](skills/)
  - [`skills/env-to-zhongjing-poc/`](skills/env-to-zhongjing-poc/SKILL.md)：把已有手工验证环境转化为 `environment_bundle` + `slots.jsonl`（附带契约校验器 `validate_deliverables.py`）
  - [`skills/env-to-whitebox-poc/`](skills/env-to-whitebox-poc/SKILL.md)：整理白盒 PoC 表单与隔离工作区
  - [`skills/zhongjing-versus-whitebox/`](skills/zhongjing-versus-whitebox/SKILL.md)：在白盒 PoC 与 Zhongjing `bundle + slots` 之间互相迁移

## 已收录环境案例（`examples/`）

后续新增的各目标环境案例均统一维护在 [`examples/`](examples/) 下。**注意**：下列案例默认使用本机目录 slot 以便单机快速跑通 SDK 契约与构建演示；**实际接入远程 Zhongjing 平台时，请使用容器/VM 将每个 slot 封装为远程 SSH 可达的独立环境**（见 [`skills/env-to-zhongjing-poc/`](skills/env-to-zhongjing-poc/SKILL.md) 与 [隔离方式选型](skills/env-to-zhongjing-poc/references/isolation-patterns.md)）。

| 案例目录 | 目标类型 | 运行形态与并发隔离 | 构建 / 插桩能力 | 入口文档 |
| --- | --- | --- | --- | --- |
| [`examples/civetweb-shared-lib/`](examples/civetweb-shared-lib/) | OSS-Fuzz 用户态 `.so` 库（CivetWeb v1.16） | 本机双目录 Slot（无 Docker / QEMU） | ASan + `compile-lib` 重编 `libcivetweb.so` | [README](examples/civetweb-shared-lib/README.md) |
| [`examples/openeuler-urma-umdk-qemu/`](examples/openeuler-urma-umdk-qemu/) | openEuler OLK-6.6 ARM64 KASAN 内核（URMA + `urma_sim.ko`）+ UMDK 混合环境（`ums.ko`） | 双槽 QEMU 池共享底座 + 双视角 Bundle（[`urma-kernel`](examples/openeuler-urma-umdk-qemu/bundles/urma-kernel/docs/ENVIRONMENT_GUIDE.md) / [`umdk-overlay`](examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md)） | `olk_urma_kmod_sdk` 重编 `.ko`（`compile-module`）+ `./scripts/build-from-source.sh` 拉取最新源码构建 | [README](examples/openeuler-urma-umdk-qemu/README.md) |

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
