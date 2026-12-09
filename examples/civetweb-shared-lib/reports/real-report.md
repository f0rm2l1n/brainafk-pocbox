# 漏洞报告：CivetWeb WebSocket `permessage-deflate` RSV1 Trailer 堆缓冲区溢出

## 摘要

CivetWeb（v1.16，提交 `d7ba35bb`）在启用 `USE_WEBSOCKET`、`USE_ZLIB` 与 `MG_EXPERIMENTAL_INTERFACES` 时，`src/civetweb.c` 中的 `read_websocket()` 函数在处理带 `RSV1` 压缩标志的 WebSocket 帧时存在堆缓冲区越界写（CWE-787）。

服务端按客户端声明的帧长度 `data_len` 分配并读取 payload 后，若检测到压缩标志，会在 `data[data_len]` 至 `data[data_len + 3]` 处直接写入 4 字节 zlib sync-flush trailer（`0x00 0x00 0xff 0xff`），未预先为这 4 字节分配空间，导致精确可控的 4 字节堆越界写。

## 受影响组件

- 源码：`src/civetweb.c`（`read_websocket()`）、`include/civetweb.h`
- 共享库：`libcivetweb.so`（启用 `-DUSE_WEBSOCKET -DUSE_ZLIB -DMG_EXPERIMENTAL_INTERFACES -DNO_SSL`）

## 触发条件

1. 通过 `mg_start()` 启动启用 WebSocket 的 CivetWeb 服务（可启用 `permessage-deflate` 或直接发送带 `RSV1=1` 的 WebSocket 帧）。
2. 客户端完成 HTTP Upgrade 到 WebSocket 握手。
3. 发送一个设置了 `RSV1`（首字节 `0xc1` 或 `0xc2`）且带有效 mask 的 WebSocket 帧（例如 payload 长度 `4097`）。

## 预期现象

在启用 AddressSanitizer（ASan）的 `libcivetweb.so` 下，服务端在 `read_websocket()` 处触发 `ERROR: AddressSanitizer: heap-buffer-overflow`（WRITE of size 1 / 4），并打印 `read_websocket` 调用栈。
