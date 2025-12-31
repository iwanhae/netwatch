#!/usr/bin/env python3
"""
Test helper to generate different types of network traffic.
Used by TAP-based e2e tests for netwatch.
"""
import socket
import os
import sys
import time
import struct

def socket_send_recv(host, port, data, is_server=False):
    """Standard socket send/recv test."""
    if is_server:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind((host, port))
        s.listen(1)
        conn, addr = s.accept()
        conn.recv(1024)
        conn.send(data)
        conn.close()
        s.close()
    else:
        time.sleep(0.5)
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.connect((host, port))
        s.send(data)
        s.recv(1024)
        s.close()

def socket_sendfile(host, port, filename, is_server=False):
    """Sendfile test - uses os.sendfile for zero-copy transfer."""
    if is_server:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind((host, port))
        s.listen(1)
        conn, addr = s.accept()
        # Read some data just to clear buffer
        conn.recv(1)
        conn.close()
        s.close()
    else:
        time.sleep(0.5)
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.connect((host, port))
        f = open(filename, 'rb')
        os.sendfile(s.fileno(), f.fileno(), 0, os.path.getsize(filename))
        f.close()
        s.close()

def socket_splice(host, port, data, is_server=False):
    """Splice test using splice system call."""
    try:
        import ctypes
        LIBC = ctypes.CDLL("libc.so.6")
        splice = LIBC.splice
        splice.argtypes = [ctypes.c_int, ctypes.c_void_p,
                        ctypes.c_int, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_ulong]
        splice.restype = ctypes.c_ssize_t
    except:
        print("# Warning: splice not available", file=sys.stderr)
        return

    SPLICE_F_MOVE = 1
    SPLICE_F_MORE = 2
    PIPE_CAPACITY = 65536

    if is_server:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind((host, port))
        s.listen(1)
        conn, addr = s.accept()
        conn.recv(1024)
        conn.close()
        s.close()
    else:
        time.sleep(0.5)
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.connect((host, port))

        # Create pipe for splice
        pipe_fds = os.pipe()

        # Write data to pipe
        os.write(pipe_fds[1], data)
        os.close(pipe_fds[1])

        # Splice from pipe to socket
        total = 0
        remaining = len(data)
        while remaining > 0:
            count = splice(pipe_fds[0], None, s.fileno(), None,
                         min(remaining, PIPE_CAPACITY), SPLICE_F_MOVE)
            if count <= 0:
                break
            remaining -= count
            total += count

        os.close(pipe_fds[0])
        s.close()

def socket_vmsplice(host, port, data, is_server=False):
    """Vmsplice test using vmsplice system call."""
    try:
        import ctypes
        LIBC = ctypes.CDLL("libc.so.6")
        vmsplice = LIBC.vmsplice
        vmsplice.argtypes = [ctypes.c_int, ctypes.c_void_p,
                            ctypes.c_ulong, ctypes.c_ulong]
        vmsplice.restype = ctypes.c_ssize_t

        import array
    except:
        print("# Warning: vmsplice not available", file=sys.stderr)
        return

    SPLICE_F_MOVE = 1
    SPLICE_F_MORE = 2
    PIPE_CAPACITY = 65536

    if is_server:
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind((host, port))
        s.listen(1)
        conn, addr = s.accept()
        conn.recv(1024)
        conn.close()
        s.close()
    else:
        time.sleep(0.5)
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.connect((host, port))

        # Create pipe
        pipe_fds = os.pipe()
        os.close(pipe_fds[0])  # Close read end

        # Use vmsplice to write data to pipe
        buf = array.array('B', data)
        iov = (ctypes.c_void_p * 1)()
        iov[0] = ctypes.addressof(buf)

        total = 0
        remaining = len(data)
        while remaining > 0:
            count = vmsplice(pipe_fds[1], iov, 1, SPLICE_F_MOVE)
            if count <= 0:
                break
            remaining -= count
            total += count

        os.close(pipe_fds[1])
        s.close()

if __name__ == "__main__":
    # Simple test
    host = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 12345
    test_type = sys.argv[3] if len(sys.argv) > 3 else "socket"

    data = b"x" * 1024 * 10  # 10KB

    if test_type == "socket":
        socket_send_recv(host, port, data, is_server=True)
    elif test_type == "sendfile":
        # Create test file
        with open("/tmp/testfile.bin", "wb") as f:
            f.write(data)
        socket_sendfile(host, port, "/tmp/testfile.bin", is_server=True)
    elif test_type == "splice":
        socket_splice(host, port, data, is_server=True)
    elif test_type == "vmsplice":
        socket_vmsplice(host, port, data, is_server=True)
