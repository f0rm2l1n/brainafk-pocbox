# 并行节点

本节点有 2 个并行槽位：`slot-1`、`slot-2`。一个槽位同一时间只给一个任务。

## 开始前

```bash
bin/slot-status.sh          # 看空闲/占用
SLOT_JSON="$(bin/claim-slot.sh --wait 60)"
eval "$SLOT_JSON"           # 得到 slot=... workdir=...
cd "$workdir"
```

认领失败（全部占用且等待超时）时，报告冲突，不要强抢或删除别人的锁。

认领成功后先检查槽位目录：`ls -la "$workdir"`。如果发现上次任务的残留，按 README 清理或报告，不要直接覆盖。

如果槽位需要额外准备（建任务子目录、复制 baseline），在认领后运行你的 `prepare-slot.sh`。

## 工作区

- `slots/<slot>/` 是本次任务的唯一可写目录。
- 共享的 runtime/脚本放在 `shared/` 或 `baseline/`，只读。
- 证据在清理前复制到 `slots/<slot>/` 之外由你指定的位置。

## 结束

```bash
# 先清理自己的产物和进程
bin/release-slot.sh "$slot"
```

只释放自己的槽位；不要释放别人的。锁残留时 `bin/slot-status.sh` 会显示 owner，由 owner 或人工用 `--force` 处理。

## 并发与全局资源

- 不要杀不是自己启动的进程，不要清理其他 `slots/*`。
- 端口用随机端口或环境变量。
- 内核模块、`dmesg`、固定端口是全局资源，加载/绑定前用共享锁串行。
- 内核 panic 会停掉整台节点上的所有任务；风险高时每个槽位用独立 VM。

## 工具

节点和槽位应预装：`python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock`，以及 runtime 需要的编译/运行工具。内网安装依赖慢，优先预装。
