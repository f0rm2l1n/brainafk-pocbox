# zhongjing_sec_vuln_ioctl 使用攻击者可控长度无边界写入固定 64 字节内核堆缓冲区（越界写）

## 1. 漏洞类型（CWE）

- **CWE-787: Out-of-bounds Write（越界写）**。
- 越界写发生在内核态，由攻击者可控的长度和攻击者可控的字节内容共同驱动；写入越过 64 字节
  kmalloc 缓冲区边界后落在 slab 相邻对象上，可造成内核内存破坏（可用性破坏、受控写原语，
  具备提权面）。

## 2. 根因分析

### 2.1 缺陷位置

`src/vuln_misc.c` 的 ioctl 处理函数 `zhongjing_sec_vuln_ioctl`（`vuln_misc.c:15-56`）：

```c
#define ZHONGJING_SEC_BUF_SIZE 64U
...
kbuf = kmalloc(ZHONGJING_SEC_BUF_SIZE, GFP_KERNEL);   /* 固定 64 字节 */
...
for (i = 0; i < req.len; ++i) {                        /* req.len 完全来自用户态 */
    kbuf[i] = ubuf[i];                                 /* 无上限校验的越界写 */
}
```

- `req` 经 `copy_from_user` 从用户态拷入，结构
  `struct { u32 len; u32 reserved; u64 user_ptr; }` 的字段全部由调用者控制；
- 前置校验只拒绝 `len == 0` 与 `user_ptr == 0`（`vuln_misc.c:29-31`），**没有把 `len` 与
  `ZHONGJING_SEC_BUF_SIZE` 比较**；
- `ubuf = memdup_user(u64_to_user_ptr(req.user_ptr), req.len)`（`vuln_misc.c:36`）会按
  `req.len` 从用户区成功拷贝任意长度数据；
- 随后的 `for (i = 0; i < req.len; ++i) kbuf[i] = ubuf[i]` 把这 `req.len` 字节写入 64 字节
  堆缓冲区。当 `req.len > 64` 时越过 `kbuf` 末尾继续写，写入的字节内容来自攻击者缓冲区。

### 2.2 攻击路径

1. 任意本地进程打开 misc 设备 `/dev/zhongjing-sec_misc`（模块以 mode 0666 注册，
   devtmpfs 节点对任意 uid 可读写）。
2. 构造 ioctl 请求：`len` 取大于 64 的值（如 128），`user_ptr` 指向一段调用者可读、内容可控
   的用户态内存；`reserved` 置零。
3. 触发 `ZHONGJING_SEC_VULN_IOCTL_TRIGGER`。
4. 内核把 `len` 字节从用户区拷入 `ubuf`，再逐字节写入 64 字节的 `kbuf`，越过缓冲区边界。

### 2.3 影响

- 越界写入紧邻 `kmalloc(64)` 对象的 slab 内存，可破坏同 slab 其他对象及其元数据，导致内核
  崩溃；写入长度与内容都由攻击者控制，具备进一步塑造成受控写/提权的条件。
- 越界长度等于 `req.len - 64`；例如 `len = 128` 即在缓冲区之后写 64 个任意字节。

## 3. 触发条件

- 内核加载了该模块，且 `/dev/zhongjing-sec_misc` 节点存在（模块 init 成功）。
- 本地 unprivileged 进程可打开该设备节点（mode 0666，具体权限还取决于部署侧 udev 规则）。
- ioctl ABI 见 `src/zhongjing_sec_vuln_ioctl.h`：
  magic `0xBA`、nr `0x1`、参数为上述 16 字节结构体。

## 4. 修复建议

- 在进入拷贝循环前校验 `req.len <= ZHONGJING_SEC_BUF_SIZE`，或按 `req.len` 分配 `kbuf`；
- 避免 `memdup_user` 后再拷入固定大小缓冲区这类二次拷贝，直接使用 `copy_from_user`
  写入目标缓冲区；
- 对 misc 设备权限按最小权限收紧（仅在确有需要时使用 0666）。