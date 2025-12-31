#!/bin/bash
set -e

# This script installs build-time dependencies only.
# The resulting netwatch binary is statically linked and requires
# no runtime dependencies on the target system (except kernel 5.0+).

echo "Installing eBPF development dependencies..."

apt-get update
apt-get install -y \
    clang \
    llvm \
    libbpf-dev \
    libbpfcc-dev \
    linux-headers-$(uname -r) \
    build-essential \
    make \
    pkg-config \
    linux-tools-common \
    xxd

echo "Dependencies installed successfully!"
