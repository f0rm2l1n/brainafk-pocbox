# Zhongjing → 白盒：单槽降级

Zhongjing 的单槽可以降级成一张白盒表单加一个工作目录。把 bundle 里的平台概念去掉，保留 runtime、命令和成功信号。

## 映射

| Zhongjing | 白盒 |
|---|---|
| 一行 `slots.jsonl` | 运行机器 SSH + 工作目录 |
| `docs/ENVIRONMENT_GUIDE.md` | 环境描述 |
| `handbooks/*` | workdir `README.md` + `bin/` 脚本 |
| bundle `scripts/*` hook | `healthcheck.sh` / `cleanup-workspace.sh` |
| `$BRAINAFK_ENV_*` | `$TASK_DIR` / workdir 路径 |
| 认证服务、额外编译机 | 表单字段或 `MACHINES.md` |

## 步骤

1. 选一行 slot，抄下 `ssh` 和 `work_dir` 到表单。
2. 把 guide 简化成环境描述：删掉租约、slot、hook 等平台概念，保留 runtime 路径、编译/运行命令、成功信号、清理边界和工具清单。
3. 把 handbook 搬进 workdir：`compile-poc` → 编译脚本，`run-poc` → 运行脚本，`debug-poc` → 证据收集；命令里的 `$BRAINAFK_ENV_SLOT_JSON` 换成 `$TASK_DIR`。
4. 把 bundle hook 改成 workdir 脚本：`healthcheck`、`cleanup`、`reset`；lease 相关逻辑删除。
5. 加 `README.md`：工作顺序、并发提醒、工作区规则、重置方法、证据位置、工具清单。
6. 多槽时不要一个表单填多台机器；用中转节点（见 [multi-slot-relay.md](multi-slot-relay.md)）。
7. 校验：`env-to-whitebox-poc/scripts/check_workdir.py` 检查结构；再实际编译、运行、看 KASAN。

如果同目录有 `env-to-whitebox-poc` skill，README、脚本和 form 模板可以直接用它的 `assets/`；没有就按 [multi-slot-relay.md](multi-slot-relay.md) 和上面的结构手写。

## linux ioctl 示例

- slot：`qemu-kasan-slot-1`，`work_dir=/srv/pocenv/slots/qemu-kasan-slot-1`。
- guide 里的 `pocenv-verify/run/healthcheck/cleanup --slot ...` 变成 workdir 里的 `bin/` 脚本；原先的 slot id 由任务目录替代。
- 成功信号保留：`BUG: KASAN: slab-out-of-bounds in zhongjing_sec_vuln_ioctl`。
- 工具：把 `python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`flock`、`timeout` 写进 README；如果目标机器没有，先装好再迁移。

## 工具

转换时最容易丢的是工具。逐项确认目标机器或容器里有：

- `python3`、`jq`、`rg`、`curl`/`wget`、`git`；
- `tar`、`xz`、`gzip`、`unzip`、`file`、`sha256sum`；
- `timeout`、`flock`、`find`、`xargs`、`sed`、`awk`；
- 内核场景：`aarch64-linux-gnu-gcc`、`qemu-system-aarch64`、`cpio`、`binutils`。

内网安装依赖往往很慢；优先在镜像里预装，或在 README 里给出离线源。不要假设源环境有、目标环境也有。
