#!/bin/bash
set -e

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
    linux-tools-common

echo "Dependencies installed successfully!"
