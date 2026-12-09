# 漏洞报告：openEuler URMA 内核子系统（`urma_sim` / `ubcore` / `uburma`）验证示例

## 摘要

本报告用于演示在 openEuler 6.6 ARM64 KASAN QEMU 环境中对 URMA 内核驱动与 `/dev/uburma/brainafk_urma0` 字符设备进行动态验证与内核模块插桩。

目标环境加载了 openEuler URMA 核心模块（`ubcore.ko`、`uburma.ko`、`udma.ko`、`ipourma.ko` 等）以及可重编的 `urma_sim.ko` 设备模拟驱动（源码位于 `runtime/simulator/urma_sim.c`）。

## 验证入口

- 内核模块：`urma_sim.ko`、`ubcore.ko`、`uburma.ko`
- 用户态设备节点：`/dev/uburma/brainafk_urma0`
- 调试接口：`/sys/kernel/debug/brainafk_urma_sim/`

## 预期现象

在启用 KASAN 的 ARM64 guest 中：
1. `ubcore`、`uburma`、`urma_sim` 成功加载并暴露 `/dev/uburma/brainafk_urma0`；
2. 静态编译的 ARM64 用户态 PoC 可以打开并交互该设备节点，或触发插桩后的内核日志与 KASAN 诊断输出。
