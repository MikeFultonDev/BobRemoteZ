#!/bin/bash

# Test script for workspace synchronization to z/OS
# Tests file creation, sync, remote verification, and git status
# IMPORTANT: All SSH commands use bash to ensure UTF-8/ASCII handling
# IMPORTANT: PATH must include OEF bin directory before executing bash

# Configuration
SSH_HOST="fultonm_9_47_80_126"
REMOTE_DIR="~/projects"
LOCAL_DIR="/Users/fultonm/BobRemoteZ"
TEST_FILE="test-sync-file-$$.txt"
REMOTE_OEF_DIR="/usr/lpp/IBM/foz/v1r1"  # Default OEF directory

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counter
TESTS_PASSED=0
TESTS_FAILED=0

# Flag to track if Test 5 (Remote File Content Verification) failed
TEST5_FAILED=0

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

# Cleanup function
cleanup() {
    echo ""
    
    # Check if Test 5 failed - if so, preserve files for investigation
    if [ $TEST5_FAILED -eq 1 ]; then
        echo "=========================================="
        echo -e "${YELLOW}Test 5 failed - preserving test files for investigation${NC}"
        echo "=========================================="
        echo "Local test file: $LOCAL_DIR/$TEST_FILE"
        echo "Remote test file: $SSH_HOST:$REMOTE_DIR/$TEST_FILE"
        echo ""
        echo "To manually inspect the remote file, run:"
        echo "  ssh $SSH_HOST \"cd $REMOTE_DIR && cat $TEST_FILE\""
        echo ""
        echo "To manually clean up when done, run:"
        echo "  rm -f $LOCAL_DIR/$TEST_FILE"
        echo "  ssh $SSH_HOST \"cd $REMOTE_DIR && rm -f $TEST_FILE\""
        echo "=========================================="
        return
    fi
    
    # Normal cleanup if Test 5 passed
    echo "Cleaning up test files..."
    # Remove local test file
    if [ -f "$LOCAL_DIR/$TEST_FILE" ]; then
        rm -f "$LOCAL_DIR/$TEST_FILE"
        echo "Removed local test file: $TEST_FILE"
    fi
    # Remove remote test file (SSH uses ~ path with bash)
    ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && rm -f $TEST_FILE'" 2>/dev/null
    echo "Removed remote test file: $TEST_FILE"
}

# Set trap to cleanup on exit
trap cleanup EXIT

echo "=========================================="
echo "TEST: Workspace Synchronization"
echo "=========================================="
echo "Description: Validates workspace file synchronization to z/OS"
echo ""
echo "SSH Host: $SSH_HOST"
echo "Remote Directory: $REMOTE_DIR"
echo "Local Directory: $LOCAL_DIR"
echo "Test File: $TEST_FILE"
echo ""

# Test 1: Create test file locally
echo "----------------------------------------"
echo "Test 1: Create test file locally"
echo "----------------------------------------"
TEST_CONTENT="This is a test file created at $(date)"
echo "$TEST_CONTENT" > "$LOCAL_DIR/$TEST_FILE"

if [ -f "$LOCAL_DIR/$TEST_FILE" ]; then
    echo -e "${GREEN}✓ Test file created successfully${NC}"
    echo "File: $LOCAL_DIR/$TEST_FILE"
    echo "Content: $TEST_CONTENT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to create test file${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
    exit 1
fi
echo ""

# Test 2: Verify local file exists and is readable
echo "----------------------------------------"
echo "Test 2: Verify local file is readable"
echo "----------------------------------------"
LOCAL_CONTENT=$(cat "$LOCAL_DIR/$TEST_FILE" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ] && [[ "$LOCAL_CONTENT" == "$TEST_CONTENT" ]]; then
    echo -e "${GREEN}✓ Local file is readable${NC}"
    echo "Content matches expected value"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to read local file${NC}"
    echo "Content: $LOCAL_CONTENT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 3: Sync file to z/OS using sftp
echo "----------------------------------------"
echo "Test 3: Sync file to z/OS"
echo "----------------------------------------"
echo "Using sftp to sync file..."
# Convert path for sftp (~/projects -> ./projects)
SFTP_REMOTE_DIR=$(convert_path_for_sftp "$REMOTE_DIR")
SFTP_OUTPUT=$(cd "$LOCAL_DIR" && sftp "$SSH_HOST" <<EOF 2>&1
cd $SFTP_REMOTE_DIR
put $TEST_FILE
EOF
)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File synced successfully with sftp${NC}"
    echo "SFTP output:"
    echo "$SFTP_OUTPUT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ SFTP failed with exit code: $EXIT_CODE${NC}"
    echo "Output: $SFTP_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 3b: Tag file as ISO8859-1 (ASCII)
echo "----------------------------------------"
echo "Test 3b: Tag file as ISO8859-1"
echo "----------------------------------------"
echo "Tagging file with chtag..."
# SSH commands use ~ path with bash
# Use ISO8859-1 instead of UTF8 since the file is in ASCII format
CHTAG_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && chtag -tc ISO8859-1 $TEST_FILE 2>&1'")
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File tagged as ISO8859-1 successfully${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ chtag failed with exit code: $EXIT_CODE${NC}"
    echo "Output: $CHTAG_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 4: Verify file exists on remote system
echo "----------------------------------------"
echo "Test 4: Verify file exists on remote"
echo "----------------------------------------"
REMOTE_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -l $TEST_FILE'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File exists on remote system${NC}"
    echo "Remote file info:"
    echo "$REMOTE_CHECK"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ File not found on remote system${NC}"
    echo "Output: $REMOTE_CHECK"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 4b: Check file encoding tag
echo "----------------------------------------"
echo "Test 4b: Check file encoding tag"
echo "----------------------------------------"
TAG_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -T $TEST_FILE'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File tag retrieved successfully${NC}"
    echo "File tag info:"
    echo "$TAG_CHECK"
    if [[ "$TAG_CHECK" == *"ISO8859-1"* ]]; then
        echo -e "${GREEN}✓ File is tagged as ISO8859-1${NC}"
    else
        echo -e "${YELLOW}⚠ File tag is not ISO8859-1${NC}"
    fi
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Failed to check file tag${NC}"
    echo "Output: $TAG_CHECK"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 5: Verify remote file content matches local
echo "----------------------------------------"
echo "Test 5: Verify remote file content"
echo "----------------------------------------"
REMOTE_CONTENT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && cat $TEST_FILE'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ] && [[ "$REMOTE_CONTENT" == "$TEST_CONTENT" ]]; then
    echo -e "${GREEN}✓ Remote file content matches local${NC}"
    echo "Content: $REMOTE_CONTENT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Remote file content mismatch${NC}"
    echo "Expected: $TEST_CONTENT"
    echo "Got: $REMOTE_CONTENT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
    TEST5_FAILED=1  # Set flag to preserve files
fi
echo ""

# Test 6: Check git status on remote
echo "----------------------------------------"
echo "Test 6: Check git status on remote"
echo "----------------------------------------"
GIT_STATUS=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && git status --short 2>&1'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Git status command executed${NC}"
    echo "Git status output:"
    if [ -z "$GIT_STATUS" ]; then
        echo "(No changes - working tree clean)"
    else
        echo "$GIT_STATUS"
    fi
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${YELLOW}⚠ Git status check failed (may not be a git repo)${NC}"
    echo "Output: $GIT_STATUS"
    echo "This is not necessarily an error if the remote directory is not a git repository"
    TESTS_PASSED=$((TESTS_PASSED + 1))
fi
echo ""

# Test 7: Test directory sync
echo "----------------------------------------"
echo "Test 7: Test directory synchronization"
echo "----------------------------------------"
# Create a test subdirectory with a file
TEST_SUBDIR="test-sync-dir-$$"
mkdir -p "$LOCAL_DIR/$TEST_SUBDIR"
echo "Test subdirectory content" > "$LOCAL_DIR/$TEST_SUBDIR/subfile.txt"

# First create the directory on remote, then copy the file using sftp
ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'mkdir -p $REMOTE_DIR/$TEST_SUBDIR'" 2>&1
# Convert path for sftp
SFTP_SUBDIR=$(convert_path_for_sftp "$REMOTE_DIR/$TEST_SUBDIR")
SFTP_OUTPUT=$(cd "$LOCAL_DIR/$TEST_SUBDIR" && sftp "$SSH_HOST" <<EOF 2>&1
cd $SFTP_SUBDIR
put subfile.txt
EOF
)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    # Tag the file as ISO8859-1 (SSH uses ~ path with bash)
    ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR/$TEST_SUBDIR && chtag -tc ISO8859-1 subfile.txt'" 2>&1
    
    # Verify the directory exists remotely
    REMOTE_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -ld $TEST_SUBDIR && cat $TEST_SUBDIR/subfile.txt'" 2>&1)
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Directory synced successfully with sftp${NC}"
        echo "Remote verification:"
        echo "$REMOTE_CHECK"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}✗ Directory sync verification failed${NC}"
        echo "Output: $REMOTE_CHECK"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
else
    echo -e "${RED}✗ Directory sync failed${NC}"
    echo "Output: $SFTP_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi

# Cleanup test directory
rm -rf "$LOCAL_DIR/$TEST_SUBDIR"
ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && rm -rf $TEST_SUBDIR'" 2>/dev/null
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
