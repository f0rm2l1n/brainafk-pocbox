# 漏洞报告：UMDK（`urma_admin` / `dlock` / `urpc` / `ums.ko`）混合环境验证示例

## 摘要

本报告用于演示在 openEuler 6.6 ARM64 KASAN QEMU 混合环境中对 **UMDK 用户态库/工具与 `ums.ko` 内核模块**进行动态验证。

guest initramfs 中已集成从 UMDK 源码构建的完整用户态组件（`urma_admin`、`urma_ping`、`urma_perftest`、`dlock_primary_test`、`urpc_admin`、`ums_agent`、`libums-preload.so` 等）以及匹配当前内核 ABI 的 `ums.ko` 模块，并配合 `ubcore.ko` / `uburma.ko` / `urma_sim.ko` 提供 `/dev/uburma/brainafk_urma0` 设备上下文。

## 验证入口

- 用户态工具与库：`/usr/bin/{urma_admin,urma_ping,urpc_admin,ums_agent,...}`、`/usr/lib64/lib*.so`
- 内核模块：`ums.ko`、`ubcore.ko`、`uburma.ko`、`urma_sim.ko`
- 设备节点：`/dev/uburma/brainafk_urma0`

## 预期现象

1. guest 启动后 `ums.ko` 与 URMA 模块全部就绪；
2. 既可以直接在 guest 中运行/测试 UMDK 用户态工具与自定义 C PoC，也可以针对 `olk_urma_kmod_sdk` 重编/插桩 `ums.ko` 或 `urma_sim.ko` 并注入验证。
