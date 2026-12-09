---
name: __ACTION_NAME__
description: __一句话说明这个 skill 做什么，以及什么时候使用。控制在 500 字符以内，不要包含 < 或 >。__
---

# __ACTION_TITLE__

> 模板：复制后替换 `__...__` 占位符。平台会追加使用限制文本，拼接后总长度上限 1024；建议原始 `description` 控制在 500 字符以内、不包含 `<` 或 `>`、且 frontmatter 仅使用 `name`/`description`/`license`/`allowed-tools`/`metadata`，否则该 handbook 会被静默跳过。

## 目标

说明这个动作要完成什么，以及它只作用于当前槽位。

## 前置条件

- 已分配 `$BRAINAFK_ENV_SLOT_JSON`。
- `$BRAINAFK_ENV_BUNDLE_ROOT` 指向本 bundle。
- 需要的前一步已经完成（例如已编译）。

## 执行

给出一条可直接复制执行的命令。命令里的路径必须来自环境变量，不要写死主机、端口或槽位号。

```bash
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/__ACTION_NAME__/scripts/__SCRIPT__"
```

如果命令有参数，在这里说明参数含义和顺序。

## 结果

- 成功时输出什么；
- 产物写到哪里（优先 `$BRAINAFK_ARTIFACT_ROOT`）；
- 退出码的含义。

## 失败时

区分三类问题，并给出下一步：

- 环境问题：资产缺失、工具链不可用、槽位连不上；
- 输入问题：源文件、头文件或参数不对；
- 目标行为：PoC 没有触发预期结果。

不要只凭退出码下结论，优先看完整日志。
