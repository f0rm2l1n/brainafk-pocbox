---
name: run-poc
description: 启动当前租用的 QEMU slot，在 guest 中运行已编译的 C PoC。
---

# 运行 PoC

## 目标

启动 `$BRAINAFK_ENV_SLOT_JSON` 指定的 guest，并执行 `compile-poc` 放入该 slot 的静态 ELF。
helper 会等待 guest 运行，随后把完整内核串口日志拉回本地 attempt 产物目录。它只操作当前
租用的 slot。

## 运行

编译步骤成功后执行：

```bash
"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/run-poc/scripts/run-poc.sh"
```

默认运行上限为 600 秒，可通过 `QEMU_TIMEOUT_SECONDS` 调整。helper 会保存以下文件：

- `qemu-serial.log`：guest 的完整内核串口日志，供后续诊断使用。
- `run.stdout.log`：远端启动命令的输出。
- `run-status.txt`：QEMU 的退出码。

这些文件位于 `$BRAINAFK_ARTIFACT_ROOT`。运行结果需要结合完整串口日志判断：确认模块已加载、
guest 已进入 ready 状态，再检查 PoC 对漏洞模块产生的实际行为。
这些是本次 attempt 的本地产物，不写入远端 slot 的临时 `evidence/` 工作目录。

如果运行以退出码 `124` 结束，表示达到运行时限；先查看已保存的日志，再判断 PoC 是否失败。
如果缺少模块加载或 ready 标记，也先从完整日志区分启动问题、PoC 行为和环境问题，不要只凭
helper 的退出码下结论。
