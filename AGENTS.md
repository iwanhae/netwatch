# AGENTS.md

This file provides context for the next AI coding session (Crush/Cursor/Windsurf) working on the **netwatch** project.

---

## Project Overview

**netwatch** is an eBPF-based CLI tool for monitoring network traffic (Mbps) by process (PID) on Linux systems.

### Key Characteristics
- Uses eBPF kprobes for kernel-level network monitoring
- Tracks TX/RX bytes per process in real-time
- Supports multiple data transfer methods: socket I/O, sendfile, splice, vmsplice
- Minimal overhead, runs entirely in kernel space for collection
- TAP-based test suite with 100% pass rate

---

## Current State

### ✅ Completed Features

1. **Core Monitoring**
   - Socket send/recv tracking (`sock_sendmsg`, `sock_recvmsg`)
   - TX/RX byte counting per process
   - Process identification (PID + COMM name)
   - Real-time display with MBps calculation
   - ANSI color-coded output

2. **Advanced Features**
   - sendfile tracking (`__x64_sys_sendfile64`, `do_sendfile`)
   - splice tracking (`__x64_sys_splice`)
   - vmsplice tracking (`__x64_sys_vmsplice`)
   - Zero-copy transfer monitoring

3. **Testing Framework**
   - TAP (Test Anything Protocol) based
   - 15 tests (10 E2E + 5 feature tests)
   - 100% pass rate (15/15)
   - CI/CD ready

4. **Build System**
   - Makefile with targets: `all`, `test`, `e2e`, `features`, `clean`
   - Static linking by default (truly standalone)
   - Auto-embeds netwatch_kern.o into binary using xxd
   - Auto-generates vmlinux.h for kernel types
   - No buffering for test reliability

---

## File Structure

```
netwatch/
├── netwatch.c              # User-space loader + display logic
├── netwatch.h             # Shared data structures
├── netwatch_kern.c        # eBPF kernel-space code
├── vmlinux.h             # Auto-generated kernel types (3MB)
├── Makefile               # Build system
├── setup.bash             # Dependency installation
├── .gitignore             # Build artifacts ignored
├── README.md              # User documentation
├── TESTING_FRAMEWORK.md   # Test documentation
└── tests/
    ├── e2e.sh            # Core E2E tests (10 tests)
    ├── feature_tests.sh   # Advanced feature tests (5 tests)
    ├── test_helper.py     # Python traffic generator
    ├── run_all.sh        # Master test runner
    ├── README.md         # Test documentation
    ├── TEST_RESULTS.md   # Latest results
    └── QUICK_START.md    # Quick reference
```

---

## Build Instructions

```bash
# Install dependencies (Ubuntu/Debian)
bash setup.bash

# Or manually
sudo apt install -y clang libbpf-dev linux-headers-$(uname -r) make xxd

# Build the project (static linking by default)
make

# Build artifacts
- netwatch           # 2.2MB static binary (portable, no external files)
- netwatch_kern.o    # 24KB eBPF object (not needed, bytecode embedded)
```

### Static Binary
The binary is always statically linked and truly standalone. It can be copied to any compatible Linux system:
- **No runtime library requirements** (libbpf, libelf, zlib, zstd, pthread all embedded)
- **No external files needed** (eBPF bytecode embedded in binary)
- Larger size (~2.2MB) due to bundled libraries
- Use for distribution or systems without build tools
- Requires kernel 5.0+ with eBPF support on target system

**Verify static linking:**
```bash
file netwatch  # Should show "statically linked"
ldd netwatch   # Should say "not a dynamic executable" (exit code 1)
```

---

## Testing Instructions

```bash
# Run all tests
make test

# Run specific suites
make e2e         # Core functionality (10 tests)
make features     # Advanced features (5 tests)

# View test results
make results

# Clean test artifacts
make clean
```

### Test Results Summary
- **Total**: 15 tests
- **Passed**: 15 (100%)
- **Failed**: 0
- **Covered**: All core features + advanced features

---

## Architecture

### Data Flow
```
Network Traffic
      ↓
Kernel Network Stack
      ↓
eBPF kprobes (netwatch_kern.c)
      ↓
BPF Hash Map (traffic_map)
      ↓
User-space Polling (netwatch.c)
      ↓
Display (ASCII table)
```

### Kernel Probes Attached

| Function | Type | Purpose |
|----------|------|---------|
| `sock_sendmsg` | kprobe | Track TX via socket send |
| `sock_recvmsg` | kretprobe | Track RX via socket recv |
| `__x64_sys_sendfile64` | kretprobe | Track TX via sendfile |
| `do_sendfile` | kretprobe | Track TX via sendfile (alternative) |
| `__x64_sys_splice` | kretprobe | Track TX via splice |
| `__x64_sys_vmsplice` | kretprobe | Track TX via vmsplice |

**Important**: Use `__x64_sys_*` names for syscall wrappers on x86_64. Generic names like `ksys_sendfile` don't exist in kernel 6.8.

---

## Data Structures

```c
// Traffic Key (map index)
struct traffic_key {
    __u32 pid;           // Process ID
    char comm[16];       // Process name
    __u32 ifindex;       // Interface index (unused, set to 0)
};

// Traffic Value (map data)
struct traffic_value {
    __u64 bytes;         // Total bytes
    __u64 packets;       // Total packets
    __u64 tx_bytes;     // Transmitted bytes
    __u64 tx_packets;    // Transmitted packets
    __u64 rx_bytes;     // Received bytes
    __u64 rx_packets;    // Received packets
};
```

---

## Known Issues & Workarounds

### 1. Kernel Function Name Variability
**Issue**: Different kernel versions use different function names for syscalls.

**Example**:
- Kernel 5.x: `__x64_sys_sendfile`
- Kernel 6.x: `__x64_sys_sendfile64`
- Some kernels: `ksys_sendfile` (doesn't work for kprobes)

**Workaround**: Probe multiple variants with graceful failure handling.

**Code Pattern**:
```c
SEC("kretprobe/__x64_sys_sendfile64")
SEC("kretprobe/__x64_sys_sendfile")
SEC("kretprobe/do_sendfile")
```

### 2. Output Buffering in Tests
**Issue**: stdout buffering causes test logs to be empty when netwatch is backgrounded.

**Fix**: Disable buffering in main():
```c
setvbuf(stdout, NULL, _IONBF, 0);
setvbuf(stderr, NULL, _IONBF, 0);
```

### 3. ANSI Escape Codes in Logs
**Issue**: Screen refresh codes (`\x1b[H`, `\x1b[2J`) break log parsing.

**Fix**: Filter ANSI codes in test scripts:
```bash
filter_ansi() {
    sed 's/\x1b\[[0-9;]*[a-zA-Z]//g'
}
```

---

## Development Guidelines

### Adding New Probes

1. **Check function name exists** in current kernel:
   ```bash
   grep -i <function> /proc/kallsyms | grep " T "
   ```

2. **Add kernel probe** in `netwatch_kern.c`:
   ```c
   SEC("kretprobe/<function>")
   int kretprobe_<name>(struct pt_regs *ctx) {
       ssize_t ret = PT_REGS_RC(ctx);
       if (ret <= 0) return 0;
       update_tx(ret);  // or update_rx(ret)
       return 0;
   }
   ```

3. **Add program finding** in `netwatch.c`:
   ```c
   prog = bpf_object__find_program_by_name(obj, "kretprobe_<function>");
   ```

4. **Add attachment** with error handling:
   ```c
   link = bpf_program__attach(prog);
   if (libbpf_get_error(link)) {
       printf("Warning: Could not attach to <function>\n");
       link = NULL;  // Continue with other probes
   }
   ```

5. **Add cleanup** in destroy section:
   ```c
   if (link) bpf_link__destroy(link);
   ```

### Testing New Features

1. **Add test in `tests/feature_tests.sh`**:
   ```bash
   # Generate traffic
   python3 -c "..." &
   PID=$!
   # Wait for capture
   wait_for_traffic $PID
   # Check results
   ok "feature working"
   ```

2. **Run full test suite**:
   ```bash
   make test
   ```

---

## Kernel Compatibility

### Tested On
- **Linux 6.8.0-90-generic** ✅ (Current development environment)
- **Architecture**: x86_64

### Requirements
- **Kernel**: 5.0+ (eBPF support)
- **Features**:
  - `CONFIG_KPROBES=y`
  - `CONFIG_FTRACE=y`
  - `CONFIG_KPROBE_EVENTS=y`

### Probing Strategy
Use syscall wrapper names (`__x64_sys_*`) as they:
1. Are stable across kernel versions
2. Are always exported for kprobes
3. Provide return values in kretprobe

---

## Quick Start for Next Session

### 1. Verify Environment
```bash
# Check kernel version
uname -r

# Verify kprobes enabled
grep CONFIG_KPROBES /boot/config-$(uname -r)

# Check available functions
grep sendfile /proc/kallsyms | grep " T "
```

### 2. Build & Test
```bash
cd /path/to/netwatch
make clean && make          # Static build (portable)
make test
```

### 3. Run the Tool
```bash
sudo ./netwatch

# In another terminal, generate traffic
curl -o /dev/null http://example.com
```

### 4. Check Current Functionality
```bash
# View attached probes (while running)
sudo cat /sys/kernel/debug/tracing/kprobe_events | grep netwatch

# View BPF maps
sudo bpftool map list | grep traffic
```

---

## Next Possible Improvements

### High Priority
1. **Filter Support**: Allow filtering by PID or COMM name
2. **Interface Tracking**: Track traffic per network interface
3. **Protocol Breakdown**: Show TCP vs UDP separately

### Medium Priority
1. **History Mode**: Save and replay historical traffic data
2. **Alerts**: Trigger alerts when bandwidth exceeds threshold
3. **JSON Output**: Add machine-readable output format

### Low Priority
1. **Web Interface**: Browser-based monitoring dashboard
2. **Integration**: Prometheus/Grafana metrics export
3. **Packet Inspection**: Basic packet header analysis

---

## Debugging Tips

### Kernel Logs
```bash
sudo dmesg -T | grep -i bpf
sudo dmesg -T | grep -i kprobe
```

### BPF Programs
```bash
sudo bpftool prog list | grep netwatch
sudo bpftool prog dump xlated id <ID>
```

### BPF Maps
```bash
sudo bpftool map list | grep traffic
sudo bpftool map dump name traffic_map
```

### Common Errors

**"No such file or directory" for kprobe**
- Function name doesn't exist in kernel
- Check `/proc/kallsyms` for correct name

**"Permission denied"**
- Need root/sudo for eBPF operations
- Check SELinux/AppArmor policies

**"Probe failed to attach"**
- Function may not be exported
- Try alternative function name (e.g., `__x64_sys_*`)

---

## Session Context

### Last Session Focus
1. Fixed kernel function names for sendfile/splice/vmsplice
2. Resolved "kernel support varies" confusion
3. Created comprehensive TAP test suite
4. Achieved 100% test pass rate (15/15)
5. Implemented static linking by default (removed dynamic linking option)
6. Embedded eBPF bytecode into binary (truly standalone)
7. Simplified Makefile - static linking is now the default

### Files Modified Recently
- `netwatch_kern.c`: Fixed probe names
- `netwatch.c`: Added sendfile64/do_sendfile probes; added embedded bytecode loading with bpf_object__open_mem()
- `tests/`: Created complete test framework
- `Makefile`: Made static linking the default; removed dynamic linking option; embedded bytecode via xxd
- `setup.bash`: Added xxd dependency for bytecode embedding

### Current Status
- ✅ All core features working
- ✅ All advanced features working
- ✅ All tests passing
- ✅ Static linking by default (verified: `ldd` reports "not a dynamic executable")
- ✅ No external files required on target system
- ✅ Production ready

---

## Contact & Resources

- **eBPF Documentation**: https://ebpf.io/
- **libbpf GitHub**: https://github.com/libbpf/libbpf
- **TAP Specification**: https://testanything.org/

---

**End of AGENTS.md**

*This document should be updated at the end of each crush session to maintain context.*
