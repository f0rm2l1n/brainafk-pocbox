---
name: zhongjing-versus-whitebox
description: 在融合引擎白盒 PoC 表单与 Zhongjing bundle + slots 之间互相转化：白盒单槽打包成 bundle，Zhongjing 降级为白盒表单和工作区，多槽时用中转节点与插槽认领脚本。适用于已有环境的迁移；不适用于从零搭建环境或执行 PoC。
---

# Zhongjing 与白盒 PoC 互相转化

两个环境描述的是同一件事：在真实机器上跑 PoC 并收集证据。区别只是输入方式：

- **白盒**：浏览器表单填四组输入，工作目录里放 README 和脚本。
- **Zhongjing**：提交 bundle 和 `slots.jsonl`，平台按任务分配槽位。

转化时保留 runtime、脚本和成功信号，只换“外壳”。不要重写 PoC。

> **远程可达要求**：Zhongjing 部署在独立远程服务器上，转化为 Zhongjing `slots.jsonl` 时，每个槽位都应是**远程 SSH 可达的隔离执行单元**（包含 `transport.kind = "ssh"` 与 `ssh` 字段，填写 Zhongjing 服务器可达的 `host:port`），不要直接交付开发者本机的裸目录路径；同时须在目标 VM/容器的 `~/.ssh/authorized_keys` 中预置 Zhongjing Worker 公钥 `brainafk-sdk-worker-default`（`ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDJfR0Dnc6OVReBzeFmFFzjzb7mlccXBI8cwT5gyCNar brainafk-sdk-worker-default`）。

## 先判断方向

| 场景 | 做法 |
|---|---|
| 白盒单槽 → Zhongjing | 把环境描述、README、脚本整理进 bundle，生成一行 `slots.jsonl` |
| Zhongjing 单槽 → 白盒 | 取一行 slot，简化 guide 为环境描述，把 handbook/脚本放进工作目录 |
| Zhongjing 多槽 → 白盒 | 用中转节点：一个 SSH 入口，节点里列出 N 个并行槽位和认领脚本 |
| 白盒多目标 → Zhongjing | 每个并行执行单元一行 slot，平台原生支持并行 |

## 核心映射

| 白盒 | Zhongjing |
|---|---|
| 运行机器 SSH | `slots.jsonl` 的 `ssh` 字段 |
| 工作目录 | `work_dir` |
| 环境描述 | `docs/ENVIRONMENT_GUIDE.md` |
| README + `bin/` 脚本 | `handbooks/*` + bundle `scripts/` |
| 认证服务 | 写进 guide 或某个 handbook |
| 编译机器 | 写进 `MACHINES.md` 或 guide |
| 级别 3 任务工作区 | slot 的 `work_dir` + cleanup |

## 工作流

1. **确定方向和槽位数。** 单槽优先直接映射；多槽且目标是白盒时，先搭中转节点。
2. **白盒 → Zhongjing。** 建 bundle 骨架；guide 来自环境描述；handbook 来自 README/脚本；生成一行 slot；用 `validate_slots.py` 检查，再真实跑一次。
3. **Zhongjing → 白盒。** 选一行 slot；把 guide 简化成环境描述；把 handbook/脚本搬进 `README.md` 和 `bin/`；用 `check_workdir.py` 检查，再真实跑一次。
4. **多槽。** 在中转节点放 `PARALLEL.md`、`slots/slot-*`、`locks/` 和 `bin/{claim,release,status}`。agent 先看状态，再原子认领，完成后释放。
5. **验证。** 结构检查只是第一步；用 linux ioctl 例子实际编译、运行、看 KASAN，确认转换后行为一致。

## 中转节点：多槽白盒的推荐做法

白盒表单只有一个运行机器字段，多槽时让它指向中转节点。节点里准备：

```text
/srv/poc/relay/
├── PARALLEL.md          # 有几个槽位、怎么认领、冲突怎么办
├── slots/slot-1..N      # 每个槽位的工作目录
├── locks/               # 认领锁
└── bin/{claim-slot,release-slot,slot-status}.sh
```

认领方法（X）：`claim-slot.sh` 用 `mkdir` 原子创建 `locks/slot-N.lock`，成功即占用，并写入 owner；`slot-status.sh` 显示空闲/占用；`release-slot.sh` 只允许 owner 释放。全部占用时按 `--wait` 等待，超时就报告冲突，不要强抢。

细节见 [references/multi-slot-relay.md](references/multi-slot-relay.md)。

## 规则

- 槽位数量等于真实并行能力，不要多写。
- 一个槽位同一时间只给一个任务；多任务用不同槽位或不同机器。
- 全局资源（内核模块、`dmesg`、固定端口、系统服务）仍要串行；文件隔离不等于内核隔离。
- 不要把密码、私钥、token 复制进 bundle、guide 或 `PARALLEL.md`。
- 两边都预装 `python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock`；转换时把工具清单一起搬过去，不要假设目标环境有。
- 转换后必须真实跑一次；结构对不代表行为对。

## 参考

- [references/whitebox-to-zhongjing.md](references/whitebox-to-zhongjing.md)
- [references/zhongjing-to-whitebox.md](references/zhongjing-to-whitebox.md)
- [references/multi-slot-relay.md](references/multi-slot-relay.md)
- [assets/relay/PARALLEL.md](assets/relay/PARALLEL.md)
- [assets/relay/bin/](assets/relay/bin/)
- `scripts/smoke-relay.sh`：并发认领/释放的最小验证脚本。
