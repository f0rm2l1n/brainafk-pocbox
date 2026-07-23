#!/usr/bin/env bash
set -euo pipefail

log_path="${BRAINAFK_UMDK_FAKE_UB_LOG:-/tmp/brainafk-umdk-fake-ub.log}"
rm -f "$log_path"

cat >/tmp/brainafk_fake_ub_check.c <<'C'
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

int main(void)
{
    char buf[8];
    int fd = open("/dev/uburma/brainafk_fake0", O_RDWR | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "open fake uburma failed: %s\n", strerror(errno));
        return 1;
    }
    if (ioctl(fd, 0x4241464bUL, buf) != 0) {
        fprintf(stderr, "fake uburma ioctl failed: %s\n", strerror(errno));
        return 2;
    }
    void *mapping = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE, fd, 0);
    if (mapping == MAP_FAILED) {
        fprintf(stderr, "fake uburma mmap failed: %s\n", strerror(errno));
        return 3;
    }
    if (read(fd, buf, sizeof(buf)) != (ssize_t)sizeof(buf)) {
        fprintf(stderr, "fake uburma read failed\n");
        return 4;
    }
    if (write(fd, "ok", 2) != 2) {
        fprintf(stderr, "fake uburma write failed\n");
        return 5;
    }
    close(fd);
    puts("BrainAFK UMDK fake UB provider ready");
    return 0;
}
C

cc -O2 -Wall -Wextra -o /tmp/brainafk_fake_ub_check /tmp/brainafk_fake_ub_check.c
/tmp/brainafk_fake_ub_check

if ! grep -q "fake_ub ioctl" "$log_path"; then
  echo "fake UB preload did not record ioctl activity at $log_path" >&2
  exit 6
fi

printf '{"fake_ub_preload":true,"control_plane_fixture":true,"log_path":"%s"}\n' "$log_path"
