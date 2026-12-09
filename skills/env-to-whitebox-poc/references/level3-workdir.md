# 级别 3：工作区契约

目标：多个任务共用一台机器时，agent 自己创建工作区、自己清理、出问题按 README 恢复。平台不做隔离，README 和脚本就是契约。

## 目录

```text
/srv/poc/<project>/
├── README.md
├── baseline/                 # 只读
├── bin/{create,cleanup,reset,global-lock,healthcheck}.sh
└── work/                     # 每任务一个 task-* 子目录
```

## README 必须写

- 工作顺序：读 README → 建任务目录 → 编译/运行/收集证据 → 清理。
- 并发提醒：可能有其他任务；不要杀别人的进程，不要清理 `work/` 下其他目录，不要占固定端口。
- 路径规则：所有写操作只在 `work/<task-id>/`；`baseline/` 只读。
- 重置方法：runtime 坏了运行哪个脚本；脚本做什么、不做什么。
- 证据位置：清理前复制到哪。
- 禁止事项：不要 `rm -rf` 整个目录，不要宽匹配 `pkill`，不要改系统配置。

## 脚本职责

| 脚本 | 职责 |
|---|---|
| `create-workspace.sh` | `mktemp -d` 建唯一目录，复制/链接 baseline，输出路径 |
| `cleanup-workspace.sh` | 校验路径在 `work/` 下，只删该目录 |
| `reset-runtime.sh` | 停止本次 runtime，从 `baseline/runtime` 原子恢复 |
| `global-lock.sh` | 用 `flock` 串行化模块加载、端口等全局操作 |
| `healthcheck.sh` | 检查 baseline、工具链、`work/` 可写和残留 |

停止 runtime 时用 pid 文件；记录 pid + 启动时间，避免 PID 复用。不要只依赖 cmdline：daemon `exec` 后可能丢失 runtime 路径。不要用 `pkill -f "$runtime"`，脚本自身也会匹配。

`healthcheck.sh` 应检查 `python3`、`jq` 等必需工具，并对 `rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock` 等推荐工具给出警告。内网安装依赖慢，优先预装。

## 全局资源

文件隔离不等于内核隔离：

- 已加载模块、`dmesg`、固定端口、系统服务是全局的；加载/卸载和端口绑定要串行。
- 内核 oops/panic 会停掉整台机器上的所有任务；panic 风险高时改用级别 2 的独立 VM。
- 不要 `dmesg -c/-C` 清空；用运行前后行数截取本次新增日志。
- 需要 root 才能加载模块时：隔离容器内可以直接用 root；共享机器用预置的窄权限 wrapper + 精确 sudoers，不要把 root 密码或宽泛 sudo 给 agent。

## 校验

`scripts/check_workdir.py <workdir>` 检查 README、baseline、脚本、可执行位和明显危险模式。结构检查不等于逻辑正确；仍要在真实机器上演练 create → start → reset → cleanup。
