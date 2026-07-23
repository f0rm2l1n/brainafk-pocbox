# Preset migration baseline

本文记录首次逐字节资源迁移的历史基线，不是当前 catalog 清单。当前 catalog 已删除
External 伪 preset 和废弃的 JiuwenClaw classic preset，并为保留的 production preset
补齐 `pocbox.prepare.v1` builder。

本次迁移以 `brainafk` 的 `main_rust` 分支为唯一内容基线：

| 项目 | 值 |
| --- | --- |
| 来源仓库 | `git@github.com:Gavincrz/brainafk.git` |
| 来源分支 | `main_rust` |
| 来源 commit | `cd72a56ffd48e2aece0b89bf4c29a888d6a1f7e0` |
| 来源目录 | `resources/environment_presets/` |
| 来源规模 | 12 个 preset 目录，共 76 个文件（含目录索引 README） |
| 迁移范围 | 12 个 preset 目录内的 75 个文件 |

迁移时逐目录原样复制源码、文档、manifest、脚本、文件模式和二进制资源，不合并
其它分支或仓库的同名文件。来源目录自己的索引 README 不属于 preset，不迁入
PocBox。

`brainafk-next` 仅作为兼容性检查目标，检查时的基线为：

| 项目 | 值 |
| --- | --- |
| 仓库 | `git@github.com:LeadroyaL/brainafk-next.git` |
| 分支 | `master` |
| commit | `04a2c96df4b4068bfef0794d51095ddc6092ebf5` |
| 当时目录 | 11 个 preset 目录，63 个文件 |

两个来源的同名 preset 已经发生内容差异，且 `brainafk-next` 尚无
`umdk_urma_overlay_qemu`。因此不能把两边内容混合成一个未经验证的新版本；
PocBox 采用上述 `brainafk/main_rust` 快照，分别验证两个消费端能否解析和定位其
已注册资源。实际执行兼容性仍由后续 BrainAFK submodule 接入和 builder 测试负责。

在该基线上，`brainafk-next` 能解析全部 12 个 manifest，且它已注册的 11 个
builder 都能找到资源；但 `umdk_userspace_asan_docker` 的
`umdk_urma_overlay_qemu` variant，以及 overlay preset 自身，仍会解析到 next
尚未注册的 overlay builder。这个缺口必须在后续消费端接入中补齐，PocBox 不通过
删除 variant 或混入 next 的旧资源来隐藏它。

`0541cc7` 保留了上述逐字节迁移快照。此后的 PocBox 提交可以独立更新第三方安全
修订、许可标识或 preset 内容；这类变更必须在提交中说明，不能再宣称与来源 commit
逐字节一致。
