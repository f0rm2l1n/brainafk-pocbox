---
name: debug-poc
description: 收集并分析当前租用 slot 的完整内核串口日志。
---

# 诊断 PoC

## 目标

收集当前租用 slot 的完整内核串口日志，根据漏洞报告检查 PoC 执行期间的模块行为。目标内核启用
KASAN；如日志出现 KASAN 报告，查看其中的访问类型、大小和调用栈，作为模块诊断信息。

## 收集日志

运行收集 helper：

```bash
"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/debug-poc/scripts/collect-evidence.sh"
```

helper 从所选 slot 拉取完整的 `qemu-serial.log`，计算 SHA-256，并生成状态摘要。产物保存在
`$BRAINAFK_ARTIFACT_ROOT`，该目录属于当前 task attempt，独立于会在 release cleanup 时重建的远端
slot 工作目录：

- `qemu-serial.log`：完整串口日志，是分析的主要依据。
- `evidence-index.txt`：日志文件的 SHA-256。
- `evidence-status.txt`：模块加载、guest ready 和是否检测到 KASAN 报告的标记。

## 分析结果

状态摘要列出 helper 在日志中找到的标记。阅读完整日志，结合报告检查模块行为、调用结果和内核状态。

| 摘要标记 | 分析方向 |
| --- | --- |
| `module=yes`、`ready=yes` | 检查 PoC 执行期间的完整日志，并与漏洞报告中的行为对照。 |
| `kasan=yes` | 查看 KASAN 报告中的访问信息和调用栈，结合 PoC 行为分析。 |
| `module=no` 或 `ready=no` | 先检查启动、模块加载和 PoC 执行过程，再判断是否得到有效结果。 |
