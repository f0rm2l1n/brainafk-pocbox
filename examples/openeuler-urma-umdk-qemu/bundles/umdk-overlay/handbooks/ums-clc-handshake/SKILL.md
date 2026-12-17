---
name: ums-clc-handshake
description: 在单机 loopback QEMU guest 中驱动 UMS (ums.ko) CLC 握手状态机，涵盖 tcp_have_smc 门控、SMC 实验 TCP 选项、EBCDIC eyecatcher 与非本地源地址路由方法。
---

# 驱动 UMS (`ums.ko`) CLC 握手状态机

## 适用场景（核心领域知识）

在测试 UMS 内核模块（`src/usock/ums/kmod/ums/`）服务端或客户端协议解析路径时，**普通 TCP 连接无法进入 `ums_listen_work -> ums_clc_wait_msg()`**。原因如下：

1. **内核门控（`tcp_have_smc` / `syn_smc`）**：`ums.ko` 加载后会开启 `tcp_have_smc` 静态分支。TCP 三次握手创建子套接字时，只有收到携带 **SMC 实验 TCP 选项**的 `SYN`，`clcsock->sk` 才会保留 `syn_smc = 1`；否则服务端认为对端不支持 SMC，直接回退为普通 TCP 而跳过 CLC 解析。
2. **单机回环无对端主机**：QEMU guest 默认仅带 `lo` 网卡，且标准 `AF_SMC` 套接字由内核接管 CLC 收发，用户态无法直接注入自定义或边界畸形的 CLC 字节流。
3. **默认未加载 `ums.ko`**：运行期脚本加载完 `ubcore`、`uburma`、`urma_sim` 后，若需要测试 UMS，需确保 `/lib/modules/ums.ko` 已加载。

## 状态机触发四要素

### 1. 激活 `lo` 与非本地源地址路由

若用 raw TCP/IP 栈在单机内模拟远端对端（例如源地址 `10.9.9.9` 连接监听在 `127.0.0.1:<port>` 的服务端），必须先拉起 `lo` 并配置路由，否则本机内核找不到源地址回包路由，会在收到 `SYN-ACK` 后自动发送 `RST` 杀掉半开/已建连套接字：

```bash
ip link set lo up
ip addr add 127.0.0.1/8 dev lo 2>/dev/null || true
ip route replace 10.9.9.9/32 dev lo
```

### 2. 服务端监听入口（两种等价方式）

- 原生 UMS 协议族：`socket(AF_SMC /* 43 */, SOCK_STREAM, 0)` -> `bind()` -> `listen()`
- ULP 转换方式：创建普通 `AF_INET` TCP socket 后执行 `setsockopt(fd, SOL_TCP, TCP_ULP, "ums", 4)`（对应 `ums_ulp_init()`）

### 3. SYN 中的 SMC 实验 TCP 选项

对端发起的 `SYN` 报文必须在 TCP Options 中携带 6 字节 SMC 实验选项（4 字节对齐填充到 8 字节）：

- `kind = 254`（`0xfe`，Experimental TCP Option）
- `length = 6`
- `magic = 0xe2d4c3d9`（网络字节序：`0xe2, 0xd4, 0xc3, 0xd9`）

捕获服务端返回的 `SYN-ACK`（校验端口与 `ack == client_isn + 1`）并回送 `ACK` 后，服务端 `ums_listen_work()` 即进入 `ums_clc_wait_msg()` 等待 CLC 报文。

### 4. CLC 报文头与状态机消息类型

所有 CLC 报文以 8 字节 `ums_clc_msg_hdr` 开头，尾部带 `ums_clc_msg_trail`（4 字节 eyecatcher）：

- `eyecatcher`（4 字节）：EBCDIC `"UMSR"`，即 `{ '\xe4', '\xd4', '\xe2', '\xd9' }`
- `type`（1 字节，位于 `ums_clc_msg_hdr`）：
  - `0x01`：`UMS_CLC_PROPOSAL`
  - `0x02`：`UMS_CLC_ACCEPT`
  - `0x03`：`UMS_CLC_CONFIRM`
  - `0x04`：`UMS_CLC_DECLINE`
- `length`（2 字节大端）：整个 CLC 报文总长度（含头与尾）

## 使用方式

编写 C 测试程序时引入上述回环路由与 raw TCP+SMC 握手逻辑，通过 `handbooks/compile-poc/SKILL.md` 静态编译为 ARM64 ELF，再由 `handbooks/run-poc/SKILL.md` 在 QEMU 中运行并检查串口日志中的 `BUG: KASAN:` 或协议状态输出。
