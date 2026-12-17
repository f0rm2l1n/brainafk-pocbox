# 环境维护与能力增强指南

把环境从“能连上”改到“好用、稳定、Agent 一跑就对”，靠的就是持续维护和打磨 `environment_bundle`。

这篇文章不讲枯燥的参数规范（`bundle.yaml` 和目录格式细节统一拆到了 [bundle 格式规范](BUNDLE_FORMAT_SPEC.md)），只讲清楚一件事：**实际业务里环境不好用时，应该从哪几个地方下手改进？**

---

## 先说核心思路：Agent 为什么在你的环境里“跑不动”？

从我们自己的几个案例复盘来看，环境搭好了但 PoC / 修复跑得不顺，90% 是下面这四种情况之一：

1. **Agent 不懂你这个组件的“前置规矩”**——代码里的某个协议开关、状态机门控或者硬件模拟器条件，Agent 光靠翻业务函数根本猜不到，在里面瞎试几十轮超时。
2. **环境是个黑盒“只读成品”**——只给编译好的 `.so` / `.ko`，不给源码修改和重编入口。Agent 想插一行打印看执行流都做不到，修复补丁更没办法验证。
3. **跑脏一次，全池崩溃**——上次任务留了个残留进程、锁文件或者把工作区删缺了个文件，下个任务进来 `healthcheck` 直接报错，最后提示“所有 external slots 均不可用”。
4. **所有东西混在一本大说明书里**——同一个环境既能测内核又能测用户态，指南写得又长又杂，Agent 抓不住当前任务该用哪部分能力。

下面按仓库里现成的 [`civetweb-shared-lib`](../examples/civetweb-shared-lib/README.md) 和 [`openeuler-urma-umdk-qemu`](../examples/openeuler-urma-umdk-qemu/README.md) 两个案例，对应给出 **4 个最有效的增强动作**。

---

## 改进一：把“踩过的坑和状态机规矩”写成专门的 Skill

这是最值钱、最见效的改进方式。不要指望 Agent 每次都靠自己反汇编、搜内核源码去摸索你的协议入口；**你人工验证时踩过一次坑，就把它写进 `handbooks/<名字>/SKILL.md` 固化下来。**

### 真实案例：`umdk-overlay` 新增 [`ums-clc-handshake`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/ums-clc-handshake/SKILL.md)

在测 `ums.ko` 服务端握手问题时，普通 TCP 连过去根本进不到 `ums_clc_wait_msg()`：
- 内核里 `ums.ko` 启动后会打开 `tcp_have_smc` 开关，只有 `SYN` 包里带了特定的 SMC 实验 TCP 选项，连接才会走 CLC 解析，否则默默回退成普通 TCP；
- 而且在单机 loopback 的 QEMU 里，直接发原始 TCP 包会被本机内核自动回 `RST` 杀掉连接，必须给假对端 IP 配一条经 `lo` 的路由。

没有经验提示时，Agent 要花几十步去反汇编 `ums.ko`、翻 `tcp_minisocks` 才会发现这些前提。于是我们直接在 `umdk-overlay/handbooks/` 下加了一个领域知识 Skill（[`ums-clc-handshake/SKILL.md`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/ums-clc-handshake/SKILL.md)），把这 4 条“行话”直接告诉它：
1. 怎么加载 `ums.ko` 和拉起 `lo` / 配非本地源 IP 路由防止本机回 `RST`；
2. 怎么在 `SYN` 里塞 SMC 实验 TCP 选项过 `syn_smc` 门控；
3. CLC 报文的 EBCDIC `"UMSR"` 头和几种消息类型码；
4. `AF_SMC` 与 `TCP_ULP "ums"` 两种监听写法。

**同理可推**：测 URMA（`/dev/uburma/brainafk_urma0`）时，很多 ioctl 必须严格按 `ALLOC_UCONTEXT -> CREATE_JFC -> REARM_JFC/DESTROY_JFC` 的顺序建好对象才能往下走。把这条对象状态机链条和 `urma_sim.c` 里的容量上限写成一个小 Skill，Agent 就能直接打进深层逻辑，不用卡在 `EINVAL`。

### 动手加新 Skill 时记住两句提醒
1. **光放到 `handbooks/` 里还不够，必须在 `ENVIRONMENT_GUIDE.md` 里点名引用它**（比如写进工作流第几步，说明什么场景下去看它），否则平台生成的受限 wrapper 会禁止 Agent 调用。
2. **`SKILL.md` 顶部的 `description` 写短点、别用 `<` 和 `>`**——平台会在后面拼一段路径限制，拼完超长会被静默跳过（具体规则见 [bundle 格式规范](BUNDLE_FORMAT_SPEC.md#3-handbooksskill-nameskillmd-格式与加载规则)）。

---

## 改进二：给环境加上“源码修改 + 重编”能力

如果环境里只有编译好的成品，Agent 遇到复杂分支就只能黑盒瞎猜，拿到修复（Repair）场景也只能干改代码、无法跑回归。

**做法**：参照 [`civetweb-shared-lib`](../examples/civetweb-shared-lib/environment_bundle/docs/ENVIRONMENT_GUIDE.md) 的 [`handbooks/compile-lib/`](../examples/civetweb-shared-lib/environment_bundle/handbooks/compile-lib/SKILL.md) 或 [`openeuler-urma-umdk-qemu`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md) 的 [`handbooks/compile-module/`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/handbooks/compile-module/SKILL.md)：
1. 每个 slot 里留一份只属于它自己的**可写源码副本**（如 `work_dir/src/`），同时在只读共享区保留一份**干净基线**（`shared_dir/`）。
2. 提供一个专门的重编 handbook（`compile-lib` / `compile-module`），固定好编译宏、Sanitizer（如 `-fsanitize=address`）或内核 Kbuild SDK 路径（`olk_urma_kmod_sdk`），把日志写到 `$BRAINAFK_ARTIFACT_ROOT/`。
3. 在 `ENVIRONMENT_GUIDE.md` 里明确告诉 Agent：“*你可以先在当前 slot 改源码插桩重编，或者打完补丁后重编回归，不用怕搞坏原仓库。*”

---

## 改进三：让 `cleanup` 和 `activate` 学会“救活坏槽”，别让 `healthcheck` 瞎报错

平台调度一个外部 slot 的顺序是：
**先跑 `cleanup` → 再跑 `activate` → 最后跑 `healthcheck`。**

只有最后一步 `healthcheck` 返回非 0 时，平台才会认定“这个槽位坏了”，所有槽位都失败就会报**“所有 external slots 均不可用”**。

很多环境一上线就动不动全池不可用，通常就是把这三者的分工写反了：
- **错误做法**：`healthcheck` 查得特别死（比如发现残留锁文件、残留日志、或者工作目录缺了个可再生的 `.so`/`.ko` 就直接退出报错），而 `cleanup` 只删文件不杀进程、`activate` 几乎什么都不做。
- **正确口径（三者配合把槽位救活）**：
  1. **`cleanup-slot.sh`（彻底清场 + 还原基线）**：按当前 slot 的 `work_dir` 精确杀掉残留进程（如没退干净的 `poc` 或 `qemu`），清掉残留锁和临时目录，把被插桩改乱的源码和产物从只读 `shared_dir` 重新拷回原样；单步清理允许 `|| true`，别因为一个临时文件不存在就中断后面的还原。
  2. **`activate-on-lease.sh`（缺啥补啥 + 拉起服务）**：每次用前兜底检查——如果 `work_dir` 缺了基线文件或目录，自动从 `shared_dir` 补齐；如果锁文件已经没人占着，顺手删掉；需要容器/后台服务/SSH 就绪的，在这里拉起来。
  3. **`healthcheck-on-lease.sh`（只查真正救不活的硬条件）**：只确认三件事——`slot_id`/SSH 通不通、只读基线和关键编译器/QEMU 在不在、`work_dir` 能不能写。只要能靠 `cleanup` 和 `activate` 救回来的状态，都不要在 `healthcheck` 里卡死。

（可以直接对照仓库里改好后的两个例子脚本：[`civetweb-shared-lib/environment_bundle/scripts/`](../examples/civetweb-shared-lib/environment_bundle/scripts/) 和 [`umdk-overlay/scripts/`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/scripts/)。）

---

## 改进四：同一套底层环境，按使用视角拆出多份 Bundle

一套底层设备（比如带了内核模块、仿真器、用户态工具链的 QEMU 或容器集群），不同任务关注的重点往往不一样：
- 查内核 URMA 驱动的问题时，需要 Agent 盯着 `ubcore.ko`/`urma_sim.ko`、`/dev/uburma/brainafk_urma0` 和 KASAN 日志；
- 查 UMDK 用户态工具或 `ums.ko` 时，需要 Agent 知道 guest 里有哪些现成 CLI 工具（`urma_admin`、`ums_agent`、`libums-preload.so`）以及怎么跑起混合环境。

**不要把两套互不相关的指南全塞进一份文档**。可以参考 [`examples/openeuler-urma-umdk-qemu/`](../examples/openeuler-urma-umdk-qemu/README.md) 的做法：
- 底层 `slots/slots.jsonl` 和 `artifacts/shared/` 只维护一份；
- 上层拆出 [`bundles/urma-kernel/`](../examples/openeuler-urma-umdk-qemu/bundles/urma-kernel/docs/ENVIRONMENT_GUIDE.md) 和 [`bundles/umdk-overlay/`](../examples/openeuler-urma-umdk-qemu/bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md) 两套独立 Bundle，按当前要测的组件挑选对应那份提交即可。

---

## 每次改完后的 3 分钟自检

改完 `handbooks/`、`ENVIRONMENT_GUIDE.md` 或钩子脚本后，按下面顺序过一遍再交付：

1. **跑格式与健康检查校验器**：确认新加的 skill 没被静默跳过、格式与权限都没问题：
   ```bash
   python3 skills/env-to-zhongjing-poc/scripts/validate_deliverables.py \
     --bundle-root /path/to/environment_bundle \
     --slots /path/to/slots.jsonl \
     --run-healthcheck
   ```
2. **人工核对 Guide 引用**：确认 `ENVIRONMENT_GUIDE.md` 里确实写上了新 skill 的相对路径，且提到的命令、日志文件名和脚本真实输出一致。
3. **故意搞脏一个槽位测“救活”**：删掉 `work_dir` 里的可写副本、塞一个陈旧锁文件，按 `cleanup -> activate -> healthcheck` 顺序跑一遍，确认能自动修复并返回健康状态。
