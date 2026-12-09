# 白盒 → Zhongjing：单槽打包

白盒单槽升级为 Zhongjing，本质是把表单里的四组输入和 workdir 里的文档/脚本整理进 bundle。runtime、命令和成功信号不变。

## 映射

| 白盒 | Zhongjing |
|---|---|
| 运行机器 SSH | `slots.jsonl` 的 `ssh` |
| 工作目录 | `work_dir` |
| 环境描述 | `docs/ENVIRONMENT_GUIDE.md` |
| README + `bin/` | `handbooks/*/SKILL.md` + bundle `scripts/` |
| 认证服务 | guide 或一个 handbook |
| 编译机器 | `MACHINES.md` 或 guide |
| `create/cleanup/reset` | slot 的 run/cleanup 命令 |

## 步骤

1. 建骨架：

   ```text
   project/
   ├── environment_bundle/
   │   ├── bundle.yaml
   │   ├── docs/ENVIRONMENT_GUIDE.md
   │   ├── handbooks/{compile-poc,run-poc,debug-poc}/
   │   ├── lib/
   │   └── scripts/{activate-on-lease,healthcheck-on-lease,cleanup-slot}.sh
   └── slots/slots.jsonl
   ```

2. 写 guide：把环境描述改成“slot 视角”，写清 runtime、编译、运行、成功信号、清理边界，以及**环境里预装了什么工具**（python3、jq、rg、curl、tar、xz、file、flock、timeout 等）。
3. 拆 handbook：把 workdir 的 README 和脚本拆成编译、运行、收集证据三个动作；命令里的任务目录改成 `$BRAINAFK_ENV_SLOT_JSON` 指向的 `work_dir`。
4. 写 hook：`activate` 空操作或启动常驻服务；`healthcheck` 检查 runtime、工具链和目录；`cleanup` 停止本次进程并重建 slot 工作目录。
5. 生成 slot 行：SSH 来自表单，`work_dir` 来自表单；build/run/healthcheck/cleanup 指向你的命令；认证和额外编译机写进 `MACHINES.md` 或 guide。
6. 校验并真跑：用 `env-to-zhongjing-poc/scripts/validate_deliverables.py` 检查 bundle + slots 契约并导出独立的 `bundle.zip` 和 `slots.jsonl`；再实际编译、运行、看 KASAN。

如果同目录有 `env-to-zhongjing-poc` skill，`bundle.yaml`、handbook 和 slot 行模板可以直接用它的 `assets/`；没有就按上面的结构手写。

## linux ioctl 示例

```json
{"slot_id":"qemu-kasan-slot-1","transport":{"kind":"ssh"},"ssh":{"host":"127.0.0.1","port":2222,"user":"pocenv","identity_file":"ssh/id_ed25519","known_hosts_file":"ssh/known_hosts"},"work_dir":"/srv/pocenv/slots/qemu-kasan-slot-1","build":{"command":"pocenv-verify --slot qemu-kasan-slot-1"},"run":{"command":"pocenv-run --slot qemu-kasan-slot-1"},"healthcheck":{"command":"pocenv-healthcheck --slot qemu-kasan-slot-1"},"cleanup":{"command":"pocenv-cleanup --slot qemu-kasan-slot-1"}}
```

guide 里的成功信号：

```text
串口日志出现 "BUG: KASAN: slab-out-of-bounds in zhongjing_sec_vuln_ioctl"。
```

## 工具

在镜像或 slot 基线里预装 agent 常用工具，比让它现场安装可靠：

- `python3`、`jq`、`rg`（ripgrep）、`curl`/`wget`、`git`；
- `tar`、`xz`、`gzip`、`unzip`、`file`、`sha256sum`；
- `find`、`xargs`、`sed`、`awk`、`grep`、`timeout`、`flock`；
- 内核/固件场景再加 `gcc`/`aarch64-linux-gnu-gcc`、`qemu-system-*`、`cpio`、`binutils`。

内网安装依赖通常很慢或不可达，优先在镜像里预装；必须安装时，在 guide 里写清离线源或缓存路径，不要让 agent 盲目访问外网。版本尽量与编译机/运行机一致。
