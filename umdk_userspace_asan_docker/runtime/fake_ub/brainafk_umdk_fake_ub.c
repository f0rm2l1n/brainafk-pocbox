#define _GNU_SOURCE

#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

#ifndef MAP_ANONYMOUS
#define MAP_ANONYMOUS MAP_ANON
#endif

static int fake_fds[1024];
static __thread int in_hook;

static void log_msg(const char *fmt, ...)
{
	const char *path = getenv("BRAINAFK_UMDK_FAKE_UB_LOG");
	FILE *f;
	va_list ap;

	if (!path || !*path || in_hook)
		return;
	in_hook = 1;
	f = fopen(path, "a");
	if (!f) {
		in_hook = 0;
		return;
	}
	va_start(ap, fmt);
	vfprintf(f, fmt, ap);
	va_end(ap);
	fputc('\n', f);
	fclose(f);
	in_hook = 0;
}

static bool is_fake_path(const char *path)
{
	if (!path)
		return false;
	return strstr(path, "/dev/uburma") != NULL ||
	       strstr(path, "/dev/ubcore") != NULL ||
	       strstr(path, "/dev/ub/") != NULL;
}

static bool is_fake_fd(int fd)
{
	return fd >= 0 && fd < (int)(sizeof(fake_fds) / sizeof(fake_fds[0])) && fake_fds[fd];
}

static void mark_fake_fd(int fd)
{
	if (fd >= 0 && fd < (int)(sizeof(fake_fds) / sizeof(fake_fds[0])))
		fake_fds[fd] = 1;
}

static void unmark_fake_fd(int fd)
{
	if (fd >= 0 && fd < (int)(sizeof(fake_fds) / sizeof(fake_fds[0])))
		fake_fds[fd] = 0;
}

static int real_open_devnull(int flags)
{
	static int (*real_open_fn)(const char *, int, ...) = NULL;
	int open_flags = flags & (O_CLOEXEC | O_NONBLOCK);

	if (!real_open_fn)
		real_open_fn = dlsym(RTLD_NEXT, "open");
	return real_open_fn("/dev/null", O_RDWR | open_flags);
}

int open(const char *path, int flags, ...)
{
	static int (*real_open_fn)(const char *, int, ...) = NULL;
	mode_t mode = 0;
	int fd;

	if (flags & O_CREAT) {
		va_list ap;
		va_start(ap, flags);
		mode = (mode_t)va_arg(ap, int);
		va_end(ap);
	}
	if (is_fake_path(path)) {
		fd = real_open_devnull(flags);
		mark_fake_fd(fd);
		log_msg("fake_ub open path=%s fd=%d", path, fd);
		return fd;
	}
	if (!real_open_fn)
		real_open_fn = dlsym(RTLD_NEXT, "open");
	if (flags & O_CREAT)
		return real_open_fn(path, flags, mode);
	return real_open_fn(path, flags);
}

int open64(const char *path, int flags, ...)
{
	static int (*real_open64_fn)(const char *, int, ...) = NULL;
	mode_t mode = 0;
	int fd;

	if (flags & O_CREAT) {
		va_list ap;
		va_start(ap, flags);
		mode = (mode_t)va_arg(ap, int);
		va_end(ap);
	}
	if (is_fake_path(path)) {
		fd = real_open_devnull(flags);
		mark_fake_fd(fd);
		log_msg("fake_ub open64 path=%s fd=%d", path, fd);
		return fd;
	}
	if (!real_open64_fn)
		real_open64_fn = dlsym(RTLD_NEXT, "open64");
	if (flags & O_CREAT)
		return real_open64_fn(path, flags, mode);
	return real_open64_fn(path, flags);
}

int openat(int dirfd, const char *path, int flags, ...)
{
	static int (*real_openat_fn)(int, const char *, int, ...) = NULL;
	mode_t mode = 0;
	int fd;

	if (flags & O_CREAT) {
		va_list ap;
		va_start(ap, flags);
		mode = (mode_t)va_arg(ap, int);
		va_end(ap);
	}
	if (is_fake_path(path)) {
		fd = real_open_devnull(flags);
		mark_fake_fd(fd);
		log_msg("fake_ub openat path=%s fd=%d", path, fd);
		return fd;
	}
	if (!real_openat_fn)
		real_openat_fn = dlsym(RTLD_NEXT, "openat");
	if (flags & O_CREAT)
		return real_openat_fn(dirfd, path, flags, mode);
	return real_openat_fn(dirfd, path, flags);
}

int close(int fd)
{
	static int (*real_close_fn)(int) = NULL;

	if (!real_close_fn)
		real_close_fn = dlsym(RTLD_NEXT, "close");
	if (is_fake_fd(fd)) {
		log_msg("fake_ub close fd=%d", fd);
		unmark_fake_fd(fd);
	}
	return real_close_fn(fd);
}

int ioctl(int fd, unsigned long request, ...)
{
	static int (*real_ioctl_fn)(int, unsigned long, void *) = NULL;
	void *arg = NULL;
	va_list ap;

	va_start(ap, request);
	arg = va_arg(ap, void *);
	va_end(ap);
	if (is_fake_fd(fd)) {
		(void)arg;
		log_msg("fake_ub ioctl fd=%d request=0x%lx", fd, request);
		return 0;
	}
	if (!real_ioctl_fn)
		real_ioctl_fn = dlsym(RTLD_NEXT, "ioctl");
	return real_ioctl_fn(fd, request, arg);
}

void *mmap(void *addr, size_t length, int prot, int flags, int fd, off_t offset)
{
	static void *(*real_mmap_fn)(void *, size_t, int, int, int, off_t) = NULL;

	if (!real_mmap_fn)
		real_mmap_fn = dlsym(RTLD_NEXT, "mmap");
	if (is_fake_fd(fd)) {
		log_msg("fake_ub mmap fd=%d length=%zu", fd, length);
		return real_mmap_fn(addr, length, prot, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	}
	return real_mmap_fn(addr, length, prot, flags, fd, offset);
}

ssize_t read(int fd, void *buf, size_t count)
{
	static ssize_t (*real_read_fn)(int, void *, size_t) = NULL;

	if (is_fake_fd(fd)) {
		if (buf && count)
			memset(buf, 0, count);
		log_msg("fake_ub read fd=%d count=%zu", fd, count);
		return (ssize_t)count;
	}
	if (!real_read_fn)
		real_read_fn = dlsym(RTLD_NEXT, "read");
	return real_read_fn(fd, buf, count);
}

ssize_t write(int fd, const void *buf, size_t count)
{
	static ssize_t (*real_write_fn)(int, const void *, size_t) = NULL;

	if (is_fake_fd(fd)) {
		(void)buf;
		log_msg("fake_ub write fd=%d count=%zu", fd, count);
		return (ssize_t)count;
	}
	if (!real_write_fn)
		real_write_fn = dlsym(RTLD_NEXT, "write");
	return real_write_fn(fd, buf, count);
}
