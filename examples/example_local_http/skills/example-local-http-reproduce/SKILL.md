---
name: example-local-http-reproduce
description: 仅在 example_local_http guided variant 的 PoC 或 repair 回归验证任务中使用，用于构造并验证示例 HTTP 请求。
---

# Reproduce Example HTTP Request

## 适用范围

只适用于 `example_local_http` 的 `guided` variant。这个示例不对应真实漏洞。

## 步骤

1. 先读取 `$BRAINAFK_ENV_GUIDE`，取得当前 runtime 的 loopback 服务地址。
2. 请求 `/health`，确认响应为 `{"status":"ok"}`。
3. 请求 `/echo?message=pocbox`，确认 JSON 中的 `message` 保持为 `pocbox`。
4. 把请求、响应和退出状态写入 `$BRAINAFK_ARTIFACT_ROOT`。

不要猜测固定端口，也不要访问非 loopback 地址。
