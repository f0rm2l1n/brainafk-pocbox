# 示例走查：Linux 内核 ioctl 模块

这个示例对应 `linux-kernel-misc-driver` 环境包。完整代码在示例仓库的 `examples/linux-kernel-misc-driver`；如果只拿到这个 skill，按下面的结构和命令对照即可。

## 改造前的样子

用户原来的流程大致是：

```bash
# 1. 准备内核和 rootfs
xz -dc Image.xz > /tmp/qemu-run/Image
xz -dc rootfs.cpio.xz > /tmp/qemu-run/rootfs.cpio

# 2. 编译静态 PoC
aarch64-linux-gnu-gcc -static -O2 \
  -I src -o /tmp/qemu-run/poc poc.c

# 3. 把 PoC 塞进 initramfs 并启动 QEMU
cd /tmp/qemu-run
cpio -o -H newc < poc-list | gzip >> rootfs.cpio.gz
qemu-system-aarch64 \
  -machine virt -cpu max -m 1024 \
  -kernel Image -initrd rootfs.cpio.gz \
  -append "console=ttyAMA0 quiet nokaslr panic=1" \
  -nographic -serial stdio
```

这套流程本身没问题，问题在于它假设“操作者就是机器主人”：路径在本机、进程随便杀、临时文件随便写。换成 agent 通过 SSH 进来执行，就需要一个边界。

目标环境里被攻击的是 `vuln_misc.ko` 的 `zhongjing_sec_vuln_ioctl`：64 字节堆缓冲区没有校验 `req.len`，PoC 用 `len=128` 触发越界写，KASAN 在 guest 内核里报 `slab-out-of-bounds`。

## 改造后的拓扑

```text
宿主机
└── Docker: pocenv-external-linux-host
    ├── 只暴露 SSH 端口 2222
    ├── /srv/pocenv/shared        只读：Image、rootfs 模板、模块、恢复包
    └── /srv/pocenv/slots
        ├── qemu-kasan-slot-1     独立 runtime/run/poc_in/evidence
        └── qemu-kasan-slot-2     同上
```

两个槽位共享同一份只读基线，但工作目录完全独立。agent 即使把 `slot-1` 的 rootfs 写坏，也不会影响 `slot-2`，更不会碰到宿主机上的其他项目。

示例镜像已装 `jq`、`tar`、`xz`；如果 PoC 需要 `python3` 或 `ripgrep`，建议在 Dockerfile 里预装。内网安装依赖慢，不要让 agent 在任务中临时装。

容器只负责托管 QEMU 和工具链；真正执行漏洞代码的是容器里的 QEMU guest。两层隔离各自解决一类问题：

- Docker：限制 agent 的 shell 能看到的文件和进程；
- QEMU：限制被攻击内核的崩溃和越界影响宿主机。

## 仓库结构

```text
examples/linux-kernel-misc-driver/
├── compose.yaml
├── docker/
│   ├── Dockerfile
│   ├── pocenv-entrypoint.sh
│   └── remote/
│       ├── pocenv-slot-common.sh
│       ├── pocenv-verify
│       ├── pocenv-run
│       ├── pocenv-healthcheck
│       └── pocenv-cleanup
├── environment_bundle/
│   ├── bundle.yaml
│   ├── docs/ENVIRONMENT_GUIDE.md
│   ├── handbooks/{compile-poc,run-poc,debug-poc}/
│   ├── lib/ssh-common.sh
│   └── scripts/{activate-on-lease,healthcheck-on-lease,cleanup-slot}.sh
├── slots/slots.jsonl
├── runtime/{Image.xz,rootfs.cpio.xz}
└── payloads/vuln_misc.ko
```

## setup 做了什么

`scripts/setup-devices.sh` 是关键，它负责把“一次性手工准备”变成可重复的初始化：

1. 检查依赖，校验 `runtime/` 和 `payloads/` 里的资产。
2. 解压内核和 rootfs 到 `artifacts/shared/runtime/`。
3. 生成恢复包 `recovery-assets.tar.xz` 和 SHA-256 清单，设为 `0444`。
4. 生成 SSH 客户端密钥、host key、`authorized_keys` 和 `known_hosts`。
5. 为两个槽位复制 `0444` 的 Image、rootfs、模块，并逐个校验。
6. `docker compose up --build --force-recreate`。
7. 等 SSH 就绪，`ssh-keyscan` 写入 `known_hosts`。
8. 生成 `slots/slots.jsonl`，逐行执行 `validate-slot.sh`。

重点：`slots.jsonl` 是生成的，不是手写的。端口、主机地址、密钥路径都来自当前环境，手写清单很容易过期。

## 四个槽位命令

这些命令安装在容器里，agent 通过 bundle 脚本间接调用。

### `pocenv-verify --slot SLOT_ID`

构建前检查：槽位资产是否存在、校验和是否匹配、QEMU 和交叉工具链是否可用。它不启动任何东西，失败就说明环境坏了，应该先修环境再谈 PoC。

### `pocenv-run --slot SLOT_ID`

1. 校验资产和校验和；
2. 用 `flock` 锁住槽位，防止并发跑两份；
3. 把 `poc_in/` 里的 ELF 以 cpio 追加到 rootfs 副本，注入为 guest 的 `/poc`；
4. 用 `timeout` 包住 `qemu-system-aarch64`，串口输出同时写 `run/qemu-serial.log`；
5. 退出码写入 `run/run.exit`。

注意：注入依赖 cpio 追加，基线 rootfs 必须是 plain newc cpio。如果只有 `.xz`，要在 setup 阶段解压一次；直接往压缩流后面追加 cpio，guest 看不到 `/poc`。

agent 不需要知道 QEMU 参数，只调用 `run-poc.sh`。

### `pocenv-healthcheck --slot SLOT_ID`

检查基线文件、恢复包、`run/`、`evidence/`、`poc_in/`、`src/` 是否存在。它在预检和上传阶段都会被调用，必须快速、只读、幂等。

### `pocenv-cleanup --slot SLOT_ID`

1. 按 `qemu-system-aarch64.*-name pocenv-<slot_id>` 精确匹配进程，先 TERM 再 KILL；
2. 校验恢复包；
3. 解压到临时目录并校验；
4. 在槽位目录里组装新的 `runtime/`、`payloads/` 和空工作目录；
5. 原子替换旧槽位目录，失败时回滚。

清理失败会返回非零。external inventory 模式下，cleanup 是在下一次领取槽位时执行的 preflight；它的失败会被记录到预检日志，但预检仍会继续。因此 `pocenv-healthcheck` 还要检查残留（QEMU 进程、锁文件、脏目录），把清理失败表现为健康检查失败。这样下一个任务不会拿到脏槽。

## slots.jsonl 一行

```json
{
  "slot_id": "qemu-kasan-slot-1",
  "transport": {"kind": "ssh"},
  "ssh": {
    "host": "127.0.0.1",
    "port": 2222,
    "user": "pocenv",
    "identity_file": "ssh/id_ed25519",
    "known_hosts_file": "ssh/known_hosts"
  },
  "work_dir": "/srv/pocenv/slots/qemu-kasan-slot-1",
  "build": {"command": "pocenv-verify --slot qemu-kasan-slot-1"},
  "run": {"command": "pocenv-run --slot qemu-kasan-slot-1"},
  "healthcheck": {"command": "pocenv-healthcheck --slot qemu-kasan-slot-1"},
  "cleanup": {"command": "pocenv-cleanup --slot qemu-kasan-slot-1"},
  "logs": {"serial_log": "/srv/pocenv/slots/qemu-kasan-slot-1/run/qemu-serial.log"},
  "runtime": {
    "kernel_image": "/srv/pocenv/slots/qemu-kasan-slot-1/runtime/Image",
    "rootfs_cpio": "/srv/pocenv/slots/qemu-kasan-slot-1/runtime/rootfs.cpio"
  },
  "payloads": {"module_ko": "/srv/pocenv/slots/qemu-kasan-slot-1/payloads/vuln_misc.ko"}
}
```

注意 `identity_file` 与 `known_hosts_file` 使用相对于 bundle 根目录的相对路径，脚本中通过 `"$BRAINAFK_ENV_BUNDLE_ROOT/..."` 拼接（平台不会展开 JSON 里的 `${...}` 占位符），bundle 移动后仍然可用。

## bundle 怎么组织

`bundle.yaml`：

```yaml
schema_version: brainafk.external_environment_bundle.v2
name: linux-kernel-misc-driver
display_name: AArch64 QEMU KASAN Misc-Ioctl Example

documents:
  guide:
    - docs/ENVIRONMENT_GUIDE.md

framework:
  hooks:
    activate_on_lease: scripts/activate-on-lease.sh
    healthcheck_on_lease: scripts/healthcheck-on-lease.sh
    cleanup_on_release: scripts/cleanup-slot.sh
```

三个 handbook：

| skill | 做什么 | 关键脚本 |
|---|---|---|
| `compile-poc` | 交叉编译静态 AArch64 ELF，放进槽位 `poc_in/` | `ssh-build.sh` |
| `run-poc` | 启动 guest，运行 `/poc`，拉回串口日志 | `run-poc.sh` |
| `debug-poc` | 汇总日志、检查模块/ready/KASAN 标记 | `collect-evidence.sh` |

`lib/ssh-common.sh` 负责解析 `$BRAINAFK_ENV_SLOT_JSON`、校验 SSH 契约、限制远程路径必须在当前槽位内。这样三个 skill 都不用重复写连接逻辑。

agent 侧的调用长这样：

```bash
"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/compile-poc/scripts/ssh-build.sh" \
  --include ./src/zhongjing_sec_vuln_ioctl.h ./poc.c poc

"$BRAINAFK_ENV_BUNDLE_ROOT/handbooks/run-poc/scripts/run-poc.sh"
```

编译产物在 `$BRAINAFK_ARTIFACT_ROOT/compile.log`，串口日志在 `$BRAINAFK_ARTIFACT_ROOT/qemu-serial.log`。远端槽位里的 `evidence/` 只是临时工作区。

## 真实运行结果

一次完整任务的产物：

```text
run_exit=0
module inserted
guest ready
kasan=yes
BUG: KASAN: slab-out-of-bounds in zhongjing_sec_vuln_ioctl+0x174/0x298 [vuln_misc]
Write of size 1 at addr ffff000009389cc0 by task poc/131
The buggy address is located 0 bytes to the right of
allocated 64-byte region [ffff000009389c80, ffff000009389cc0)
```

这说明 bundle 里的三件事都成立：编译 skill 产出了可执行 ELF，run skill 把 PoC 正确注入 guest，debug skill 能定位到漏洞路径并保存证据。

## 换成别的环境

不要照抄 QEMU 命令，保留结构：

| 你的环境 | 保留 | 替换 |
|---|---|---|
| 本机 QEMU + ko | 四命令、只读基线、逐槽清理 | QEMU 参数、内核/rootfs 路径 |
| 已有 VM | SSH/串口入口、基线快照 | `pocenv-run` 换成 VM 启动；cleanup 换成快照回滚 |
| 开发板 | 串口日志、上板命令 | 传输换成串口/SSH；cleanup 换成重启/重新烧录 |
| 本地进程/服务 | 构建、运行、日志、清理四件事 | 启动命令和清理方式；用独立用户或 cgroup 限制 |

判断模板是否适用的标准不是“长得像不像”，而是：

- agent 能不能只靠 `$BRAINAFK_ENV_*` 找到入口和槽位；
- 两个槽位能不能同时跑而不互相影响；
- cleanup 后能不能不重新 setup 再跑一次；
- 失败时日志能不能说明是环境问题还是 PoC 问题。

## 这个示例踩过的坑

- **root 宿主机**：示例容器固定使用非 root 的 `pocenv` 用户，宿主 root 映射到 UID/GID 1000，并 `chown` 槽位目录，否则 bind mount 写不进去。这是示例选择，不是平台要求；用户自己的隔离容器可以用 root，只要挂载边界受限。
- **恢复文件只读**：第一次运行后 `recovery-assets.tar.xz` 被设为 `0444`，重跑 setup 前要先删掉，否则 tar 覆盖失败。
- **apt 太慢**：Docker build 默认走 `deb.debian.org` 时可能非常慢，setup 支持通过 `DEBIAN_APT_MIRROR` 指定内网或就近镜像。
- **host key 变化**：每次重建容器都会生成新 host key，必须重新 `ssh-keyscan`，否则 known_hosts 校验失败。
- **本地地址**：SDK 和 Docker 在同一台机器时，`POCENV_PUBLIC_HOST` 默认 `127.0.0.1`；SDK 在另一台机器时要显式设置成可达地址。
