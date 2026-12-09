CC ?= gcc
CFLAGS ?= -Wall -Wextra -O1 -g -fPIC -fno-omit-frame-pointer -fsanitize=address \
  -DNO_SSL -DUSE_WEBSOCKET -DUSE_ZLIB -DMG_EXPERIMENTAL_INTERFACES -Iinclude
LDFLAGS ?= -shared -fsanitize=address
LIBS ?= -lz -lpthread -ldl

TARGET ?= libcivetweb.so

all: $(TARGET)

$(TARGET): src/civetweb.c include/civetweb.h
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ src/civetweb.c $(LIBS)

clean:
	rm -f $(TARGET)
