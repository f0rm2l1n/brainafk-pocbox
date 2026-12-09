# Minimal Local Environment Guide

这是一个最小可用的 Zhongjing/BrainAFK external 环境指南。

## 槽位与边界

- 从 `$BRAINAFK_ENV_SLOT_JSON` 读取本次租用的槽位信息（包含 `slot_id` 与 `work_dir`）。
- 只在当前槽位的 `work_dir` 内编译、运行和写临时文件，不要访问其他槽位。

## 产物要求

- 需要跨任务保留的编译日志、运行日志和证据摘要，统一写入 `$BRAINAFK_ARTIFACT_ROOT`。
