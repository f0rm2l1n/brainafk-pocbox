# __ENVIRONMENT_NAME__ 环境指南

这份指南是 agent 进入任务后读取的第一份文件。把下面每一节替换成实际内容，删除不适用的行。

## 环境是什么

用两三句话说明：目标是什么、运行在哪里、被验证的对象是什么。

- 目标项目：__PROJECT__
- 执行位置：__HOST_OR_BOARD__
- 验证对象：__KERNEL_MODULE_OR_SERVICE__

## 槽位与边界

- 本次任务只允许操作 `$BRAINAFK_ENV_SLOT_JSON` 指向的槽位。
- 远程接入：通过 `$BRAINAFK_ENV_SLOT_JSON` 中的 `ssh` 信息连接目标隔离环境（不要直接依赖本地宿主机路径，也不要在指南中暴露宿主机 Docker）。
- 不要访问 inventory 中的其他槽位，也不要修改共享基线。
- 槽位工作目录：`__WORK_DIR__`
- 共享只读资产：`__SHARED_DIR__`

## 工作流

1. `handbooks/__BUILD_SKILL__/SKILL.md`：编译或准备测试输入。
2. `handbooks/__RUN_SKILL__/SKILL.md`：在槽位中执行。
3. `handbooks/__DEBUG_SKILL__/SKILL.md`：收集日志并判断结果。

必须在这里明确写出每个 `handbooks/<name>/SKILL.md` 的相对路径，否则平台物化出的受限 skill wrapper 不会被使用。

## 成功信号

明确写出日志里出现什么才算成功，例如：

- `module inserted`
- `guest ready`
- 目标进程退出码为 0
- 出现预期的崩溃/告警类型

同时写清楚哪些现象说明是环境问题，而不是 PoC 问题。

## 产物

- 编译日志：`$BRAINAFK_ARTIFACT_ROOT/compile.log`
- 运行日志：`$BRAINAFK_ARTIFACT_ROOT/run.log`
- 证据摘要：`$BRAINAFK_ARTIFACT_ROOT/evidence-status.txt`

远端槽位里的临时目录会在下一次领取时重建；需要保留的内容必须在任务结束前复制到 `$BRAINAFK_ARTIFACT_ROOT`。

## 生命周期

- `activate_on_lease`：__ACTIVATE_BEHAVIOR__
- `healthcheck_on_lease`：__HEALTHCHECK_BEHAVIOR__
- `cleanup_on_release`：__CLEANUP_BEHAVIOR__

## 禁止事项

- 不要访问其他槽位或宿主机 home。
- 不要修改只读基线。
- 不要启动超出超时限制的常驻进程。
- 不要在 skill 或命令行里写入密钥。
