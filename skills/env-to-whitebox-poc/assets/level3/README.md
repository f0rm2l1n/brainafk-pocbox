# __PROJECT__ 白盒 PoC 工作区

先读完本文件再操作。这台机器可能同时跑多个任务，平台不做隔离；本目录的脚本是协作契约。

## 顺序

1. `bin/create-workspace.sh`：在 `work/` 下建唯一任务目录，打印路径。
2. 在这个目录里编译、运行、收集日志。
3. 需要时 `bin/reset-runtime.sh <本次 runtime>`。
4. 结束后 `bin/cleanup-workspace.sh <本次工作区>`。

## 并发与全局资源

- 只用本次的 `work/task-*` 目录；不杀别人的进程，不清理其他任务目录。
- 端口用随机端口或环境变量，不要固定。
- 已加载模块、`dmesg`、固定端口是全局的：加载/绑定前用 `bin/global-lock.sh` 串行。
- `dmesg` 不要 `-c/-C` 清空；用运行前后行数截取本次新增日志。
- 内核 oops/panic 会停掉整台机器上的所有任务；有风险时先报告 owner，不要自行重启。
- 停止进程用 pid 文件，并记录 pid + 启动时间；不要 `pkill` 宽匹配。

## 目录

- `baseline/`：只读，runtime 和样本。
- `work/task-*`：本次任务的唯一可写目录。
- 证据写在任务目录内；清理前复制到任务目录外。

## 脚本

| 脚本 | 作用 |
|---|---|
| `bin/create-workspace.sh` | 建任务目录，复制 baseline |
| `bin/cleanup-workspace.sh` | 只删本次任务目录 |
| `bin/reset-runtime.sh` | 从 baseline 恢复本次 runtime |
| `bin/global-lock.sh` | 串行化模块/端口等全局操作 |
| `bin/healthcheck.sh` | 检查基线、工具链和目录 |

## 重置

```bash
bin/reset-runtime.sh <本次 runtime 目录>
```

返回非零时保留现场并报告，不要继续破坏性操作。不要对 `baseline/` 运行重置。

## 工具

预装 `python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock`；缺少时报告，不要盲目访问外网安装。内网依赖安装通常很慢，优先在镜像里准备。

## 禁止

- 不要 `rm -rf` 整个 `work/` 或别人的目录。
- 不要改系统配置、共享服务或其他项目。
- 不要把密码、私钥、token 写进日志和报告。
