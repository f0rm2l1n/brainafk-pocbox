# 环境维护与持续增强指南（以 `civetweb-shared-lib` 与 `openeuler-urma-umdk-qemu` 为例）

当你用 [环境制作与转化教程](ENV_CONVERSION_GUIDE.md) 搭好一套能跑通健康检查的最小 `environment_bundle` 后，后续的大量工作在于**持续维护与能力加强**：例如新增一套用于源码插桩或协议构造的 `handbooks/<action>/SKILL.md`、强化崩溃日志诊断脚本、拆分不同测试视角的 bundle，或者修复线上出现的脏槽恢复问题。

本文结合仓库内两个真实案例，讲清楚如何系统性地加强 `environment_bundle`，并对照 `brainafk` 源码说透 **为什么新增的 skill 有时候明明放进去了却不生效**。

> **强化环境的核心四个方向（速查）**：
> 1. **补齐领域状态机知识（`handbooks/<domain-skill>/SKILL.md`）**：把协议魔数、内核静态分支门控、ioctl 前置对象链和单机仿真绕过手法直接教给 Agent，省去几十轮盲猜（见第二节 `ums-clc-handshake` 案例）。
> 2. **打开源码插桩与重编能力（`compile-lib` / `compile-module`）**：在 slot 内保留可写源码与构建 SDK，使环境从“只能盲试 PoC”升级为“可插桩定位 + 可动态修复回归”（见第三节 `civetweb-shared-lib` 案例）。
> 3. **加固生命周期钩子（`cleanup` 救活 + `activate` 自愈 + 宽松 `healthcheck`）**：防止一次异常运行留下的脏进程/脏锁导致全池不可用（见第三节第 2 小节）。
> 4. **按切面拆出多视角 Bundle**：同一套底层设备/QEMU/容器池按内核态 vs 用户态工具拆出独立 Guide 与 Handbooks，避免巨型文档干扰推理（见第四节 `openeuler-urma-umdk-qemu` 案例）。

---

## 一、先看懂 `brainafk` 加载 Bundle 的真实逻辑（避坑源码解析）

很多下游同事会疑惑：*“我往 `environment_bundle/handbooks/` 里加了个 `SKILL.md`，为什么 Agent 好像没加载到？”*

核对 `brainafk.environments.external_contract`（`load_external_contract` / `materialize_external_contract`）与 `brainafk.agents.scan_skill_provision` 源码后，真实加载与过滤规则如下：

### 1. `bundle.yaml` 的 Guide 只取第一份
- `_render_guide()` 仅读取 `documents.guide` 列表中的**第一个文件**（`guide_paths[0]`）写入运行时 `deploy_runtime/ENVIRONMENT_GUIDE.md`。
- **维护建议**：始终只保留一份核心 `docs/ENVIRONMENT_GUIDE.md`；补充的新手册或约定直接写进这份 guide（或从它明确索引），不要指望在 `documents.guide` 数组里多挂几个文件就能自动拼接生效。

### 2. `handbooks/` 的目录发现规则（`_handbook_skill_dirs`）
- 框架**不需要**在 `bundle.yaml` 里列出 `handbooks`，而是自动扫描 `bundle_root/handbooks/` 下的**一级非符号链接子目录**，且要求该子目录下直接存在 `SKILL.md`：
  ```text
  child.is_dir() and not child.is_symlink() and (child / "SKILL.md").is_file()
  ```
- **常见踩坑**：把 skill 放到 `handbooks/category/my-skill/SKILL.md`（二级目录），或者用了软链接目录，都会被直接忽略。

### 3. Frontmatter 静默过滤（`_standard_skill_metadata`）
每个 `handbooks/<action>/SKILL.md` 都会经历以下静态校验，**任意一条不通过就会静默跳过（`return None` -> `continue`），启动期不会报错**：
1. 必须以 `---` 开头和结束的合法 YAML frontmatter。
2. 顶层键**严格只能属于这 5 个**：`name`、`description`、`license`、`allowed-tools`、`metadata`；多出其他自定义字段直接丢弃。
3. `name` 非空、`<= 64` 字符，且必须匹配正则 `^[a-z0-9]+(?:-[a-z0-9]+)*$`（**只能用小写字母、数字和连字符 `-`**，不能用下划线 `_` 或大写字母）。
4. `description` 非空、不能以 `[TODO:` 开头、**不能包含 `<` 或 `>`**（例如写成 `<slot_id>` 就直接失效）。

### 4. Wrapper 拼接后的 1024 字符静默截断（`_restricted_skill_wrapper_text`）
框架不会把原始 `handbooks/` 脚本直接塞进 provider 的全局 skills 目录，而是在 `deploy_runtime/agent_skills/` 生成受限 wrapper（命名格式为 `brainafk-ext-<scan>-<name>-<hash>`），并把你的 `description` 拼上一段平台限制说明：

> `仅当 BrainAFK 当前任务类型为 phase5a_poc，当前任务已分配 external environment slot，且 $BRAINAFK_ENV_GUIDE（docs/ENVIRONMENT_GUIDE.md）明确引用 handbooks/<action>/SKILL.md，同时 $BRAINAFK_ENV_BUNDLE_ROOT 等于 <bundle_root> 时使用。`

- 拼接后总长如果 **超过 1024 字符**，同样**静默跳过（不生成 wrapper）**！
- **维护建议**：由于平台拼接段本身就占 ~250–400 字符（随 `bundle_root` 路径长短变化），自己写的 `description` 务必精简到 **400 字符以内**（最好 1–2 句话）。

### 5. 最关键的门控：`ENVIRONMENT_GUIDE.md` 必须显式引用
- 即使 wrapper 成功物化并被 `provision_scan_skills()` 软链接进了 `.opencode_home/opencode/skills/` 或 `.xiaoo_home/skills/`，框架生成的 wrapper 正文和 `description` 也**明确限制了使用条件**：
  ```text
  1. 先读取 `$BRAINAFK_ENV_GUIDE`。
  2. 确认 `$BRAINAFK_ENV_BUNDLE_ROOT` 等于 `<bundle_root>`。
  3. 读取并遵循原始 skill：`$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/<action>/SKILL.md`。
  如果 Guide 没有引用该 skill，或 bundle root 不匹配，则不要使用本 wrapper。
  ```
- **结论**：这就是“bundle 里的 skill 没在 Guide 引用就不会被使用”的源码原因——**只新增 `handbooks/<action>/SKILL.md` 而不修改 `docs/ENVIRONMENT_GUIDE.md`，Agent 即使在技能列表里看到了 wrapper，也会因为规范约束而拒绝使用它**。

---

## 二、如何专门新增一个 `handbooks/<xxxx>/` Skill（领域状态机增强实战）

基础环境搭建好后，**最能拉开 PoC 成功率差距的增强手段，不是再加通用脚本，而是把复杂协议/内核对象状态机的“隐含前置条件”沉淀成领域 Skill**。

以仓库里的 [`examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md) 为例：

- **痛点（没有领域 Skill 时）**：Agent 想要测试 `ums.ko` 服务端 CLC 握手状态机（`ums_listen_work -> ums_clc_wait_msg()`），但直接发普通 TCP 包根本进不去，在单机 loopback guest 里又不知道如何阻止本机内核回 `RST`，往往要反汇编模块、折腾几十轮才会发现 `tcp_have_smc` / `syn_smc` 门控与 SMC 实验 TCP 选项；同理，测试 URMA（`/dev/uburma/brainafk_urma0`）也必须先走完 `ALLOC_UCONTEXT -> CREATE_JFC -> REARM_JFC/DESTROY_JFC` 对象生命周期。
- **解法**：在 bundle 下专门新增一个聚焦状态机领域知识的 handbook：[`handbooks/ums-clc-handshake/SKILL.md`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/ums-clc-handshake/SKILL.md)（通用结构模板另见 [`handbook-skill.md`](../skills/env-to-zhongjing-poc/assets/handbook-skill.md)）。

按下面 4 步落地：

### 第 1 步：建一级非软链子目录（不要放二级目录）

```bash
mkdir -p examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/ums-clc-handshake
```

> 目录名（如 `ums-clc-handshake`）只能包含小写字母、数字和连字符 `-`，且不能是 symlink。纯领域知识型 Skill 可以只有 `SKILL.md`；如果需要配套封装驱动/发包脚本，再在同级放 `scripts/*.sh`。

### 第 2 步：编写强调领域状态机的 `SKILL.md`

要点：frontmatter 严格守住 5 个标准键、`description` 控制在 400 字符以内且不含 `<` `>`；正文直击**隐含门控、报文魔法数、状态跳转前提与单机模拟手法**（不绑定特定漏洞 payload，保持通用环境能力定位）：

````markdown
---
name: ums-clc-handshake
description: 在单机 loopback QEMU guest 中驱动 UMS (ums.ko) CLC 握手状态机，涵盖 tcp_have_smc 门控、SMC 实验 TCP 选项、EBCDIC eyecatcher 与非本地源地址路由方法。
---

# 驱动 UMS (`ums.ko`) CLC 握手状态机

1. 隐含门控：服务端仅当对端 SYN 携带 SMC 实验 TCP 选项（kind=254, len=6, magic=0xe2d4c3d9）时才保留 syn_smc=1 并进入 ums_clc_wait_msg()；否则直接回退为普通 TCP。
2. 单机回环路由：使用非本地源地址（如 10.9.9.9/32 经 lo）发原始 TCP 握手，避免本机内核自动回 RST 杀掉半开连接。
3. 协议帧定界：CLC 头以 EBCDIC "UMSR"（\xe4\xd4\xe2\xd9）开头，type 为 PROPOSAL(0x01)/ACCEPT(0x02)/CONFIRM(0x03)/DECLINE(0x04)。
````

（完整文件见 [`ums-clc-handshake/SKILL.md`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/ums-clc-handshake/SKILL.md)；如果要扩展脚本，还可通过 `$BRAINAFK_ENV_SLOT_JSON` 读取槽位 SSH/工作目录、用 `"$BRAINAFK_ENV_BUNDLE_ROOT/..."` 定位辅助脚本并把日志写入 `$BRAINAFK_ARTIFACT_ROOT`。）

### 第 3 步：必须同步写入第一份 `docs/ENVIRONMENT_GUIDE.md`

打开 [`bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md)（若 `bundle.yaml` 配了多个 guide，只认**第一个**），在工作流列表显式写出相对路径与触发场景：

```markdown
## 工作流（Handbook 路径）

1. `handbooks/compile-module/SKILL.md`：...
2. `handbooks/ums-clc-handshake/SKILL.md`：（领域状态机手册）当需要触发或模拟 `ums.ko` 服务端/客户端 CLC 握手状态机时阅读，说明 `tcp_have_smc`/`syn_smc` 门控、SMC 实验 TCP 选项、EBCDIC `"UMSR"` eyecatcher 及单机回环对端模拟方法。
3. `handbooks/compile-poc/SKILL.md`：...
```

### 第 4 步：同理推广到 URMA / 其他复杂对象状态机

同样思路，针对 `bundles/urma-kernel/` 也可以新增如 `handbooks/urma-ucontext-lifecycle/SKILL.md`，写清 `/dev/uburma/brainafk_urma0` 设备节点、必须按 `ALLOC_UCONTEXT -> CREATE_JFC -> REARM_JFC/DESTROY_JFC` 依次调用的 ioctl 前置依赖、以及 `urma_sim.c` 支持的能力上限（如 `max_jfc=16`、`max_jetty=16`）与 `debugfs` 观测点，让 Agent 直接命中深层状态机而非卡在 `EINVAL`。

---

## 三、案例 1：通过新增 Handbook 增强环境能力（`examples/civetweb-shared-lib`）

最初的最小环境往往只提供 `compile-poc`、`run-poc`、`debug-poc`（只能做黑盒 PoC）。在 [`examples/civetweb-shared-lib/environment_bundle/`](../examples/civetweb-shared-lib/environment_bundle/) 中，我们通过新增 **`handbooks/compile-lib/`** 把环境从“只能跑 PoC”升级为“支持源码插桩 + 重编目标 `.so` + 动态修复回归”。

### 1. 标准扩展方式

1. **创建一级目录与辅助脚本**：
   ```text
   examples/civetweb-shared-lib/environment_bundle/handbooks/compile-lib/
   ├── SKILL.md
   └── scripts/build-lib.sh
   ```
2. **编写合规的 `SKILL.md`（[`compile-lib/SKILL.md`](../examples/civetweb-shared-lib/environment_bundle/handbooks/compile-lib/SKILL.md)）**：
   - `name: compile-lib`（全小写连字符）；
   - `description` 控制在几十字符内、不含 `<` `>`；
   - 执行命令严格通过 `$BRAINAFK_ENV_BUNDLE_ROOT` 定位脚本，只修改 `$BRAINAFK_ENV_SLOT_JSON` 对应的 slot `work_dir`，并将日志写入 `$BRAINAFK_ARTIFACT_ROOT/compile-lib.log`。
3. **同步更新 `docs/ENVIRONMENT_GUIDE.md`（[`ENVIRONMENT_GUIDE.md`](../examples/civetweb-shared-lib/environment_bundle/docs/ENVIRONMENT_GUIDE.md)）的三个位置**：
   - **工作流索引（核心必改）**：显式写出相对路径 `handbooks/compile-lib/SKILL.md` 与触发时机（插桩或打补丁后重编 `libcivetweb.so`）；
   - **能力说明**：告知 Agent 当前 slot 拥有独立可写的 `src/`、`include/` 与 `Makefile`，可以直接修改后重编；
   - **产物清单**：补充 `$BRAINAFK_ARTIFACT_ROOT/compile-lib.log`，确保跨任务保留构建诊断日志。

### 2. 增强必须配套生命周期加固

每当你在环境里增加了“可写源码 / 可重编产物 / 服务进程”的能力，**必须同步检查 `scripts/` 下三个钩子**：
- [`cleanup-slot.sh`](../examples/civetweb-shared-lib/environment_bundle/scripts/cleanup-slot.sh)：按 `$work_dir/` 精确清理残留服务进程和 `run.lock`，并把被前一个任务修改/插桩过的 `src/`、`include/`、`Makefile`、`build/libcivetweb.so` 从只读 `$shared_dir` 完整覆盖还原。
- [`activate-on-lease.sh`](../examples/civetweb-shared-lib/environment_bundle/scripts/activate-on-lease.sh)：若上一个任务异常中断导致当前 slot 缺失基线文件，从 `$shared_dir` 自动补齐缺失文件并清理陈旧未持锁。
- [`healthcheck-on-lease.sh`](../examples/civetweb-shared-lib/environment_bundle/scripts/healthcheck-on-lease.sh)：保持**宽松检查**，只校验工具链、只读 `$shared_dir` 基线及 `$work_dir` 可写，避免因为上一个任务留下了脏文件而误报“所有 external slots 均不可用”。

---

## 四、案例 2：同一底层环境维护多视角增强 Bundle（`examples/openeuler-urma-umdk-qemu`）

当你的环境同时覆盖多个子系统（例如内核驱动 + 用户态组件），把所有细节全塞进一个巨型 `ENVIRONMENT_GUIDE.md` 反而会干扰 Agent 判断。[`examples/openeuler-urma-umdk-qemu/`](../examples/openeuler-urma-umdk-qemu/README.md) 展示了另一种高级维护手法：**共享底层 `slots/slots.jsonl`，按目标切面拆出多个加强型 Bundle**：

- **共享底层基础设施**：同一套双槽 QEMU 池（`slots/slots.jsonl`）与同一套内核/rootfs/SDK 资产（`artifacts/shared/`）。
- **视角 1：[`bundles/urma-kernel/`](../examples/openeuler-urma-umdk-qemu/bundles/urma-kernel/docs/ENVIRONMENT_GUIDE.md)**
  - 聚焦内核态 URMA（`ubcore.ko` / `uburma.ko` / `urma_sim.ko`、`/dev/uburma/brainafk_urma0`）；
  - `handbooks/compile-module/SKILL.md` 重点指导如何针对 `olk_urma_kmod_sdk` 插桩重编内核模块；
  - Guide 的成功信号和诊断能力边界围绕内核 `BUG: KASAN:` 展开。
- **视角 2：[`bundles/umdk-overlay/`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md)**
  - 聚焦 UMDK 用户态工具/库与 `ums.ko` 混合交互；
  - `ENVIRONMENT_GUIDE.md` 专门列出 guest rootfs 内已预装的可用 UMDK 工具与库（如 `urma_admin`、`dlock_primary_test`、`urpc_admin`、`ums_agent`、`libums-preload.so`）；
  - `handbooks/run-poc/SKILL.md` 同时支持“直接执行 guest 内 UMDK 命令行”和“运行自编 `/poc` 二进制”两种模式，`compile-module` 则指向替换/插桩 `ums.ko`。

**何时该新建独立视角 Bundle，而不是继续往原 Bundle 里堆？**
- 只要底层机器/容器/QEMU/SSH 槽位不变，但**目标漏洞所在组件、需要引导 Agent 读取的资产列表、编译目标或成功信号不同**，就应该复制一份精简版 bundle 目录，共用同一份 `slots.jsonl`。

---

## 五、每次维护/加强后的标准验收流程

每次修改 `environment_bundle/`（尤其是新增/修改 `handbooks/*/SKILL.md`、`ENVIRONMENT_GUIDE.md` 或生命周期脚本）后，务必依次执行以下三步验收：

### 1. 静态契约与 Handbook 物化校验
使用 [`skills/env-to-zhongjing-poc/scripts/validate_deliverables.py`](../skills/env-to-zhongjing-poc/scripts/validate_deliverables.py) 检查目录结构、YAML frontmatter 键名、`<`/`>` 禁用字符、`1024` 字符上限、symlink 禁止项及 hook 权限：

```bash
python3 skills/env-to-zhongjing-poc/scripts/validate_deliverables.py \
  --bundle-root /path/to/environment_bundle \
  --slots /path/to/slots.jsonl \
  --run-healthcheck
```

确认输出满足：
- 找不到任何 warning/error（`0 warning(s)`）；
- 若是接 Web 上传，同时加上 `--export-zip /tmp/bundle.zip` 导出独立压缩包复验。

### 2. 核对“Guide 引用 ↔ Handbooks 一致性”
人工确认：
1. 新增的每个 `handbooks/<action>/SKILL.md` 都在 `docs/ENVIRONMENT_GUIDE.md` 中写出了**精确相对路径** `handbooks/<action>/SKILL.md`；
2. Guide 中写明的参数、环境变量、日志产物路径（如 `$BRAINAFK_ARTIFACT_ROOT/*.log`）与 `handbooks/<action>/scripts/` 的真实输出文件名逐字一致；
3. 如果需要验证 SDK 运行期实际物化产物，在跑一次任务后检查：
   - `<root_dir>/workspaces/.../deploy_runtime/environment_manifest.json` 里的 `"agent_skills"` 数组是否包含你新增的 handbook；
   - `deploy_runtime/agent_skills/` 下是否生成了对应的 wrapper 目录。

### 3. “脏槽救活”与回归测试
如果本次修改涉及服务重启、源码重编或 `scripts/` 钩子，手工对单个测试槽模拟一次异常残留（例如删除槽内可写产物副本、留下陈旧锁文件/脏文件），然后按 SDK 真实顺序执行一次：

```bash
BRAINAFK_ENV_SLOT_JSON=/tmp/one-slot.json \
  /path/to/environment_bundle/scripts/cleanup-slot.sh && \
BRAINAFK_ENV_SLOT_JSON=/tmp/one-slot.json \
  /path/to/environment_bundle/scripts/activate-on-lease.sh && \
BRAINAFK_ENV_SLOT_JSON=/tmp/one-slot.json \
  /path/to/environment_bundle/scripts/healthcheck-on-lease.sh
```

确认 `cleanup -> activate -> healthcheck` 能够**把坏槽救活并输出 healthy**，随后再运行对应示例的 `smoke-test.sh` 或跑一次完整 PoC 任务即可上线。
