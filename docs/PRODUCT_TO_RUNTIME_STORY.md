# 从一份产品源码到可并发的 PoC 与修复环境：以 `civetweb-shared-lib`（OSS-Fuzz）为例

很多团队第一次接入 BrainAFK 时，手里往往只有“平时研发自己编译调试的产品源码”。这篇文章用仓库里基于真实 OSS-Fuzz 项目 CivetWeb v1.16 的 [`examples/civetweb-shared-lib/`](../examples/civetweb-shared-lib/README.md) 讲清楚：一个真实的 C 网络库是如何一步一步演进成**可并发、可清理、既能支撑高质量 PoC 又能支撑动态修复（Repair）**的标准化运行环境的。

---

## 第 0 幕：起点——只有一份产品源码

一开始，你的手里只有 CivetWeb 的核心源码和构建文件：

- [`include/civetweb.h`](../examples/civetweb-shared-lib/include/civetweb.h)：对外头文件（`mg_start`、`mg_set_websocket_handler` 等）
- [`src/civetweb.c`](../examples/civetweb-shared-lib/src/civetweb.c)：核心实现（其中 `read_websocket()` 在处理 `permessage-deflate` RSV1 帧时存在 4 字节堆越界写，CWE-787）
- [`Makefile`](../examples/civetweb-shared-lib/Makefile)：研发平时构建 `libcivetweb.so` 的方式

平时开发者自己验证问题时，做法很朴素：在本地 `make` 出 `libcivetweb.so`，手写个测试程序起服务发包。但要交给 AI Agent 自动跑 PoC 和修复，这套手工做法马上会碰到 4 个问题：

1. **只有一个工作目录**：两个任务同时跑就会互相覆盖 `libcivetweb.so` 和 `run.log`，甚至还会抢同一个监听端口。
2. **用完就脏**：改过的源码、编译出的临时二进制会留给下一个任务。
3. **没有统一入口**：Agent 不知道该用什么编译参数（例如是否带 `-fsanitize=address`）、该去哪里找输出日志。
4. **更关键的问题——环境到底给多少“能力（Ability）”？**

---

1. **只给运行时（Runtime-Only）**：把预编译好的 `libcivetweb.so`（或内核例子里的 `Image` + `vuln_misc.ko`）放进机器，只提供 `compile-poc`、`run-poc`、`debug-poc`：
   - **PoC 阶段只能黑盒试探**：如果 PoC 没走到 `read_websocket()` 的 RSV1 分支，Agent 无法往 `src/civetweb.c` 里加 `fprintf(stderr, ...)` 插桩看真实执行状态，只能靠猜；
   - **Repair（修复）阶段只能退化成纯静态修复**：环境没有重编目标产物的方法，Agent 改完补丁后既编不出新的 `libcivetweb.so` / `vuln_misc.ko`，也无法用原 PoC 跑动态回归验证。
2. **运行时 + 目标构建能力（Runtime + Build）**：把 `compile-lib`（或内核例里的 `prepare-kbuild.sh` + `compile-module`）一起放进环境：
   - PoC 阶段可以直接插桩定位条件，构造出精准触发 `AddressSanitizer: heap-buffer-overflow` 的 PoC；
   - Repair 阶段修改 `src/civetweb.c` 后可直接重编 `.so` 并用原 PoC 跑动态回归，确认 ASan 报错消失且正常请求通过——形成真正的**动态修复闭环**。

---

## 第 2 幕：拆出“只读基线”与“可并发的多槽工作区”

为了既允许 Agent 修改和重编目标源码，又不污染仓库源码、也不让并发任务互相踩踏或抢端口，[`scripts/setup-slots.sh`](../examples/civetweb-shared-lib/scripts/setup-slots.sh) 做了两层拆分：

1. **一份只读基线（`artifacts/shared/`）**
   - 存放干净的 `src/`、`include/`、`Makefile` 副本和预先编好的基线 `build/libcivetweb.so`。
   - 任何任务运行期间都**不允许修改**这里。
2. **多个彼此隔离的槽位（`artifacts/slots/civetweb-slot-1`、`civetweb-slot-2`）**
   - 每个槽位都是一个独立目录，里面各自拥有完整的 `src/`、`include/`、`build/`、`run/`、`evidence/`，并在 `slots.jsonl` 中分配独立的 `ws_port`（`28081` / `28082`）：
     ```json
     {"slot_id":"civetweb-slot-1","transport":{"kind":"local"},"work_dir":".../artifacts/slots/civetweb-slot-1","shared_dir":".../artifacts/shared","ws_port":28081}
     ```

这样，2 个任务可以同时分别租用 `civetweb-slot-1` 和 `civetweb-slot-2`：哪怕任务 1 在 `civetweb-slot-1/src/civetweb.c` 里加了插桩打印并重编了 `libcivetweb.so`，任务 2 在 `civetweb-slot-2` 里看到的依然是干净基线，端口也互不冲突。

---

## 第 3 幕：用 `environment_bundle` 把“说明书 + 工具箱 + 门禁”装进去

有了槽位之后，我们用 `environment_bundle/` 把操作规范和生命周期自动化固定下来：

1. **声明契约（[`bundle.yaml`](../examples/civetweb-shared-lib/environment_bundle/bundle.yaml)）**
   - 指向总指南 `docs/ENVIRONMENT_GUIDE.md` 和 3 个生命周期 hook。
2. **三道生命周期门禁（`scripts/`）**
   - [`activate-on-lease.sh`](../examples/civetweb-shared-lib/environment_bundle/scripts/activate-on-lease.sh)：租用前确保槽位工作目录存在。
   - [`healthcheck-on-lease.sh`](../examples/civetweb-shared-lib/environment_bundle/scripts/healthcheck-on-lease.sh)：**只读预检**（仅依赖 4 个 `BRAINAFK_*` 环境变量，60 秒内完成），确认 `gcc`/`make`/`jq` 可用、基线文件完整、且没有残留运行锁。
   - [`cleanup-slot.sh`](../examples/civetweb-shared-lib/environment_bundle/scripts/cleanup-slot.sh)：**幂等清理**，清空 `build/poc`、`run/`、`evidence/`，并用 `shared/` 里的只读基线覆盖恢复该槽位的 `src/`、`include/`、`Makefile` 和 `build/libcivetweb.so`。
3. **四步标准化动作（`handbooks/`）**
   - [`compile-lib`](../examples/civetweb-shared-lib/environment_bundle/handbooks/compile-lib/SKILL.md)：（可选）对当前槽位的 `src/civetweb.c` 插桩或打补丁后重编 `libcivetweb.so`（启用 `-fsanitize=address`）。
   - [`compile-poc`](../examples/civetweb-shared-lib/environment_bundle/handbooks/compile-poc/SKILL.md)：编译 C PoC 并链接当前槽位的 `build/libcivetweb.so`。
   - [`run-poc`](../examples/civetweb-shared-lib/environment_bundle/handbooks/run-poc/SKILL.md)：在当前槽位内加锁运行 `poc`（自动注入 `POC_WS_PORT`），完整输出记录到 `run/run.log` 和 `$BRAINAFK_ARTIFACT_ROOT/run.log`。
   - [`debug-poc`](../examples/civetweb-shared-lib/environment_bundle/handbooks/debug-poc/SKILL.md)：提取退出码、`asan=` 状态和完整日志到 `$BRAINAFK_ARTIFACT_ROOT`。
4. **给 Agent 的唯一总入口（[`docs/ENVIRONMENT_GUIDE.md`](../examples/civetweb-shared-lib/environment_bundle/docs/ENVIRONMENT_GUIDE.md)）**
   - 明确写清 4 个 handbook 的相对路径、成功信号（`ERROR: AddressSanitizer: heap-buffer-overflow`）以及产物必须写入 `$BRAINAFK_ARTIFACT_ROOT`。

---

## 第 4 幕：验证闭环——先用校验器，再用真实脚本跑一遍

环境搭好后，不要直接丢给大模型碰运气，先用三条命令自检：

```bash
cd examples/civetweb-shared-lib

# 1. 准备 2 个隔离槽位与 slots.jsonl
./scripts/setup-slots.sh

# 2. 校验 bundle 契约并逐槽模拟平台调用 healthcheck-on-lease.sh
./scripts/validate-example.sh

# 3. 端到端冒烟：cleanup -> healthcheck -> compile-lib(插桩read_websocket) -> compile-poc -> run-poc(触发ASan) -> cleanup恢复
./scripts/smoke-test.sh
```

一旦 `smoke-test.sh` 输出 `smoke-test=ok`，说明这个环境已经同时具备：
- **并发隔离**：多个 slot 互不干扰；
- **可恢复性**：`cleanup` 能把任意插桩/崩溃后的脏槽位恢复成干净基线；
- **完整 Ability**：既能编译运行 PoC，也能重编目标产物支撑插桩和后续修复。

之后无论是通过 `./scripts/run-poc-task.sh` 跑 Standalone PoC，还是后续接入白盒/修复流水线，底层都是这一套稳定可靠的 Runtime 环境。

---

## 第 5 幕：实战怎么操作？“人 + AI 对话式搭建 → 一键转化”标准路径

如果你不想从零手写 `bundle.yaml` 和各类脚本，最顺滑的做法是**先用对话把单机环境跑通，再用 `env-to-zhongjing-poc` 转化成并发环境**（完整实操录屏见 [env-to-poc.mp4](assets/env-to-poc.mp4)）：

1. **初始化认知（`/init`）**：让 AI Agent 扫描产品源码，生成 `AGENTS.md`。
2. **确认可构建性**：`查看目前源码仓库，是否可以在当前 Linux 环境下完成构建？`
3. **打通运行入口与 Sanitizer**：`仓库内有没有可运行的入口？能否启用 ASan / UBSan 等 sanitizer 跑通一次复现？`
4. **沉淀为“对话式”说明书**：`把目前验证好的源码结构、构建参数、运行链路和预期信号整理成一份 RUNBOOK.md。`
5. **加载 Skill 转化为并发环境**：
   ```text
   参考 @skills/env-to-zhongjing-poc/SKILL.md，把当前对话式环境转化成 2 个隔离并发、
   每次使用后可清理恢复回干净基线的 BrainAFK external 环境（environment_bundle + slots.jsonl）。
   ```
6. **交付前验收**：确认两个 slot 互不冲突，Agent 在各自 slot 内都能独立修改源码、重编、运行测试并清理恢复。
7. **后续迭代原则**：每次要增强环境能力（如新增工具链、新内核选项、新依赖），**先在真实环境/容器里把底层能力跑通，再同步更新 bundle 文档和 handbooks**。

---

## 延伸阅读

- 想照着步骤把自己的项目改造成 Bundle + Slots：[如何制作和转化 BrainAFK PoC 环境](ENV_CONVERSION_GUIDE.md)
- 想看更复杂的内核/混合环境如何做到“不把内核与 UMDK 源码放进 Git，同时支持 `.ko` 插桩重编与双视角 Bundle”：[`examples/openeuler-urma-umdk-qemu/`](../examples/openeuler-urma-umdk-qemu/README.md)
