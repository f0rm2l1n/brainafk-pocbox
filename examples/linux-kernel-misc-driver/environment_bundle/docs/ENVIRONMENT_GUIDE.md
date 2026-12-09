# Linux misc ioctl 环境指南

## 环境与 slot

本例由一台 SSH 主机容器托管两个独立 ARM64 QEMU guest。slots.jsonl 每行对应一个 slot；
BrainAFK 每次只租用其中一个，并通过 $BRAINAFK_ENV_SLOT_JSON 提供所选 slot 的信息。
Agent 和 hooks 只操作该 slot。

每个 slot 单独保存 kernel Image、initramfs、模块文件、PoC 目录和运行日志。只读恢复包位于
远端 /srv/pocenv/shared/recovery-assets.tar.xz。两个 guest 使用相同的二进制基线，但各自的
slot 文件独立，释放时由恢复包重建。

SDK handbooks 写入的产物保存在 `$BRAINAFK_ARTIFACT_ROOT`。本地脚本采集的证据默认保存在
`examples/linux-kernel-misc-driver/artifacts/evidence/<slot-id>/`。远端 slot 内的 `evidence/`
目录只作运行工作区，会在 release cleanup 时随 slot 一起重建。

## 目标与日志

guest 运行 Linux 6.6 AArch64 内核并加载 misc ioctl 漏洞模块。Agent 针对
/dev/zhongjing-sec_misc 编写 C PoC，编译为静态 ARM64 ELF 后在 guest 中运行。ioctl ABI 位于
checkout 的 src/zhongjing_sec_vuln_ioctl.h，模块参考源码是 src/vuln_misc.c。

debug-poc 收集完整内核串口日志，结合漏洞报告检查 PoC 执行期间的模块行为。guest 内核启用了
KASAN；如日志出现 KASAN 报告，可查看其中的访问类型、大小和调用栈等诊断信息。

## 执行顺序

1. `handbooks/compile-module/SKILL.md`：（可选）对 `src/vuln_misc.c` 插桩或修改后重编 ARM64 `vuln_misc.ko`，注入当前 slot 的 `mod_in/`。
2. `handbooks/compile-poc/SKILL.md`：使用完整 AArch64 交叉工具链编译静态 ELF，并放入所选 slot 的 `poc_in/`。
3. `handbooks/run-poc/SKILL.md`：启动该 slot 的 guest，guest 自动加载模块（若存在 `mod_in/vuln_misc.ko` 则优先覆盖加载）并运行 `/poc`。
4. `handbooks/debug-poc/SKILL.md`：保存完整串口日志和摘要，按漏洞报告分析结果。

对应 helper 位于 $BRAINAFK_ENV_BUNDLE_ROOT/handbooks/<skill>/scripts/；共享 SSH 函数位于
$BRAINAFK_ENV_BUNDLE_ROOT/lib/ssh-common.sh。guest 是最小 BusyBox rootfs，没有共享库，PoC
必须静态链接。

## 生命周期

- activate hook 是空操作。
- healthcheck 通过 SSH 检查当前 slot 的恢复资产和工作目录是否存在。
- release cleanup 从 SSH 主机侧停止该 slot 的 QEMU；从恢复包校验并重建 kernel、initramfs 和
  模块文件；然后重建 run、healthcheck、evidence、poc_in 和 src 目录，并清理该 slot 的临时文件。

Agent 不负责租约生命周期，也不得访问 inventory 中未租用的 slot。

## Agent 环境变量

- $BRAINAFK_ENV_SLOT_JSON：本次租用的单行 slot JSON。
- $BRAINAFK_ENV_BUNDLE_ROOT：已解包的 bundle 根目录。
- $BRAINAFK_ARTIFACT_ROOT：本地 attempt 产物目录。
- $BRAINAFK_ENV_GUIDE：本文件路径。
