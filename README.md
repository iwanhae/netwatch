# netwatch

netwatch is an eBPF-based CLI tool for monitoring network traffic (Mbps) by process (PID) on Linux systems.

## Features

- Real-time network traffic monitoring
- Tracks traffic per process (PID and command name)
- Displays TX (transmit) and RX (receive) rates in Mbps
- Shows total bytes transferred
- Uses eBPF kprobes for efficient monitoring
- Minimal overhead

## Requirements

- Linux kernel with eBPF support (kernel 5.0+ recommended)
- Root privileges (required for eBPF operations)
- libbpf and clang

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

This will create the `netwatch` executable.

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

1. **kprobe on tcp_sendmsg**: Tracks transmitted data as it's sent
2. **kretprobe on tcp_cleanup_rbuf**: Tracks received data as it's processed

The eBPF program runs in the kernel space and collects statistics per process. The user-space component reads these statistics and displays them in real-time.

## Cleanup

Clean build artifacts:

```bash
make clean
```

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

## License

This project is provided as-is for educational and monitoring purposes.
