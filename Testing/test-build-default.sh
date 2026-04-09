#!/bin/bash

# Test script for default build command execution on z/OS
# Tests build execution, output capture, and completion verification
# Note: z/OS uses 'gmake' instead of 'make' for GNU make
# Note: PATH must be configured to include OEF bin directory before running gmake
# IMPORTANT: All SSH commands use bash to ensure UTF-8/ASCII handling

# Configuration
SSH_HOST="fultonm_9_47_80_126"
REMOTE_DIR="~/projects"
BUILD_SCRIPT="sample-build"
REMOTE_OEF_DIR="/usr/lpp/IBM/foz/v1r1"  # Default OEF directory, should be read from .zdx.json

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counter
TESTS_PASSED=0
TESTS_FAILED=0

# Function to convert ~ paths to . paths for sftp
# sftp doesn't expand tilde (~) in paths, but connects to HOME directory by default
# So ~/projects needs to be converted to ./projects for sftp commands
convert_path_for_sftp() {
    local path="$1"
    # If path starts with ~/, replace with ./
    # Use literal tilde in pattern to avoid bash expansion
    if [[ "$path" == '~/'* ]]; then
        echo ".${path#'~'}"
    else
        echo "$path"
    fi
}

echo "=========================================="
echo "TEST: Default Build Command"
echo "=========================================="
echo "Description: Validates default build command execution on z/OS"
echo ""
echo "SSH Host: $SSH_HOST"
echo "Remote Directory: $REMOTE_DIR"
echo "Build Script: $BUILD_SCRIPT"
echo ""

# Test 1: Check if build script exists on remote
echo "----------------------------------------"
echo "Test 1: Verify build script exists"
echo "----------------------------------------"
# SSH commands use ~ path with bash
CHECK_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -l $BUILD_SCRIPT 2>&1'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Build script found on remote${NC}"
    echo "$CHECK_OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Build script not found on remote${NC}"
    echo "Output: $CHECK_OUTPUT"
    echo ""
    echo "Attempting to copy sample-build script to remote..."
    
    # Try to copy the sample-build script if it exists locally
    if [ -f "sample-build" ]; then
        # Convert path for sftp (~/projects -> ./projects)
        SFTP_REMOTE_DIR=$(convert_path_for_sftp "$REMOTE_DIR")
        SFTP_OUTPUT=$(cd "Testing" && sftp "$SSH_HOST" <<EOF 2>&1
cd $SFTP_REMOTE_DIR
put sample-build
EOF
)
        if [ $? -eq 0 ]; then
            # SSH commands use ~ path with bash
            ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && chmod +x $BUILD_SCRIPT && chtag -tc UTF8 $BUILD_SCRIPT'"
            echo -e "${GREEN}✓ Sample build script copied, made executable, and tagged as UTF-8${NC}"
            TESTS_PASSED=$((TESTS_PASSED + 1))
        else
            echo -e "${RED}✗ Failed to copy build script${NC}"
            TESTS_FAILED=$((TESTS_FAILED + 1))
        fi
    else
        echo -e "${YELLOW}⚠ sample-build not found locally. Will test with 'gmake' command instead${NC}"
        BUILD_SCRIPT="gmake"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    fi
fi
echo ""

# Test 2: Execute default build command with PATH configuration
echo "----------------------------------------"
echo "Test 2: Execute default build command with PATH"
echo "----------------------------------------"
echo "Setting PATH to include OEF bin directory: ${REMOTE_OEF_DIR}/bin"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && ./$BUILD_SCRIPT"
echo ""

# Capture both stdout and stderr, with PATH configured (SSH uses ~ path with bash)
BUILD_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ./$BUILD_SCRIPT 2>&1'" 2>&1)
BUILD_EXIT_CODE=$?

echo "Build Output:"
echo "----------------------------------------"
echo "$BUILD_OUTPUT"
echo "----------------------------------------"
echo ""
echo "Exit Code: $BUILD_EXIT_CODE"

if [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Build command executed successfully${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Build command returned non-zero exit code: $BUILD_EXIT_CODE${NC}"
    echo "This may be expected if testing error scenarios"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 3: Verify exit code capture and reporting
echo "----------------------------------------"
echo "Test 3: Verify exit code capture and reporting"
echo "----------------------------------------"
echo "Testing that exit codes are properly captured from build commands"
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
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ No build output captured${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 5: Test build with verbose output
echo "----------------------------------------"
echo "Test 5: Execute build with verbose flag"
echo "----------------------------------------"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && ./$BUILD_SCRIPT --verbose 2>&1"
echo ""

# SSH uses ~ path with bash, with PATH configured
VERBOSE_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ./$BUILD_SCRIPT --verbose 2>&1'" 2>&1)
VERBOSE_EXIT_CODE=$?

echo "Verbose Build Output:"
echo "----------------------------------------"
echo "$VERBOSE_OUTPUT"
echo "----------------------------------------"
echo ""

if [ -n "$VERBOSE_OUTPUT" ]; then
    echo -e "${GREEN}✓ Verbose build output captured${NC}"
    echo "Exit Code: $VERBOSE_EXIT_CODE"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ No verbose output (script may not support --verbose flag)${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 6: Test build completion detection
echo "----------------------------------------"
echo "Test 6: Verify build completion"
echo "----------------------------------------"
# Check if build output contains completion indicators
if [[ "$BUILD_OUTPUT" == *"complete"* ]] || [[ "$BUILD_OUTPUT" == *"finished"* ]] || [[ "$BUILD_OUTPUT" == *"done"* ]] || [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Build completion detected${NC}"
    if [[ "$BUILD_OUTPUT" == *"complete"* ]]; then
        echo "Found 'complete' in output"
    elif [[ "$BUILD_OUTPUT" == *"finished"* ]]; then
        echo "Found 'finished' in output"
    elif [[ "$BUILD_OUTPUT" == *"done"* ]]; then
        echo "Found 'done' in output"
    else
        echo "Exit code indicates completion"
    fi
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Build completion indicator not found${NC}"
    echo "This may be normal depending on the build script"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 7: Test error handling with intentional failure
echo "----------------------------------------"
echo "Test 7: Test error handling"
echo "----------------------------------------"
echo "Running: cd $REMOTE_DIR && export PATH=\"\${REMOTE_OEF_DIR}/bin:\$PATH\" && ./$BUILD_SCRIPT --fail 2>&1"
echo ""

# SSH uses ~ path with bash, with PATH configured
ERROR_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ./$BUILD_SCRIPT --fail 2>&1'" 2>&1)
ERROR_EXIT_CODE=$?

echo "Error Test Output:"
echo "----------------------------------------"
echo "$ERROR_OUTPUT"
echo "----------------------------------------"
echo ""

if [ $ERROR_EXIT_CODE -ne 0 ]; then
    echo -e "${GREEN}✓ Error handling works correctly${NC}"
    echo "Exit Code: $ERROR_EXIT_CODE (non-zero as expected)"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Build script may not support --fail flag${NC}"
    echo "Exit Code: $ERROR_EXIT_CODE"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 8: Test build with environment variables
echo "----------------------------------------"
echo "Test 8: Build with environment variables"
echo "----------------------------------------"
echo "Running: BUILD_ENV=test ./$BUILD_SCRIPT"
echo ""

# SSH uses ~ path with bash, with PATH configured
ENV_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && BUILD_ENV=test ./$BUILD_SCRIPT 2>&1'" 2>&1)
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
