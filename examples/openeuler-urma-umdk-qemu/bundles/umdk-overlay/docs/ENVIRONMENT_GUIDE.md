# UMDK 用户态与 `ums.ko` 混合验证环境指南

## 环境与 slot

本 bundle 面向 **UMDK（URMA / DLock / URPC / UMS）用户态库、工具与 `ums.ko` 内核模块**的混合验证，与 `bundles/urma-kernel` 共享同一套 openEuler OLK-6.6 ARM64 KASAN QEMU 槽位池（`slots/slots.jsonl`）。

每次任务只租用其中一个 slot，调度器通过 `$BRAINAFK_ENV_SLOT_JSON` 提供所选 slot 的信息（`work_dir`、`shared_dir`、`sdk_dir`）。

## guest 内可用 UMDK 资产与交互对象

guest rootfs 已叠加 UMDK 用户态产物与 `ums.ko`，并加载 `ubcore.ko`、`uburma.ko`、`urma_sim.ko`（暴露 `/dev/uburma/brainafk_urma0`）：

- **用户态工具与库**：`urma_admin`、`urma_ping`、`urma_perftest`、`urma_sample`、`dlock_primary_test`、`dlock_client_test`、`urpc_admin`、`urpc_framework_example`、`umq_example`、`ums_agent`、`ums_run`、`libums-preload.so` 等（位于 `/usr/bin`、`/usr/lib64`）。
- **内核模块**：`ums.ko`、`urma_sim.ko`、`ubcore.ko`、`uburma.ko`。
- **能力边界**：支持 UMDK 用户态控制面工具与 `ums.ko` / `urma_sim.ko` 生命周期及接口交互验证；不支持真实 UDMA 硬件数据面、SVA/DMA 或物理 UB fabric，CAM/ASC 默认为 unsupported。

## 工作流（Handbook 路径）

1. `handbooks/compile-module/SKILL.md`：（可选）针对 `sdk_dir`（`olk_urma_kmod_sdk`）重编或插桩 `ums.ko` / `urma_sim.ko` 等内核模块，放入当前 slot 的 `mod_in/`。
2. `handbooks/ums-clc-handshake/SKILL.md`：（领域状态机手册）当需要触发或模拟 `ums.ko` 服务端/客户端 CLC 握手状态机时阅读，说明 `tcp_have_smc`/`syn_smc` 门控、SMC 实验 TCP 选项、EBCDIC `"UMSR"` eyecatcher 及单机回环对端模拟方法。
3. `handbooks/compile-poc/SKILL.md`：使用 `aarch64-linux-gnu-gcc -static` 编译 C PoC 为静态 ARM64 ELF，放入 `poc_in/poc`。
4. `handbooks/run-poc/SKILL.md`：在当前 slot 的 QEMU guest 中运行 `/poc` 或直接执行 guest 内的 UMDK 命令（如 `run-poc.sh "urma_admin show"`），记录完整串口日志。
5. `handbooks/debug-poc/SKILL.md`：保存串口日志、KASAN 报告与摘要到 `$BRAINAFK_ARTIFACT_ROOT`。

## 成功信号

- 串口日志出现 `BrainAFK URMA PoC initramfs ready`、`ums.ko` / `urma_sim.ko` 加载成功及目标用户态/内核输出；
- 触发内核态缺陷时出现 `BUG: KASAN:` 报告；正常执行结束会出现 `BrainAFK PoC exit status=0`。

## 产物与环境变量

- `$BRAINAFK_ARTIFACT_ROOT`：保存 `compile-module.log`、`compile.log`、`qemu-serial.log`、`evidence-status.txt`
- `$BRAINAFK_ENV_SLOT_JSON`、`$BRAINAFK_ENV_BUNDLE_ROOT`、`$BRAINAFK_ENV_GUIDE`
