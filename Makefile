CC = clang
CFLAGS_USER = -g -O2 -Wall -I/usr/include/bpf
LDFLAGS = -lbpf -lelf

.PHONY: all clean test e2e

all: netwatch

netwatch: netwatch_kern.o netwatch.c
	$(CC) $(CFLAGS_USER) -o $@ netwatch.c $(LDFLAGS)

netwatch_kern.o: netwatch_kern.c netwatch.h vmlinux.h
	$(CC) -O2 -g -target bpf -D__TARGET_ARCH_x86 \
		-I/usr/include \
		-c $< -o $@

test: netwatch
	@echo "Running all tests..."
	@./tests/run_all.sh

e2e: netwatch
	@echo "Running e2e tests..."
	@cd tests && ./e2e.sh

features: netwatch
	@echo "Running feature tests..."
	@./tests/feature_tests.sh

clean:
	rm -f netwatch netwatch_kern.o
	rm -rf tests/tmp
	rm -f /tmp/testfile.bin /tmp/largefile.bin /tmp/netwatch.log /tmp/netwatch2.log
	rm -f /tmp/feature_test*.log /tmp/feature_test*.py /tmp/test_data.bin

results:
	@cat tests/TEST_RESULTS.md

.PHONY: all clean test e2e features results
