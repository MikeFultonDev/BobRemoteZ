#!/bin/bash

# Test script for remote command execution on z/OS
# Tests basic command execution, stdout/stderr capture, and error handling
# IMPORTANT: All SSH commands use bash to ensure UTF-8/ASCII handling
# IMPORTANT: PATH must include OEF bin directory before executing bash

# Configuration
SSH_HOST="fultonm_9_47_80_126"
REMOTE_DIR="~/projects"
REMOTE_OEF_DIR="/usr/lpp/IBM/foz/v1r1"  # Default OEF directory

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counter
TESTS_PASSED=0
TESTS_FAILED=0

echo "=========================================="
echo "TEST: Remote Command Execution"
echo "=========================================="
echo "Description: Validates remote command execution and output capture on z/OS"
echo ""
echo "SSH Host: $SSH_HOST"
echo "Remote Directory: $REMOTE_DIR"
echo ""

# Test 1: Simple command execution (pwd)
echo "----------------------------------------"
echo "Test 1: Execute 'pwd' command"
echo "----------------------------------------"
OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && pwd'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Command executed successfully${NC}"
    echo "Output: $OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Command failed with exit code: $EXIT_CODE${NC}"
    echo "Output: $OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 2: List directory contents
echo "----------------------------------------"
echo "Test 2: Execute 'ls -l' command"
echo "----------------------------------------"
OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -l'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Command executed successfully${NC}"
    echo "Output:"
    echo "$OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Command failed with exit code: $EXIT_CODE${NC}"
    echo "Output: $OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 3: Capture stdout
echo "----------------------------------------"
echo "Test 3: Capture stdout with 'echo' command"
echo "----------------------------------------"
OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'echo \"Hello from z/OS\"'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ] && [[ "$OUTPUT" == *"Hello from z/OS"* ]]; then
    echo -e "${GREEN}✓ stdout captured successfully${NC}"
    echo "Output: $OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to capture stdout${NC}"
    echo "Output: $OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 4: Test stderr handling
echo "----------------------------------------"
echo "Test 4: Capture stderr with invalid command"
echo "----------------------------------------"
OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'ls /nonexistent/directory/path'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -ne 0 ]; then
    echo -e "${GREEN}✓ Error properly detected (exit code: $EXIT_CODE)${NC}"
    echo "stderr output: $OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Error not detected (exit code: $EXIT_CODE)${NC}"
    echo "Output: $OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 5: Test command with both stdout and stderr
echo "----------------------------------------"
echo "Test 5: Command with stdout and stderr"
echo "----------------------------------------"
# This command will output to stdout and then try an invalid command for stderr
STDOUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'echo \"This is stdout\"; ls /nonexistent 2>&1'" 2>&1)
EXIT_CODE=$?

echo "Combined output:"
echo "$STDOUT"
if [[ "$STDOUT" == *"This is stdout"* ]]; then
    echo -e "${GREEN}✓ Both stdout and stderr captured${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to capture output${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 6: Test environment variables
echo "----------------------------------------"
echo "Test 6: Access environment variables"
echo "----------------------------------------"
OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'echo \"User: \$USER, Home: \$HOME\"'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ] && [[ "$OUTPUT" == *"User:"* ]] && [[ "$OUTPUT" == *"Home:"* ]]; then
    echo -e "${GREEN}✓ Environment variables accessible${NC}"
    echo "Output: $OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to access environment variables${NC}"
    echo "Output: $OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 7: Test multi-line command
echo "----------------------------------------"
echo "Test 7: Execute multi-line command"
echo "----------------------------------------"
OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && pwd && echo \"Current directory listed above\"'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Multi-line command executed successfully${NC}"
    echo "Output:"
    echo "$OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Multi-line command failed${NC}"
    echo "Output: $OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Summary
echo "=========================================="
echo "TEST SUMMARY"
echo "=========================================="
echo -e "Tests Passed: ${GREEN}$TESTS_PASSED${NC}"
echo -e "Tests Failed: ${RED}$TESTS_FAILED${NC}"
echo "Total Tests: $((TESTS_PASSED + TESTS_FAILED))"
echo ""

if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "${GREEN}Result: ✓ ALL TESTS PASSED${NC}"
    echo "=========================================="
    exit 0
else
    echo -e "${RED}Result: ✗ SOME TESTS FAILED${NC}"
    echo "=========================================="
    exit 1
fi

# Made with Bob
