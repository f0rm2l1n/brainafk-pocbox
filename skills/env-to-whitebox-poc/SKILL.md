---
name: env-to-whitebox-poc
description: 把白盒 PoC 动态验证所需的运行机器、编译机器、认证服务和环境描述整理成可填写的表单，并按风险选择直接使用、Docker/VM 隔离或工作区自服务级别，检查工作目录和并发风险。适用于准备或检查融合引擎白盒 PoC 的验证环境；不适用于代替引擎执行 PoC 或编写漏洞利用。
---

# 从手工环境到白盒 PoC 表单

融合引擎的白盒 PoC 用一张浏览器表单描述动态验证环境。这个 skill 帮你整理四组输入、选择隔离级别，并在填写前发现工作目录、并发和凭证风险。它不执行 PoC，也不生成漏洞利用。

## 产出

- 可粘贴进表单的四组输入和环境描述；
- 复杂拓扑时的一份 `MACHINES.md`；
- 级别 3 时的一套 README 和脚本；
- 校验结果：缺哪些字段、哪些路径有风险、哪些脚本没到位。

## 四组输入

| 输入 | 必填 | 内容 |
|---|---|---|
| 运行机器 | 是 | SSH IP、端口、用户名、凭证、工作目录 |
| 编译机器 | 否 | 同样的 SSH 字段；不填则用运行机器 |
| 认证信息服务 | 视目标 | 认证 URL、用户名、密码，用于换测试凭证 |
| 环境描述 | 是 | runtime、启动/运行、成功信号、清理边界 |

细节见 [references/input-fields.md](references/input-fields.md)。

**复杂拓扑**：表单只有两个 SSH 入口。需要跳板机、多个目标或辅助构建机时，在工作目录放 `MACHINES.md`，在环境描述里让 agent 先读它。模板见 [assets/machines-template.md](assets/machines-template.md)。

## 选级别

| 级别 | 准备方式 | 适合 |
|---|---|---|
| 1 | 直接用日常机器 | 个人临时验证，机器空闲 |
| 2 | Docker SSH 或干净 VM | 反复验证，保护日常机器 |
| 3 | 工作目录放 README + 脚本 | 同一台机器必须跑多个任务/agent |

- 同机多任务 → 级别 3；
- 一机一任务但想保护日常环境 → 级别 2；
- 机器空闲、验证完就结束 → 级别 1。

级别 3 只隔离文件，不隔离内核和全局资源。内核 panic、已加载模块、`dmesg`、固定端口仍会影响所有并发任务；panic 风险高时叠加级别 2 的独立 VM。

## 工作流

1. **收集输入。** 缺什么问什么，不要猜 IP、端口、凭证或目录。用 [assets/form-template.json](assets/form-template.json) 记录，用 [assets/form-template.md](assets/form-template.md) 交付。
2. **选级别。** 说明代价：级别越高，准备和维护成本越高。
3. **写环境描述。** 用 [references/environment-description.md](references/environment-description.md) 的模板。
4. **级别 3 铺工作区。** 把 [assets/level3/](assets/level3/) 复制到工作目录，替换路径，确保脚本可执行。契约见 [references/level3-workdir.md](references/level3-workdir.md)。
5. **校验。** `scripts/validate_form.py` 检查 JSON 草稿；级别 3 再用 `scripts/check_workdir.py` 检查结构。
6. **交付。** 整理成最终文本，标明哪些是占位符、哪些需要用户在机器上创建。

## 规则

- 工作目录用专用绝对路径；不要 `/`、`/tmp`、home 根目录、CI 或生产目录。
- 默认专用非 root；隔离容器/VM 内 root 可接受，前提是挂载和网络边界受限；认证账号最小权限、可吊销。
- 不把密码、私钥、token 写进描述、脚本或截图。
- 不要假设引擎会隔离任务；全局资源用锁串行，或改用独立 VM。
- 清理只作用于本次任务；不要 `rm -rf` 整个目录，不要宽匹配 `pkill`。
- 环境里预装常用工具：`python3`、`jq`、`rg`、`curl`、`tar`、`xz`、`file`、`timeout`、`flock`；内网安装依赖慢，优先预装并写进 README/描述。

## 参考

- [references/input-fields.md](references/input-fields.md)
- [references/isolation-levels.md](references/isolation-levels.md)
- [references/environment-description.md](references/environment-description.md)
- [references/level3-workdir.md](references/level3-workdir.md)
- [references/complex-topology.md](references/complex-topology.md)
- [assets/form-template.md](assets/form-template.md) / [assets/level3/](assets/level3/) / [assets/machines-template.md](assets/machines-template.md)
- `scripts/validate_form.py` / `scripts/check_workdir.py`
