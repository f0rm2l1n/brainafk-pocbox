# 贡献指南

## 提交一个新 preset

1. Fork 本仓库并创建功能分支。
2. 复制 `examples/example_local_http/` 到仓库一级，将目录名和 `preset_key`
   改为稳定、唯一的名称。
3. 填写 `preset.yaml`、环境使用指南和 builder 所需资源。
4. 在本地运行 manifest 校验和适合该资源的最小 smoke test。
5. 发起 Pull Request，并说明环境能力、限制、资源来源和安全需求。

不要用客户名、工单号或临时版本号作为 `preset_key`。已有 key 的语义不能被覆盖；
不兼容的运行面应增加 variant 或使用新的 preset key。

## PR 必须包含

- `preset.yaml`，并通过 `schemas/preset.schema.json` 校验。
- 环境说明，说明环境能做什么、不能做什么和如何收集证据。
- builder 准备 runtime 所需的 Dockerfile、compose、脚本或其它资源。
- 如 variant 需要复现辅助能力，在 preset 自己的 `skills/` 下提交标准 skill
  目录，并在该 variant 的 `skills` 中完整列出。
- 至少一个可以在隔离环境中运行的 smoke test 路径。
- 所有第三方文件、镜像和二进制资产的来源及许可证信息。
- 所需网络、特权、设备、端口、磁盘和外部服务的明确声明。

## 安全要求

- 不得提交密码、token、私钥、真实业务数据或其它秘密。
- 不得把 `/home/...` 等开发机绝对路径写进 manifest 或脚本。
- 默认不得使用特权容器、宿主机设备或任意公网下载。
- 容器镜像构建时，只有安装系统依赖和创建运行用户等系统准备步骤可以使用 root；
  编译、校验、PoC 和服务进程必须使用非 root 用户。
- `docker run` 必须通过 `--user` 显式传入宿主调用者的 UID/GID，或使用由本仓库
  控制且最终 `USER` 明确为非 root 的镜像。所有写入 bind mount 的产物必须归宿主
  调用者所有，不能依赖事后 `chown` 或 sudo 修复。
- 脚本必须使用 builder 提供的受控目录，不得清理仓库根目录或用户目录。
- Builder 不得对 `source.path` 执行 checkout、switch、reset、fetch 或其它改变
  revision 的操作；源码版本由 BrainAFK 准备，发现 HEAD 不一致时应直接失败。
- 清理脚本必须幂等，只能释放当前 preset 创建的资源。
- 缺少必需能力时应返回非零退出码并给出原因，不能伪造成功状态。
- 环境 skill 只能补充 PoC 和 repair 回归验证，不得把环境专属指令扩散到
  prepare、hunt/audit、普通 verify 或 report。

外部贡献脚本属于不可信代码。PR CI 只能运行在无秘密、临时、隔离的 runner 上，
不得直接运行在生产或长期自托管节点上。

## 贡献许可

提交贡献即表示贡献者有权提交相关内容，并按根目录 `LICENSE` 第 4 节向
Zhongjing Security Team 授予贡献许可。第三方内容必须在 PR 中说明来源和许可，
并在需要时更新 `THIRD_PARTY_NOTICES.md`、`LICENSES/` 及对应源码归档。

## 本地检查

```bash
python3 scripts/check_contribution.py
python3 scripts/check_contribution.py --preset <preset_key>
python3 -m pytest -q
sha256sum --check third_party/busybox/SHA256SUMS
python3 <preset-specific-smoke-test>
```

`check_contribution.py` 已包含 manifest、skills、资源语法、容器权限和 builder self-test；
`validate_presets.py`、`check_resource_syntax.py` 仅用于单独定位错误。

检查通过并不代表 preset 自动获得发布资格；维护者仍会进行代码、安全、许可证和
BrainAFK 兼容性审查。新执行型 preset 应在本仓库声明并实现
`pocbox.prepare.v1` builder，不应要求贡献者在 BrainAFK 私有仓库增加按 key 注册
代码。生产发布仍需要消费端支持该协议、固定 PocBox revision 并通过真实 smoke。

通用 adapter 的调用边界、独立贡献门限和后续真实 smoke TODO 见
[`docs/adapter-roadmap.md`](docs/adapter-roadmap.md)。

## Pull Request 描述建议

请回答以下问题：

- 这个环境解决什么重复搭建问题？
- 支持哪些源码版本和运行能力？
- 哪些能力明确不支持？
- 构建和运行需要多久、多少磁盘和内存？
- 是否访问网络、启动服务、使用容器、VM、设备或远端机器？
- healthcheck 能证明什么？
- 如何停止、清理和回滚？
