CC = clang
CFLAGS_USER = -g -O2 -Wall -I/usr/include/bpf
LDFLAGS = -lbpf -lelf

.PHONY: all clean

all: netwatch

netwatch: netwatch_kern.o netwatch.c
	$(CC) $(CFLAGS_USER) -o $@ netwatch.c $(LDFLAGS)

netwatch_kern.o: netwatch_kern.c netwatch.h vmlinux.h
	$(CC) -O2 -g -target bpf -D__TARGET_ARCH_x86 \
		-I/usr/include \
		-c $< -o $@

clean:
	rm -f netwatch netwatch_kern.o
