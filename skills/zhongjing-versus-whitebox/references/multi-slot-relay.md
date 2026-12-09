# 多槽白盒：中转节点

白盒表单只有一个运行机器字段。Zhongjing 有多个 slot 时，让这个字段指向一台**中转节点**：

- 节点本身是唯一 SSH 入口；
- `PARALLEL.md` 说明有几个并行槽位、怎么认领、冲突怎么办；
- `slots/slot-1..N` 是每个槽位的工作目录；
- `locks/` 保存认领状态；
- `bin/{claim-slot,release-slot,slot-status}.sh` 提供原子认领。

## 目录

```text
/srv/poc/relay/
├── PARALLEL.md
├── slots/
│   ├── slot-1/
│   └── slot-2/
├── locks/                 # 运行时生成
└── bin/
    ├── claim-slot.sh
    ├── release-slot.sh
    └── slot-status.sh
```

初始化时为每个槽位建 `slots/slot-N`；runtime 基线放到只读的 `shared/` 或各 slot 的只读副本。

## 认领方法（X）

`claim-slot.sh` 对每个 `slots/slot-*` 尝试 `mkdir locks/<slot>.lock`。`mkdir` 是原子的，成功即占用；失败说明别人已占。成功后写入 `owner`、`pid`、`since`，输出槽位路径。

```text
agent 进入中转节点
  → bin/slot-status.sh          # 看空闲/占用
  → bin/claim-slot.sh --wait 60 # 原子认领，全部占用则等待
  → 在输出的 slot 目录里工作
  → 清理自己的产物
  → bin/release-slot.sh slot-2
```

如果全部占用且等待超时：报告冲突，不要强抢或删除别人的锁。锁残留时 `slot-status.sh` 会显示 owner 和占用时长；由 owner 或人工用 `--force` 释放。

claim 只负责占坑。准备槽位（建任务子目录、复制 baseline）是独立的下一步，建议写成 `prepare-slot.sh`，由 README 指导 agent 执行。

认领成功后先检查槽位目录是否有上次残留；有就按 README 清理或报告，不要直接覆盖。

## 白盒表单怎么填

- 运行机器：中转节点 SSH。
- 工作目录：`/srv/poc/relay`。
- 环境描述：

```text
先读 /srv/poc/relay/PARALLEL.md。
运行 bin/slot-status.sh 查看空闲槽位；用 bin/claim-slot.sh --wait 60 认领。
只在认领到的 slots/slot-* 目录里工作。
完成后清理自己的产物并运行 bin/release-slot.sh <slot>。
其他槽位可能有任务在跑：不要杀别人的进程，不要清理别人的目录。
```

## Zhongjing ↔ 白盒

- **Zhongjing → 白盒**：每个 slot 映射成 relay 的一个 `slots/slot-*`；guide/handbook 放到 relay 共享目录；agent 先认领再工作。
- **白盒 → Zhongjing**：relay 的每个 slot 映射成一行 `slots.jsonl`；平台会按任务分配，不再需要 claim 脚本。
- 单槽不需要中转节点，直接映射即可。

## 冲突与全局资源

- 认领只解决“目录/槽位”冲突，不解决内核模块、`dmesg`、固定端口等全局资源；这些仍需 `global-lock` 或独立 VM。
- 内核 panic 会停掉中转节点上所有槽位的任务；风险高时每个槽位用独立 VM。
- 一个槽位同一时间只给一个任务；不要把同一路径写进两行 slot。

## 工具

中转节点和每个槽位都应预装 `python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock`，以及 runtime 需要的编译/运行工具。内网安装依赖通常很慢，优先预装。
