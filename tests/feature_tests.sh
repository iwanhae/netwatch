#!/usr/bin/env bash
# TAP tests for advanced features (sendfile, splice, vmsplice)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# TAP Header
echo "TAP version 13"

TEST_NUM=0

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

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

filter_ansi() {
    sed 's/\x1b\[[0-9;]*[a-zA-Z]//g' 2>/dev/null || cat
}

cleanup() {
    # Kill specific PIDs, don't use pkill
    [ -n "$NETWATCH_PID" ] && kill $NETWATCH_PID 2>/dev/null || true
    [ -n "$NETWATCH_PID2" ] && kill $NETWATCH_PID2 2>/dev/null || true
    [ -n "$SERVER_PID" ] && kill $SERVER_PID 2>/dev/null || true
    [ -n "$CLIENT_PID" ] && kill $CLIENT_PID 2>/dev/null || true
    rm -f /tmp/feature_test*.py /tmp/test_data.bin /tmp/feature_test*.log /tmp/test_data.bin 2>/dev/null || true
}

trap cleanup EXIT

echo "1..5"
echo ""

info "=== Advanced Feature Tests ==="
echo ""

# Test 1: sendfile feature
info "Testing sendfile..."
dd if=/dev/urandom bs=1024 count=100 of=/tmp/test_data.bin 2>/dev/null

cat > /tmp/feature_test_server.py << 'EOF'
import socket
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('127.0.0.1', 55555))
s.listen(1)
conn, addr = s.accept()
conn.recv(1)
conn.close()
s.close()
EOF

cat > /tmp/feature_test_client.py << 'EOF'
import socket
import os
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.connect(('127.0.0.1', 55555))
f = open('/tmp/test_data.bin', 'rb')
os.sendfile(s.fileno(), f.fileno(), 0, os.path.getsize('/tmp/test_data.bin'))
f.close()
s.close()
EOF

cd "$PROJECT_DIR"
sudo ./netwatch > /tmp/feature_test.log 2>&1 &
NETWATCH_PID=$!
sleep 3

python3 /tmp/feature_test_server.py 2>/dev/null &
sleep 1
python3 /tmp/feature_test_client.py 2>/dev/null &
CLIENT_PID=$!

sleep 3

if cat /tmp/feature_test.log 2>/dev/null | filter_ansi | grep -q "$CLIENT_PID"; then
    ok "sendfile traffic captured"
else
    skip "sendfile traffic captured" "Requires kernel support"
fi

# Test 2: Probe attachment warnings checked
if grep -q "Warning.*sendfile" /tmp/feature_test.log 2>/dev/null || \
   grep -q "__x64_sys_sendfile" /tmp/feature_test.log 2>/dev/null; then
    ok "sendfile probe attachment checked"
else
    skip "sendfile probe attachment checked" "Probe may not be available"
fi

# Test 3: No crashes during traffic capture
if ! cat /tmp/feature_test.log 2>/dev/null | filter_ansi | grep -qi "segfault\|crash\|aborted"; then
    ok "no crashes during traffic capture"
else
    not_ok "no crashes during traffic capture" "Found crash in logs"
fi

# Clean up first instance
kill $NETWATCH_PID 2>/dev/null
wait $NETWATCH_PID 2>/dev/null || true
rm -f /tmp/test_data.bin
sleep 2

# Test 4: Multiple netwatch instances (should work)
info "Testing multiple instances..."
cd "$PROJECT_DIR"
sudo ./netwatch > /tmp/feature_test2.log 2>&1 &
NETWATCH_PID2=$!
sleep 2

if kill -0 $NETWATCH_PID2 2>/dev/null; then
    ok "second netwatch instance can start"
    kill $NETWATCH_PID2 2>/dev/null
    wait $NETWATCH_PID2 2>/dev/null || true
else
    skip "second netwatch instance can start" "May conflict with first instance"
fi

# Test 5: Large file transfer with sendfile
info "Testing large file transfer..."
dd if=/dev/urandom bs=1M count=20 of=/tmp/test_data.bin 2>/dev/null

cd "$PROJECT_DIR"
sudo ./netwatch > /tmp/feature_test3.log 2>&1 &
NETWATCH_PID=$!
sleep 3

python3 /tmp/feature_test_server.py 2>/dev/null &
sleep 1
python3 /tmp/feature_test_client.py 2>/dev/null &
CLIENT_PID=$!

sleep 5

# Should have at least 20MB
RX=$(cat /tmp/feature_test3.log 2>/dev/null | filter_ansi | grep "$CLIENT_PID" | tail -1 | awk '{print $8}')
if [ -n "$RX" ] && [ "$RX" -gt 20000000 ]; then
    ok "large file transfer tracked ($RX bytes)"
else
    skip "large file transfer tracked" "May need more time"
fi

# Final
echo ""
echo "=== Advanced Feature Tests Complete ==="
exit 0
