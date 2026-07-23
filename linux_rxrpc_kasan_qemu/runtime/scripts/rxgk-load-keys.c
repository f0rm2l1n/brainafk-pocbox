#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

#ifndef KEY_SPEC_USER_KEYRING
#define KEY_SPEC_USER_KEYRING -4
#endif

#define LAB_ROOT "/opt/brainafk/rxgk-lab"
#define SERVER_KEYRING "brainafk_rxgk_server"
#define SERVER_DESC "7001:6:1:17"
#define CLIENT_DESC "brainafk@local"

static long add_key_sys(const char *type, const char *desc, const void *payload,
			size_t plen, int32_t ringid)
{
	return syscall(__NR_add_key, type, desc, payload, plen, ringid);
}

static unsigned char *read_file(const char *path, size_t *size)
{
	struct stat st;
	unsigned char *buf;
	FILE *f;

	if (stat(path, &st) < 0) {
		perror(path);
		return NULL;
	}
	if (st.st_size <= 0) {
		fprintf(stderr, "%s: empty payload\n", path);
		return NULL;
	}
	f = fopen(path, "rb");
	if (!f) {
		perror(path);
		return NULL;
	}
	buf = malloc((size_t)st.st_size);
	if (!buf) {
		fclose(f);
		perror("malloc");
		return NULL;
	}
	if (fread(buf, 1, (size_t)st.st_size, f) != (size_t)st.st_size) {
		perror(path);
		free(buf);
		fclose(f);
		return NULL;
	}
	fclose(f);
	*size = (size_t)st.st_size;
	return buf;
}

static int load_payload(const char *type, const char *desc, const char *path,
			int32_t ringid)
{
	unsigned char *payload;
	size_t size = 0;
	long serial;

	payload = read_file(path, &size);
	if (!payload)
		return 1;
	serial = add_key_sys(type, desc, payload, size, ringid);
	free(payload);
	if (serial < 0) {
		fprintf(stderr, "add_key(%s,%s,%s) failed: %s\n",
			type, desc, path, strerror(errno));
		return 1;
	}
	printf("%s key '%s' loaded as serial %ld from %s\n",
	       type, desc, serial, path);
	return 0;
}

int main(void)
{
	long keyring;
	int failed = 0;

	keyring = add_key_sys("keyring", SERVER_KEYRING, NULL, 0,
			      KEY_SPEC_USER_KEYRING);
	if (keyring < 0) {
		fprintf(stderr, "add_key(keyring,%s) failed: %s\n",
			SERVER_KEYRING, strerror(errno));
		return 1;
	}
	printf("server keyring '%s' serial %ld\n", SERVER_KEYRING, keyring);

	failed |= load_payload(
		"rxrpc_s",
		SERVER_DESC,
		LAB_ROOT "/payloads/rxgk-server-aes128.key",
		(int32_t)keyring);
	failed |= load_payload(
		"rxrpc",
		CLIENT_DESC,
		LAB_ROOT "/payloads/rxgk-client-token.xdr",
		KEY_SPEC_USER_KEYRING);

	if (failed)
		return 1;

	printf("Use setsockopt(RXRPC_SECURITY_KEYRING, \"%s\") on server sockets.\n",
	       SERVER_KEYRING);
	printf("Use the client rxrpc key description '%s' for YFS-RxGK clients.\n",
	       CLIENT_DESC);
	return 0;
}
