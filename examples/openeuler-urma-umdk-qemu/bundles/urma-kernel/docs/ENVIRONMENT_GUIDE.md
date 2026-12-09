# openEuler 6.6 URMA 内核态验证环境指南

## 环境与 slot

本 bundle 面向 **openEuler OLK-6.6 ARM64 KASAN 内核态 URMA 驱动** 验证（与 `bundles/umdk-overlay` 共享同一套隔离 QEMU 槽位池 `slots/slots.jsonl`）。

每次任务只租用其中一个 slot，调度器通过 `$BRAINAFK_ENV_SLOT_JSON` 提供所选 slot 的信息（含 `work_dir`、`shared_dir`、`sdk_dir`）。Agent 和 handbooks 只操作该 slot 的 `work_dir`。

每个 slot 拥有独立的：
- `runtime/Image` 与 `runtime/rootfs.cpio`（只读基线）
- `modules/*.ko`（包含 `ubcore.ko`、`uburma.ko`、`udma.ko`、`ipourma.ko`、`urma_sim.ko` 等）
- `mod_in/`：自定义/插桩编译的新 `.ko` 覆盖目录
- `poc_in/`：静态编译的用户态 ARM64 PoC 二进制（挂载为 guest `/poc`）
- `run/`：`qemu-serial.log`、`rootfs-poc.cpio`、`run.exit`

## 目标与设备边界

guest 启动后会自动按依赖顺序加载 URMA 内核模块并加载 `urma_sim.ko`，暴露设备节点 `/dev/uburma/brainafk_urma0` 与 debugfs `/sys/kernel/debug/brainafk_urma_sim/`。

- **支持能力**：设备发现、属性/状态查询、ucontext 分配释放、基础 JFC 生命周期、内核模块插桩重编（`olk_urma_kmod_sdk`）以及 KASAN 内存安全诊断。
- **不支持能力**：真实 UDMA 硬件数据面、SVA/UMMU 硬件事务或物理 UB fabric 对端通信。

## 工作流（Handbook 路径）

1. `handbooks/compile-module/SKILL.md`：（可选）修改或插桩 `urma_sim.c`（或其他内核模块源码），针对 `sdk_dir` 编译 `.ko` 并放入当前 slot 的 `mod_in/`。
2. `handbooks/compile-poc/SKILL.md`：使用 `aarch64-linux-gnu-gcc -static` 编译 C PoC 为静态 ARM64 ELF，放入 `poc_in/poc`。
3. `handbooks/run-poc/SKILL.md`：将当前 slot 的 `mod_in/*.ko` 与 `poc_in/poc` 打包进临时 `rootfs-poc.cpio`，启动 QEMU 收集完整串口日志。
4. `handbooks/debug-poc/SKILL.md`：提取退出码、`KASAN` 告警与完整串口日志到 `$BRAINAFK_ARTIFACT_ROOT`。

## 成功信号

- 串口日志出现 `BrainAFK URMA PoC initramfs ready`、`insmod /lib/modules/urma_sim.ko` 以及 `/dev/uburma/brainafk_urma0`。
- 若触发内核缺陷，串口日志出现 `BUG: KASAN:` 报告；正常执行结束会出现 `BrainAFK PoC exit status=0`。

## 产物与环境变量

- 产物目录：`$BRAINAFK_ARTIFACT_ROOT`（保存 `compile-module.log`、`compile.log`、`qemu-serial.log`、`evidence-status.txt`）
- `$BRAINAFK_ENV_SLOT_JSON`、`$BRAINAFK_ENV_BUNDLE_ROOT`、`$BRAINAFK_ENV_GUIDE`
