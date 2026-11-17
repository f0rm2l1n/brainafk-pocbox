# Linux misc ioctl 环境指南

## 环境模型

本 bundle 对应一台 SSH 主机和两个独立可租用的 ARM64 QEMU guest。`slots.jsonl` 每行描述一个
slot：两个 slot 共用只读内核、rootfs 模板和模块，各自拥有工作 rootfs、PoC 目录及串口日志。
这套拓扑用于演示双环境调度；真机接入时，每行可改为一台真实设备的连接与工作区信息。

BrainAFK 每次只把当前租约写入 `$BRAINAFK_ENV_SLOT_JSON`。Agent 和 hooks 必须只操作该 JSON
指定的 slot，不得遍历或清理 inventory 中的其他 slot。

## 目标与证据

guest 运行 Linux 6.6 AArch64 内核，启用内核 KASAN，并自动加载 misc ioctl 模块。Agent 需要针对
`/dev/zhongjing-sec_misc` 编写 userspace C PoC，编译为静态 ARM64 ELF，再由 guest 执行。模块 ABI
见 checkout 中的 `src/zhongjing_sec_vuln_ioctl.h`；目标源码 `src/vuln_misc.c` 仅供分析。

成功复现的证据是串口日志中的 `BUG: KASAN:` 及其访问类型、大小和调用栈。环境保证 guest 与
模块可运行，不保证任意 PoC 都能触发问题。

这里的信号是**内核 KASAN**，不是用户态 ASAN：`-fsanitize=address` 插桩普通用户态程序；KASAN
插桩内核和模块。C PoC 编译成 ELF，但不用 ASAN 编译，因为要观察的是模块中的内存错误。

## 运行步骤

按三个 handbook 顺序操作：

1. `compile-poc`：校验租用 slot，用完整 AArch64 交叉工具链编译静态 PoC 并放入该 slot 的
   `poc_in/`。
2. `run-poc`：启动该 slot 的 QEMU guest，guest 自动装载模块并运行 `/poc`。
3. `debug-poc`：读取串口日志，提取 KASAN 状态和证据。

编译入口是 `$BRAINAFK_ENV_BUNDLE_ROOT/scripts/ssh-build.sh`。guest 是最小 BusyBox rootfs，没有
共享库，PoC 必须静态链接。其他 SSH 文件传输与执行 helper 位于同目录。

## 交给 Agent 的路径

- `$BRAINAFK_ENV_SLOT_JSON`：本次租用的单行 slot JSON。
- `$BRAINAFK_ENV_BUNDLE_ROOT`：已解包的 bundle 根目录。
- `$BRAINAFK_ARTIFACT_ROOT`：本地 attempt 产物目录。
- `$BRAINAFK_ENV_GUIDE`：本文件路径。

`bundle.yaml` 注册的 lease hooks 会在使用前清理并检查所选 slot，在释放时停止该 slot 并恢复干净
rootfs。Agent 不负责管理租约，也不应操作其他 slot。
