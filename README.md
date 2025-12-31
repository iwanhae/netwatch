# netwatch

netwatch is an eBPF-based CLI tool for monitoring network traffic (Mbps) by process (PID) on Linux systems.

## Features

- Real-time network traffic monitoring
- Tracks traffic per process (PID and command name)
- Displays TX (transmit) and RX (receive) rates in Mbps
- Shows total bytes transferred
- Uses eBPF kprobes for efficient monitoring
- Minimal overhead
- Monitors multiple data transfer methods:
  - Socket send/recv operations (`sock_sendmsg`, `sock_recvmsg`)
  - File transfers (`sendfile`)
  - Splice operations (`splice`, `vmsplice`)

## Requirements

- Linux kernel with eBPF support (kernel 5.0+ recommended)
- Root privileges (required for eBPF operations)
- Build dependencies: libbpf, clang, xxd (only needed for building)
- No runtime dependencies required (binary is statically linked)

## Installation

Run the setup script to install dependencies:

```bash
bash setup.bash
```

## Building

Build the project:

```bash
make
```

This will create a static `netwatch` executable (~2.2MB). The binary is standalone and can be copied to any compatible Linux system without installing dependencies.

## Usage

Run netwatch with root privileges:

```bash
sudo ./netwatch
```

The tool will display a real-time table showing:

- **PID**: Process ID
- **COMM**: Process command name
- **TX (Mbps)**: Transmit rate in megabits per second
- **RX (Mbps)**: Receive rate in megabits per second
- **TOTAL (Mbps)**: Combined transmit and receive rate
- **TX BYTES**: Total bytes transmitted
- **RX BYTES**: Total bytes received

Press `Ctrl+C` to stop monitoring.

## How it Works

netwatch uses eBPF kprobes to hook into the kernel networking stack:

1. **kprobe on sock_sendmsg**: Tracks transmitted data as it's sent via sockets
2. **kretprobe on sock_recvmsg**: Tracks received data as it's processed via sockets
3. **kretprobe on sendfile**: Tracks file-to-socket transfers (used by web servers)
4. **kretprobe on splice**: Tracks pipe-to-pipe/pipe-to-socket data transfers
5. **kretprobe on vmsplice**: Tracks user memory-to-pipe data transfers

These hooks capture data at the kernel level, ensuring all network traffic is tracked regardless of application-level protocol or method used.

### Monitoring Methods

The tool monitors several kernel functions:

| Method | Function | Use Case |
|--------|----------|----------|
| Socket I/O | `sock_sendmsg`, `sock_recvmsg` | Standard TCP/UDP send/recv |
| File Transfer | `sendfile` | Efficient file serving (web servers) |
| Splice | `splice` | Zero-copy data transfer between file descriptors |
| Vmsplice | `vmsplice` | Zero-copy transfer from user memory to pipe |

## Cleanup

Clean build artifacts:

```bash
make clean
```

## Testing

Run the complete test suite:

```bash
make test
```

Or run specific test suites:

```bash
# E2E tests (basic functionality)
make e2e

# Feature tests (advanced features)
make features
```

The test suite uses TAP (Test Anything Protocol) for easy CI/CD integration and provides:

- **15 tests** across E2E and feature test suites
- Validates socket send/recv, sendfile, splice, vmsplice
- Checks traffic capture, TX/RX tracking, process identification
- Tests clean startup/shutdown and error handling

See `tests/README.md` for detailed test documentation.

## Files

- `netwatch_kern.c` - eBPF kernel-space code
- `netwatch.c` - User-space loader and display code
- `netwatch.h` - Shared header with data structures
- `vmlinux.h` - Generated kernel type definitions (auto-generated)
- `Makefile` - Build configuration
- `setup.bash` - Dependency installation script

## Troubleshooting

If you get "permission denied" errors, ensure you're running as root:

```bash
sudo ./netwatch
```

If the kernel doesn't support eBPF, ensure you're running a recent kernel (5.0+):

```bash
uname -r
```

Some probes may fail to attach depending on kernel version. The tool will display warnings for these but continue with available probes.

## License

This project is provided as-is for educational and monitoring purposes.
