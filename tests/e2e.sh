#!/usr/bin/env bash
# TAP (Test Anything Protocol) based e2e testing for netwatch
# Simplified version for reliability

set -e

# Get project directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# TAP Header
echo "TAP version 13"

# Test counter
TEST_NUM=0

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Test helpers
ok() {
    TEST_NUM=$((TEST_NUM + 1))
    echo -e "${GREEN}ok ${TEST_NUM}${NC} - $1"
}

not_ok() {
    TEST_NUM=$((TEST_NUM + 1))
    echo -e "${RED}not ok ${TEST_NUM}${NC} - $1"
    echo "# $2"
}

skip() {
    TEST_NUM=$((TEST_NUM + 1))
    echo -e "${YELLOW}ok ${TEST_NUM}${NC} - # SKIP $1"
}

info() {
    echo "# $1"
}

# Filter ANSI codes
filter_ansi() {
    sed 's/\x1b\[[0-9;]*[a-zA-Z]//g' 2>/dev/null || cat
}

# Cleanup
cleanup() {
    info "Cleaning up..."
    [ -n "$NETWATCH_PID" ] && kill $NETWATCH_PID 2>/dev/null || true
    pkill -9 -f "test_server" 2>/dev/null || true
    pkill -9 -f "test_client" 2>/dev/null || true
    rm -f /tmp/testfile.bin /tmp/test_server.py /tmp/test_client.py /tmp/netwatch.log 2>/dev/null || true
    wait 2>/dev/null || true
}

trap cleanup EXIT

# Plan
echo "1..10"
echo ""

info "=== Starting netwatch e2e tests ==="
echo ""

# Test 1: Binary exists
if [ -x "$PROJECT_DIR/netwatch" ]; then
    ok "netwatch binary exists"
else
    not_ok "netwatch binary exists" "Binary not found at $PROJECT_DIR/netwatch"
fi

# Test 2: Build produces object file
if [ -f "$PROJECT_DIR/netwatch_kern.o" ]; then
    ok "BPF object file built"
else
    not_ok "BPF object file built" "Object file not found"
fi

# Test 3: Start netwatch
info "Starting netwatch..."
cd "$PROJECT_DIR"
sudo ./netwatch -m 0 > /tmp/netwatch.log 2>&1 &
NETWATCH_PID=$!
sleep 4

if kill -0 $NETWATCH_PID 2>/dev/null; then
    ok "netwatch started and running"
else
    not_ok "netwatch started and running" "Process died"
fi

# Test 4: No probe attachment errors
if ! grep -q "Failed to attach.*sock_sendmsg" /tmp/netwatch.log 2>/dev/null && \
   ! grep -q "Failed to attach.*sock_recvmsg" /tmp/netwatch.log 2>/dev/null; then
    ok "core socket probes attached successfully"
else
    not_ok "core socket probes attached" "Probe attachment failed"
fi

# Test 5: Display output contains headers
if cat /tmp/netwatch.log 2>/dev/null | filter_ansi | grep -q "PID.*COMM.*TX.*RX"; then
    ok "display headers present"
else
    not_ok "display headers present" "Headers not in log"
fi

# Test 6: Generate traffic and capture it
info "Generating test traffic..."

# Create simple test servers/clients
cat > /tmp/test_server.py << 'EOF'
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('127.0.0.1', 54320))
s.listen(5)
for i in range(3):
    conn, addr = s.accept()
    data = conn.recv(8192)
    conn.send(b'ack')
    conn.close()
s.close()
EOF

cat > /tmp/test_client.py << 'EOF'
import socket
import time
for i in range(3):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.connect(('127.0.0.1', 54320))
    s.send(b'x' * 5000)
    s.recv(8192)
    s.close()
    time.sleep(0.5)
EOF

python3 /tmp/test_server.py 2>/dev/null &
SERVER_PID=$!

sleep 1
python3 /tmp/test_client.py 2>/dev/null &
CLIENT_PID=$!

sleep 4

# Check if client PID captured
if cat /tmp/netwatch.log 2>/dev/null | filter_ansi | grep -q "$CLIENT_PID"; then
    ok "traffic captured for test client"
else
    not_ok "traffic captured for test client" "PID $CLIENT_PID not in log"
fi

# Test 7: TX bytes tracked
TX=$(cat /tmp/netwatch.log 2>/dev/null | filter_ansi | grep "$CLIENT_PID" | tail -1 | awk '{print $7}')
if [ -n "$TX" ] && [ "$TX" -gt 0 ]; then
    ok "TX bytes tracked ($TX)"
else
    not_ok "TX bytes tracked" "TX value: $TX"
fi

# Test 8: Process name captured
if cat /tmp/netwatch.log 2>/dev/null | filter_ansi | grep "$CLIENT_PID" | grep -q "python3"; then
    ok "process name captured (python3)"
else
    not_ok "process name captured" "Process name not found"
fi

# Test 9: Multiple updates
UPDATES=$(cat /tmp/netwatch.log 2>/dev/null | filter_ansi | grep -c "$CLIENT_PID" || echo "0")
if [ "$UPDATES" -gt 1 ]; then
    ok "real-time updates working ($UPDATES updates)"
else
    not_ok "real-time updates working" "Only $UPDATES updates"
fi

# Test 10: Clean shutdown
info "Testing clean shutdown..."
kill $NETWATCH_PID 2>/dev/null
sleep 2

if ! kill -0 $NETWATCH_PID 2>/dev/null; then
    ok "netwatch shuts down cleanly"
else
    not_ok "netwatch shuts down cleanly" "Process still running"
fi

# Final
echo ""
echo "=== Tests Complete ==="
exit 0
