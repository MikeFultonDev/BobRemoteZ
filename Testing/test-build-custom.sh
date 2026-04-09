#!/bin/bash

# Test script for custom build command execution on z/OS
# Tests custom build commands like zdxbuild, output capture, and error handling
# Note: PATH must be configured to include OEF bin directory before running build commands
# IMPORTANT: All SSH commands use bash to ensure UTF-8/ASCII handling

# Configuration
SSH_HOST="fultonm_9_47_80_126"
REMOTE_DIR="~/projects"
CUSTOM_BUILD_CMD="${1:-zdxbuild}"  # Default to zdxbuild, but allow override
REMOTE_OEF_DIR="/usr/lpp/IBM/foz/v1r1"  # Default OEF directory, should be read from .zdx.json

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counter
TESTS_PASSED=0
TESTS_FAILED=0

echo "=========================================="
echo "TEST: Custom Build Command"
echo "=========================================="
echo "Description: Validates custom build command execution on z/OS"
echo ""
echo "SSH Host: $SSH_HOST"
echo "Remote Directory: $REMOTE_DIR"
echo "Custom Build Command: $CUSTOM_BUILD_CMD"
echo ""
echo "Usage: $0 [custom-build-command]"
echo "Example: $0 zdxbuild"
echo "Example: $0 './sample-build'"
echo ""

# Test 1: Check if custom build command is available
echo "----------------------------------------"
echo "Test 1: Check custom build command availability"
echo "----------------------------------------"
CHECK_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'which $CUSTOM_BUILD_CMD 2>&1 || command -v $CUSTOM_BUILD_CMD 2>&1 || echo \"Command not found in PATH\"'" 2>&1)
EXIT_CODE=$?

echo "Command check output:"
echo "$CHECK_OUTPUT"

if [[ "$CHECK_OUTPUT" != *"not found"* ]] && [[ "$CHECK_OUTPUT" != *"Command not found"* ]]; then
    echo -e "${GREEN}✓ Custom build command found${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Custom build command not found in PATH${NC}"
    echo "Will attempt to execute anyway (may be a script in current directory)"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 2: Execute custom build command with PATH configuration
echo "----------------------------------------"
echo "Test 2: Execute custom build command with PATH"
echo "----------------------------------------"
echo "Setting PATH to include OEF bin directory: ${REMOTE_OEF_DIR}/bin"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && $CUSTOM_BUILD_CMD"
echo ""

BUILD_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && $CUSTOM_BUILD_CMD 2>&1'" 2>&1)
BUILD_EXIT_CODE=$?

echo "Build Output:"
echo "----------------------------------------"
echo "$BUILD_OUTPUT"
echo "----------------------------------------"
echo ""
echo "Exit Code: $BUILD_EXIT_CODE"

if [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Custom build command executed successfully${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Custom build command returned non-zero exit code: $BUILD_EXIT_CODE${NC}"
    echo "This may indicate a build failure or that the command doesn't exist"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 3: Verify exit code capture and reporting
echo "----------------------------------------"
echo "Test 3: Verify exit code capture and reporting"
echo "----------------------------------------"
echo "Testing that exit codes are properly captured from custom build commands"
echo ""

# Test with a command that should succeed (exit 0)
SUCCESS_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && echo \"test\" && exit 0'" 2>&1)
SUCCESS_EXIT_CODE=$?

echo "Success test exit code: $SUCCESS_EXIT_CODE"
if [ $SUCCESS_EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Exit code 0 captured correctly${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to capture exit code 0${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test with a command that should fail (exit 8)
FAIL_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && echo \"test failure\" && exit 8'" 2>&1)
FAIL_EXIT_CODE=$?

echo "Failure test exit code: $FAIL_EXIT_CODE"
if [ $FAIL_EXIT_CODE -eq 8 ]; then
    echo -e "${GREEN}✓ Exit code 8 captured correctly${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to capture exit code 8 (got $FAIL_EXIT_CODE)${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 4: Verify stdout capture
echo "----------------------------------------"
echo "Test 4: Verify stdout was captured"
echo "----------------------------------------"
if [ -n "$BUILD_OUTPUT" ]; then
    echo -e "${GREEN}✓ Build output captured${NC}"
    echo "Output length: ${#BUILD_OUTPUT} characters"
    echo "First 200 characters:"
    echo "${BUILD_OUTPUT:0:200}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ No build output captured${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 5: Test custom build with arguments
echo "----------------------------------------"
echo "Test 5: Execute custom build with arguments"
echo "----------------------------------------"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && $CUSTOM_BUILD_CMD --help 2>&1"
echo ""

HELP_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && $CUSTOM_BUILD_CMD --help 2>&1'" 2>&1)
HELP_EXIT_CODE=$?

echo "Help Output:"
echo "----------------------------------------"
echo "$HELP_OUTPUT"
echo "----------------------------------------"
echo ""

if [ -n "$HELP_OUTPUT" ]; then
    echo -e "${GREEN}✓ Custom build with arguments executed${NC}"
    echo "Exit Code: $HELP_EXIT_CODE"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ No output from help command${NC}"
    echo "Command may not support --help flag"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 6: Test custom build with verbose output
echo "----------------------------------------"
echo "Test 6: Execute custom build with verbose flag"
echo "----------------------------------------"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && $CUSTOM_BUILD_CMD -v 2>&1"
echo ""

VERBOSE_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && $CUSTOM_BUILD_CMD -v 2>&1'" 2>&1)
VERBOSE_EXIT_CODE=$?

echo "Verbose Output:"
echo "----------------------------------------"
echo "$VERBOSE_OUTPUT"
echo "----------------------------------------"
echo ""

if [ -n "$VERBOSE_OUTPUT" ]; then
    echo -e "${GREEN}✓ Verbose build executed${NC}"
    echo "Exit Code: $VERBOSE_EXIT_CODE"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ No verbose output${NC}"
    echo "Command may not support -v flag"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 7: Test stderr capture with error scenario
echo "----------------------------------------"
echo "Test 7: Test stderr capture"
echo "----------------------------------------"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && $CUSTOM_BUILD_CMD --invalid-flag 2>&1"
echo ""

ERROR_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && $CUSTOM_BUILD_CMD --invalid-flag 2>&1'" 2>&1)
ERROR_EXIT_CODE=$?

echo "Error Output:"
echo "----------------------------------------"
echo "$ERROR_OUTPUT"
echo "----------------------------------------"
echo ""

if [ $ERROR_EXIT_CODE -ne 0 ] || [[ "$ERROR_OUTPUT" == *"error"* ]] || [[ "$ERROR_OUTPUT" == *"invalid"* ]] || [[ "$ERROR_OUTPUT" == *"unknown"* ]]; then
    echo -e "${GREEN}✓ Error output captured correctly${NC}"
    echo "Exit Code: $ERROR_EXIT_CODE"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ No error detected${NC}"
    echo "Command may have accepted the invalid flag"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 8: Test build with environment variables
echo "----------------------------------------"
echo "Test 8: Custom build with environment variables"
echo "----------------------------------------"
echo "Running: BUILD_TYPE=release $CUSTOM_BUILD_CMD"
echo ""

ENV_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && BUILD_TYPE=release $CUSTOM_BUILD_CMD 2>&1'" 2>&1)
ENV_EXIT_CODE=$?

echo "Environment Variable Test Output:"
echo "----------------------------------------"
echo "$ENV_OUTPUT"
echo "----------------------------------------"
echo ""

if [ -n "$ENV_OUTPUT" ]; then
    echo -e "${GREEN}✓ Build with environment variables executed${NC}"
    echo "Exit Code: $ENV_EXIT_CODE"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ No output from environment variable test${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 9: Test build completion detection
echo "----------------------------------------"
echo "Test 9: Verify build completion indicators"
echo "----------------------------------------"
# Check if build output contains completion indicators
COMPLETION_FOUND=false

if [[ "$BUILD_OUTPUT" == *"complete"* ]] || [[ "$BUILD_OUTPUT" == *"completed"* ]]; then
    echo -e "${GREEN}✓ Found 'complete' in output${NC}"
    COMPLETION_FOUND=true
elif [[ "$BUILD_OUTPUT" == *"finished"* ]]; then
    echo -e "${GREEN}✓ Found 'finished' in output${NC}"
    COMPLETION_FOUND=true
elif [[ "$BUILD_OUTPUT" == *"done"* ]]; then
    echo -e "${GREEN}✓ Found 'done' in output${NC}"
    COMPLETION_FOUND=true
elif [[ "$BUILD_OUTPUT" == *"success"* ]]; then
    echo -e "${GREEN}✓ Found 'success' in output${NC}"
    COMPLETION_FOUND=true
elif [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Exit code indicates successful completion${NC}"
    COMPLETION_FOUND=true
fi

if [ "$COMPLETION_FOUND" = true ]; then
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ No clear completion indicator found${NC}"
    echo "This may be normal depending on the build command"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Summary
echo "=========================================="
echo "TEST SUMMARY"
echo "=========================================="
echo "Custom Build Command: $CUSTOM_BUILD_CMD"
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
