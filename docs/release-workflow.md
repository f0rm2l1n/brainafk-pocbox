# Preset 合入与发布流程

一个新环境从客户贡献到用户可见，依次经过以下状态：

```text
PR
  → accepted
  → PocBox release
  → BrainAFK submodule pointer update
  → bundled into BrainAFK runtime
  → deployed
  → discovered by Zhongjing
  → enabled
```

## 1. PocBox

客户 fork 本仓库，提交 manifest、资源、脚本、指南和测试。PocBox CI 完成 schema、
静态资源语法、校验器回归、固定示例自测和第三方哈希检查；维护者在无秘密的隔离
环境中运行新 preset 自己的 smoke test，并完成安全、许可证和兼容性审核后合入。
Variant 引用的环境 skills 与 preset 一起审核和发布，不单独形成可漂移的 skill
版本。

合入本身不触发生产部署。维护者发布不可变的 PocBox revision，并记录 commit、
catalog digest 和已验证的 BrainAFK 版本。

## 2. BrainAFK

内部自动化分别为受支持的 BrainAFK 消费端创建 PR，把 submodule 指针更新到已审核
的 PocBox revision。CI 针对精确 revision 运行 manifest 解析、builder 资源和 runtime
集成测试，再构建发布产物。产物应记录：

- BrainAFK version
- PocBox commit
- catalog digest

客户不需要访问 BrainAFK 主仓库。

老 BrainAFK 已切换到 `pocbox.prepare.v1` 通用 adapter。声明该协议的全新 preset
不需要增加消费端按 key 注册代码。不同 BrainAFK 分支只有在各自 CI 验证成功后，
才能声明支持同一个 PocBox revision。

源码 checkout 使用：

```bash
git clone --recurse-submodules <brainafk-url>
# 已有 checkout：
git submodule update --init --recursive
```

发布产物会复制 gitlink 所指 revision 的资源，不会在运行时从 PocBox remote 拉取代码。
PocBox commit 只标识 preset/builder 资源版本；扫描源码 commit 由 BrainAFK 单独
记录并在调用 builder 前准备。Builder 只校验该 checkout，不负责切换源码版本。

## 3. Zhongjing

新 BrainAFK runtime 先部署到 staging。仲景从该 runtime 的 catalog API 发现新
preset，将它显示为“已部署、未启用”。管理员完成 smoke scan 后，可以按租户或团队
灰度启用，再正式开放。

PocBox 维护“有哪些 preset”，BrainAFK 提供“当前版本能执行哪些 preset”，
仲景只维护“其中哪些允许用户使用”的策略。

## 4. 回滚和下线

发生故障时，仲景可以先禁用 preset，阻止新扫描使用；如果是 runtime 问题，则回滚
BrainAFK 产物及其固定的 PocBox revision。

正式下线应先在仲景禁用，再把 PocBox 中的 preset 改为 `hidden` 并写明弃用计划，
等待存量任务结束后才从后续 release 移除。
