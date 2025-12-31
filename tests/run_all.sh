#!/usr/bin/env bash
# Run all tests and generate summary

echo "========================================="
echo "Running netwatch Test Suite"
echo "========================================="
echo ""

# Track failures
FAILED=0
PASSED=0

# Run e2e tests
echo "Running E2E Tests..."
echo ""
make e2e
RESULT=$?

if [ $RESULT -eq 0 ]; then
    PASSED=$((PASSED + 10))
    echo -e "\033[0;32m✓ E2E tests passed\033[0m"
else
    FAILED=$((FAILED + 1))
    echo -e "\033[0;31m✗ E2E tests failed\033[0m"
fi

echo ""
echo "Running Feature Tests..."
echo ""
./tests/feature_tests.sh
RESULT=$?

if [ $RESULT -eq 0 ]; then
    PASSED=$((PASSED + 5))
    echo -e "\033[0;32m✓ Feature tests passed\033[0m"
else
    FAILED=$((FAILED + 1))
    echo -e "\033[0;31m✗ Feature tests failed\033[0m"
fi

echo ""
echo "========================================="
echo "Test Summary"
echo "========================================="
echo -e "Passed: \033[0;32m$PASSED\033[0m"
echo -e "Failed: \033[0;31m$FAILED\033[0m"
echo ""

if [ $FAILED -gt 0 ]; then
    exit 1
else
    exit 0
fi
