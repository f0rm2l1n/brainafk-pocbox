# 隔离方式的选择

Bundle 契约不绑定某一种虚拟化技术，但**因为 Zhongjing 部署在独立远程服务器上**，生产接入的槽位必须满足两个核心条件：**远程可达（通常为 SSH）+ 单槽状态隔离**。

先想清楚要隔离什么：

| 维度 | 需要挡住的东西 |
|---|---|
| 文件系统 | 宿主机 home、其他项目、SSH 私钥、云凭据、`docker.sock` |
| 进程 | 乱杀进程、常驻后台任务、端口占用 |
| 网络 | 访问内网其他机器、绑定宿主机端口、外联下载 |
| 身份 | root 权限、共享用户、可写入的系统目录 |

## 方案 A：Docker 容器 + SSH（Zhongjing 远程接入首选）

每个槽位对应一个独立容器（或同一容器内严格隔离的用户/目录），容器只对外暴露 **SSH 端口**，远程 Zhongjing 上的 Agent 通过 SSH 进入容器工作（环境说明里只描述远程主机/SSH 入口，不让 Agent 感知宿主机 Docker）。

适合：

- 执行机上已经安装 Docker；
- 需要在一台执行机上同时跑多个隔离任务；
- 环境依赖可以打成镜像，希望随时重建；
- 需要从远程 Zhongjing 服务器通过 `host:port` 直接连入。

要点：

- 只发布 SSH 端口（如槽位 1 映射 `2201:22`、槽位 2 映射 `2202:22`），且 `slots.jsonl` 中的 `ssh.host` 填写 **Zhongjing 服务器可达的执行机 IP/域名**（不要写 `127.0.0.1`，除非明确同机部署）；
- 必须在容器目标用户的 `~/.ssh/authorized_keys` 中预置 Zhongjing PoC Worker 公钥 `brainafk-sdk-worker-default`（`chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys`）：
  ```text
  ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDJfR0Dnc6OVReBzeFmFFzjzb7mlccXBI8cwT5gyCNar brainafk-sdk-worker-default
  ```
- `volumes` 只挂共享基线（只读）和对应槽位目录；
- 容器内默认非 root；隔离完整且只挂专用目录时 root 可接受；非 root 时 UID/GID 与宿主机 bind mount 属主对齐；
- 不挂 `docker.sock`，不用 `network_mode: host`，不挂 `/` 或 home；
- host key 持久化，或在重建后重新 `ssh-keyscan`。

局限：容器不是 VM。如果 PoC 直接利用容器内内核，隔离强度不够。内核/驱动场景的做法是把真正被攻击的内核放进 QEMU，容器只托管 QEMU。

## 方案 B：已有 VM

用户已经有一台测试 VM，最省事的是直接把它当一个槽位，或者克隆出多个槽位。

- 入口：SSH 或串口控制台（VM 内同样须将 `brainafk-sdk-worker-default` 公钥写入 `~/.ssh/authorized_keys`）；
- 隔离：VM 本身；
- 基线：VM 快照或镜像；
- cleanup：回滚到快照，或销毁后从镜像重建；
- healthcheck：SSH 能否登录、关键二进制是否存在。

如果 VM 启动很慢，cleanup 用“回滚快照”比“重建”更实际；但快照回滚也要验证幂等性。

## 方案 C：独立用户 + 命名空间

没有 Docker、也不想开 VM 时，可以用一个专用 Unix 用户，加上 `systemd-run`、`bubblewrap`、`unshare` 等限制文件系统和进程视图。

- 每个槽位一个用户或一个 `systemd` scope；
- 工作目录 `0700`，只属于该用户；
- 用 cgroup 限制 CPU/内存/进程数；
- cleanup 杀掉该 scope 的所有进程并重置目录。

这种方式比容器轻，但需要更仔细地检查路径逃逸和权限边界。不要在共享用户下跑 agent。

## 方案 D：开发板或远程测试机

板子通常没有容器，隔离靠“一块板一个槽位”。

- 入口：串口（`picocom`/`socat`）或板端 SSH；
- 运行：上板、加载模块、执行 PoC；
- 日志：串口抓取；
- cleanup：重启板子、重新烧录镜像、卸载模块；
- healthcheck：串口能通、板子能启动、模块能加载。

槽位数量等于板子数量。不要把“同一块板上的两个目录”当成两个槽位，内核状态是共享的。

## 方案 E：云主机或临时实例

每个任务开一台临时实例，用完销毁。适合需要完整内核控制权的场景。

- 用镜像/启动脚本保证基线一致；
- 安全组只放行必要的入口；
- cleanup 是“销毁实例”，天然干净；
- 注意计费和启动延迟，槽位数量受配额限制。

## 怎么选

| 条件 | 建议 |
|---|---|
| 已有 Docker，任务主要是用户态或 QEMU | 方案 A |
| 已有测试 VM，启动/回滚成本可接受 | 方案 B |
| 没有容器，想轻量隔离 | 方案 C |
| 目标是固件/驱动/板端 | 方案 D |
| 需要完整内核权限且能接受成本 | 方案 E |

不管选哪种，槽位契约保持一致：

```text
一个入口
一个工作目录
四个命令：verify/build、run、healthcheck、cleanup
一份只读基线
```

## 反模式

- **把宿主机 home 挂进容器**：agent 能改用户的 `.ssh`、`.config`、其他仓库。
- **挂 `docker.sock`**：等于把宿主机 root 权限交给 agent。
- **root + 宽挂载**：容器内 root 加上 host home、`/` 或 `docker.sock` 挂载，很容易写到宿主机；root 本身不是问题，边界才是。
- **多个槽位共享一个可写目录**：日志、rootfs、临时文件互相覆盖。
- **cleanup 用宽匹配杀进程**：会误杀其他槽位或宿主机进程。
- **把“能启动”当成健康**：工具链缺失、动态库不匹配，往往跑到一半才暴露。
- **把密钥写进 bundle**：bundle 会被复制、打包、交付；密钥应该在 setup 时生成或从环境读取。

隔离容器/VM 内 root 可以接受；共享宿主机或多任务机器上，仍建议专用非 root 用户。判断标准是挂载和网络边界，不是用户名本身。

## 不管选哪种都要验证

1. agent 只能看到当前槽位的路径，尝试访问其他槽位会被拒绝。
2. 槽位 A 在跑的时候，槽位 B 的清理不会影响 A。
3. 连续跑两次，中间不重新 setup。
4. 运行中 kill 掉任务，cleanup 仍能恢复。
5. 宿主 root 和非 root 两种情况下，目录权限都正确。
