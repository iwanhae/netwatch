# netwatch Test Suite

This directory contains TAP (Test Anything Protocol) based end-to-end tests for the netwatch eBPF network monitoring tool.

## Test Structure

```
tests/
├── e2e.sh              # Main E2E tests (10 tests)
├── feature_tests.sh     # Advanced feature tests (5 tests)
├── test_helper.py       # Helper for generating network traffic
└── run_all.sh          # Test runner that executes all test suites
```

## Running Tests

### Run all tests
```bash
make test
```

Or directly:
```bash
./tests/run_all.sh
```

### Run specific test suite
```bash
# E2E tests only
make e2e
./tests/e2e.sh

# Feature tests only
make features
./tests/feature_tests.sh
```

## Test Coverage

### E2E Tests (10 tests)
1. Binary exists and is executable
2. BPF object file built
3. netwatch starts and runs
4. Core socket probes attached (sock_sendmsg, sock_recvmsg)
5. Display headers shown correctly
6. Socket send/recv traffic captured
7. TX bytes tracked
8. Process name captured
9. Real-time display updates working
10. Clean shutdown

### Feature Tests (5 tests)
1. sendfile traffic captured (if kernel supports)
2. sendfile probe attachment checked
3. No crashes during traffic capture
4. Multiple instances can run
5. Large file transfer tracked (if kernel supports)

## Test Output

Tests use TAP format:
- `ok N - description` - Test passed
- `not ok N - description` - Test failed
- `ok N - # SKIP description` - Test skipped (kernel feature unavailable)

### Example Output
```
TAP version 13
1..10
ok 1 - netwatch binary exists
ok 2 - BPF object file built
...
# === Tests Complete ===
```

## Test Environment Requirements

- Linux kernel with eBPF support (5.0+)
- Root/sudo privileges
- Python 3 with socket module
- clang and libbpf for building

## Troubleshooting

### Tests timeout or hang
- Kill any lingering netwatch processes: `sudo pkill netwatch`
- Clean test files: `make clean`
- Check for resource conflicts

### "SKIPPED" tests
- Some tests for advanced features (sendfile, splice) may be skipped
  if the kernel doesn't support these system calls
- This is expected behavior - core functionality is still tested

### Permission denied
- Ensure tests are run with: `sudo`
- Check SELinux/AppArmor policies if running on secure systems

## Continuous Integration

The TAP format makes it easy to integrate with CI/CD systems:
- GitHub Actions
- GitLab CI
- Jenkins
- Travis CI

Example CI integration:
```yaml
- name: Run tests
  run: |
    sudo make test
  continue-on-error: false
```
