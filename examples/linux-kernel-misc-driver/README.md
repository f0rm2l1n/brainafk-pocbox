# Linux Misc Driver PoC

这个示例用一份漏洞报告和一个 external bundle 跑通 standalone PoC SDK：Agent 编写并编译 C
PoC 为静态 ARM64 ELF，在 QEMU guest 中调用 misc ioctl，再通过完整内核串口日志分析漏洞模块
行为。目标内核启用了 KASAN，作为可用的内核诊断能力。

## 环境与输入

- 一台 Docker 容器提供 SSH 入口，内部运行两个独立 ARM64 QEMU guest。
- `slots/slots.jsonl` 有两个 slot；每个 slot 独立保存 kernel、rootfs、ko、PoC 目录和串口日志。
  只读恢复包为两个 slot 提供干净二进制基线。
- `reports/real-report.md` 是 SDK 输入；仓库不提供可直接复现的 PoC。
- `src/` 是目标模块参考源码；`payloads/vuln_misc.ko` 是恢复基线中的模块文件。
- bundle 有且只有三个 handbook：编译、运行、诊断。

两个 slot 演示两套可租用的目标环境，不是两台物理设备。真机接入时，一行对应一台设备，替换
该行的连接信息和 bundle hooks。

## 准备与本地验证

宿主机依赖、BrainAFK venv 和 OpenCode 安装方式见仓库根目录 [INSTALL.md](../../INSTALL.md)。QEMU
与 AArch64 交叉编译工具链安装在 SSH 容器中。

```bash
./scripts/check-deps.sh
POCENV_PUBLIC_HOST=<BrainAFK可访问的IP或DNS> \
DEBIAN_APT_MIRROR=http://<内网-debian-源>/debian \
DEBIAN_SECURITY_APT_MIRROR=http://<内网-debian-security-源>/debian-security \
./scripts/setup-devices.sh
./scripts/validate-example.sh
SLOT_ID=qemu-kasan-slot-1 ./scripts/smoke-test.sh
```

setup 会生成 `slots/slots.jsonl`、SSH 凭据和恢复包。新主机上必须重新运行 setup，使 slot inventory
中的 SSH 地址和凭据与新部署一致。`smoke-test.sh` 使用仓库内测试 fixture
确认 guest 启动并运行测试 fixture；fixture 不作为 SDK PoC 输入。

release cleanup 在 SSH 主机侧停止所选 QEMU，从只读恢复包重建该 slot 的 kernel、initramfs 和
模块文件，并清空该 slot 的运行目录、PoC 文件与临时产物。

## 运行 SDK

需要先从仓库根目录完成 `./scripts/install.sh`，并准备可用的 LLM endpoint 和 key。checkout 在任务期间必须保持不变。

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task \
  --llm-provider opencode \
  --llm-url <URL> --llm-key <KEY> --llm-model <MODEL>
```

`concurrency` 是同时申请的 slot 数，上限为 inventory 中可用的 slot 数。SDK 负责租约和 task
生命周期；Agent 只使用 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot。结果由 SDK 导出到 task workspace。

## 阅读顺序

1. [环境指南](environment_bundle/docs/ENVIRONMENT_GUIDE.md)：slot、运行边界和内核日志。
2. `environment_bundle/handbooks/`：`compile-poc` → `run-poc` → `debug-poc`。
3. `src/zhongjing_sec_vuln_ioctl.h`：userspace PoC 使用的 ioctl ABI。

## 清理

```bash
./scripts/teardown-devices.sh
```

SSH key、运行时 slot、日志和上传包位于忽略提交的生成目录中。重新 setup 可重建它们。
