# 机器清单

表单里的运行机器是主入口。以下机器使用预置 SSH 密钥，不要在文件里写密码。
把 `BUILD_HOST`、`TARGET_HOST`、`JUMP_HOST` 替换成实际地址。

建议权限：`chmod 600 MACHINES.md`

## build-aarch64

- 角色：编译
- SSH：BUILD_HOST:22
- 用户：builder
- 密钥路径：/srv/poc/keys/build_ed25519
- 工作目录：/srv/build/demo
- 用途：编译 AArch64 内核模块
- 启动/使用：`make -C /srv/build/demo`
- 备注：产物在 `/srv/build/demo/poc`，需要传到 target-board

## target-board

- 角色：运行
- SSH：TARGET_HOST:22
- 用户：poc
- 密钥路径：/srv/poc/keys/target_ed25519
- 工作目录：/srv/poc/board
- 用途：加载模块、运行 PoC
- 启动/使用：`/srv/poc/board/start.sh`，看到 `ready` 后运行 PoC
- 备注：只能从 build-aarch64 或跳板机访问

## jump-host

- 角色：跳板
- SSH：JUMP_HOST:22
- 用户：jump
- 密钥路径：/srv/poc/keys/jump_ed25519
- 工作目录：无
- 用途：访问 target-board
- 启动/使用：`ssh -J jump@JUMP_HOST poc@TARGET_HOST`
- 备注：只在直连不可达时使用

## 网络说明

- target-board 不能从表单里的运行机器直连，需要经过 jump-host。
- 所有机器的时间要同步，避免认证或日志时间错乱。
