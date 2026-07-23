---
name: example-local-http-collect-evidence
description: 仅在 example_local_http guided variant 的 PoC 或 repair 回归验证任务中使用，用于整理 HTTP 请求、响应和服务日志证据。
---

# Collect Example HTTP Evidence

## 适用范围

只适用于 `example_local_http` 的 `guided` variant。这个示例不对应真实漏洞。

## 步骤

1. 将完整请求 URL、方法和参数保存到 `$BRAINAFK_ARTIFACT_ROOT/request.txt`。
2. 将原始响应保存到 `$BRAINAFK_ARTIFACT_ROOT/response.json`。
3. 如果 Environment Guide 给出了服务日志路径，将相关日志复制到
   `$BRAINAFK_ARTIFACT_ROOT/service.log`。
4. 写一份 `evidence-index.txt`，列出实际存在的证据文件及其用途。

不要伪造缺失日志；缺失项应在证据索引中明确记录。
