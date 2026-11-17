# Linux Misc Driver PoC

这个示例用一份漏洞报告和一个 external bundle 跑通 standalone PoC SDK：Agent 编写并编译 C
PoC 为静态 ARM64 ELF，在 QEMU guest 中调用 misc ioctl，再从内核 KASAN 日志判断是否复现。

## 环境与输入

- 一台 Docker 容器提供 SSH 入口，内部运行两个独立 ARM64 QEMU guest。
- `slots/slots.jsonl` 有两个 slot；每个 slot 有独立 rootfs、PoC 目录和串口日志，共享只读内核、
  rootfs 模板和预编译模块。
- `reports/real-report.md` 是 SDK 输入；仓库不提供可直接复现的 PoC。
- `src/` 是目标模块参考源码；`payloads/vuln_misc.ko` 是 guest 加载的 KASAN 模块。
- bundle 有且只有三个 handbook：编译、运行、诊断。

两个 slot 演示两套可租用的目标环境，不是两台物理设备。真机接入时，一行对应一台设备，替换
该行的连接信息和 bundle hooks。

## 准备与本地验证

宿主机需要 Docker Compose、Python 3、jq、xz、cpio、OpenSSH client 和常见 shell 工具。QEMU 与
AArch64 交叉编译工具链安装在 SSH 容器中。

```bash
./scripts/check-deps.sh
POCENV_PUBLIC_HOST=<BrainAFK可访问的IP或DNS> ./scripts/setup-devices.sh
./scripts/validate-example.sh
SLOT_ID=qemu-kasan-slot-1 ./scripts/smoke-test.sh
```

setup 会生成 `slots/slots.jsonl`、SSH 凭据和上传包。`smoke-test.sh` 使用仓库内测试 fixture
确认 guest 启动并能产生 KASAN 报告；fixture 不作为 SDK PoC 输入。

## 运行 SDK

需要可用的 LLM endpoint 和 key。checkout 在任务期间必须保持不变。

```bash
python3 -m pip install ../../resources/brainafk-*.whl
python3 ../../sdk/run_poc_task.py \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task \
  --llm-url <URL> --llm-key <KEY> --llm-model <MODEL>
```

`concurrency` 是同时申请的 slot 数，上限为 inventory 中可用的 slot 数。SDK 负责租约和 task
生命周期；Agent 只使用 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot。结果由 SDK 导出到 task workspace。

## 阅读顺序

1. [环境指南](environment_bundle/docs/ENVIRONMENT_GUIDE.md)：slot、运行边界和 KASAN 信号。
2. `environment_bundle/handbooks/`：`compile-poc` → `run-poc` → `debug-poc`。
3. `src/zhongjing_sec_vuln_ioctl.h`：userspace PoC 使用的 ioctl ABI。

## 清理

```bash
./scripts/teardown-devices.sh
```

SSH key、运行时 slot、日志和上传包位于忽略提交的生成目录中。重新 setup 可重建它们。
