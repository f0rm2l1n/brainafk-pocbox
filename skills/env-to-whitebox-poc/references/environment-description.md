# 环境描述模板

环境描述是唯一告诉 agent“在这台机器上具体怎么做”的文本。不要只写“跑一下 PoC”。

## 必须包含

1. **目标**：验证什么漏洞、对应哪个模块/服务/接口、哪些行为禁止。
2. **运行环境**：OS、内核、架构、依赖、已加载模块、需要的权限。
3. **Runtime**：绝对路径；如何启动；如何判断就绪。
4. **编译**：工具链、命令、产物路径、是否静态链接。
5. **运行**：启动命令、参数、PoC 如何放到目标位置、时限。
6. **成功信号**：日志、崩溃、返回码；哪些现象说明是环境问题。
7. **清理**：哪些可以删、哪些必须保留、如何确认恢复。

在描述里列出已安装的常用工具，例如 `python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock`；内核场景再加交叉编译器、`qemu-system-*`、`cpio`、`binutils`。内网安装依赖慢，优先预装；必须安装时写清离线源。

## 模板

```text
目标：
  验证 misc ioctl 模块的越界写（CWE-787）。

运行环境：
  AArch64 Linux 6.6 guest（QEMU，KASAN 开启），已加载 vuln_misc.ko，
  设备 /dev/zhongjing-sec_misc，普通用户可打开。

Runtime：
  /srv/poc/demo/runtime 下有 Image、rootfs.cpio、vuln_misc.ko。
  启动 qemu-system-aarch64；看到 "module inserted" 和 "guest ready" 后运行 PoC。

编译：
  aarch64-linux-gnu-gcc -static -O2 -I ./src -o poc poc.c
  产物 /srv/poc/demo/poc，静态链接。

运行：
  把 poc 注入 guest 的 /poc（或按 run-poc.sh）；时限 600 秒。

成功信号：
  串口日志出现 "BUG: KASAN: slab-out-of-bounds in zhongjing_sec_vuln_ioctl"。
  只有 "module inserted" 没有 KASAN，说明没有触发。

清理：
  只清理 /srv/poc/demo/run-* 和本次产物；不要重启机器。
```

`zhongjing_sec_vuln_ioctl` 和 `/dev/zhongjing-sec_misc` 是被测模块/设备名。

## 级别 3

不要重复 README 的全部内容，只写入口和指针：

```text
先读 /srv/poc/demo/README.md。
运行 bin/create-workspace.sh，在输出目录内编译和运行。
这台机器可能同时有其他任务：不要杀别人的进程，不要清理 work/ 下其他目录。
runtime 异常时运行 bin/reset-runtime.sh <本次 runtime>；结束后 cleanup-workspace.sh <本次工作区>。
```

## 常见问题

- 只写“运行 ./poc”，没说 runtime 在哪、是否要先启动服务。
- 写了宿主机路径，但 agent 在容器里。
- 没有成功信号，agent 只能凭退出码猜。
- 没有清理边界，agent 可能删共享文件或别人的工作区。
- 把密码、私钥写进描述，进入日志和截图。
- 假设引擎会自动隔离；同一目录并发时会互相覆盖。

复杂拓扑只写“先读 `MACHINES.md`”，细节见 [complex-topology.md](complex-topology.md)。
