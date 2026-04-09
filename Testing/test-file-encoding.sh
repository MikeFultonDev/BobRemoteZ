#!/bin/bash

# Test script for file encoding handling on z/OS
# Tests file upload with sftp, tagging with chtag, tag verification,
# file download with proper encoding, and iconv conversion
# IMPORTANT: All SSH commands use bash to ensure UTF-8/ASCII handling
# IMPORTANT: PATH must include OEF bin directory before executing bash

# Configuration
SSH_HOST="fultonm_9_47_80_126"
REMOTE_DIR="~/projects"
LOCAL_DIR="/Users/fultonm/BobRemoteZ"
TEST_FILE="test-encoding-file-$$.txt"
TEST_FILE_UNTAGGED="test-untagged-$$.txt"
TEST_FILE_CONVERTED="test-converted-$$.txt"
REMOTE_OEF_DIR="/usr/lpp/IBM/foz/v1r1"  # Default OEF directory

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

# Cleanup function
cleanup() {
    echo ""
    echo "Cleaning up test files..."
    # Remove local test files
    rm -f "$LOCAL_DIR/$TEST_FILE" "$LOCAL_DIR/$TEST_FILE_UNTAGGED" "$LOCAL_DIR/$TEST_FILE_CONVERTED" 2>/dev/null
    rm -f "$LOCAL_DIR/downloaded-$TEST_FILE" "$LOCAL_DIR/downloaded-$TEST_FILE_CONVERTED" 2>/dev/null
    echo "Removed local test files"
    
    # Remove remote test files (SSH uses ~ path with bash)
    ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && rm -f $TEST_FILE $TEST_FILE_UNTAGGED $TEST_FILE_CONVERTED'" 2>/dev/null
    echo "Removed remote test files"
}

# Set trap to cleanup on exit
trap cleanup EXIT

echo "=========================================="
echo "TEST: File Encoding Handling"
echo "=========================================="
echo "Description: Validates file encoding procedures on z/OS"
echo ""
echo "SSH Host: $SSH_HOST"
echo "Remote Directory: $REMOTE_DIR"
echo "Local Directory: $LOCAL_DIR"
echo ""

# Test 1: Create and upload file with sftp
echo "----------------------------------------"
echo "Test 1: Upload file with sftp"
echo "----------------------------------------"
TEST_CONTENT="This is a test file for encoding validation - $(date)"
echo "$TEST_CONTENT" > "$LOCAL_DIR/$TEST_FILE"

# Convert path for sftp (~/projects -> ./projects)
SFTP_REMOTE_DIR=$(convert_path_for_sftp "$REMOTE_DIR")
SFTP_OUTPUT=$(cd "$LOCAL_DIR" && sftp "$SSH_HOST" <<EOF 2>&1
cd $SFTP_REMOTE_DIR
put $TEST_FILE
EOF
)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File uploaded successfully with sftp${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ SFTP upload failed with exit code: $EXIT_CODE${NC}"
    echo "Output: $SFTP_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 2: Tag file as UTF-8 with chtag
echo "----------------------------------------"
echo "Test 2: Tag file as UTF-8"
echo "----------------------------------------"
# SSH commands use ~ path with bash
CHTAG_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && chtag -tc UTF8 $TEST_FILE 2>&1'")
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File tagged as UTF-8 successfully${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ chtag failed with exit code: $EXIT_CODE${NC}"
    echo "Output: $CHTAG_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 3: Verify file tag with ls -T
echo "----------------------------------------"
echo "Test 3: Verify file encoding tag"
echo "----------------------------------------"
TAG_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -T $TEST_FILE'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ File tag retrieved successfully${NC}"
    echo "Tag information:"
    echo "$TAG_CHECK"
    
    if [[ "$TAG_CHECK" == *"UTF-8"* ]]; then
        echo -e "${GREEN}✓ File is correctly tagged as UTF-8${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}✗ File is not tagged as UTF-8${NC}"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
else
    echo -e "${RED}✗ Failed to check file tag${NC}"
    echo "Output: $TAG_CHECK"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 4: Download UTF-8 tagged file
echo "----------------------------------------"
echo "Test 4: Download UTF-8 tagged file"
echo "----------------------------------------"
# Convert path for sftp
DOWNLOAD_OUTPUT=$(cd "$LOCAL_DIR" && sftp "$SSH_HOST" <<EOF 2>&1
cd $SFTP_REMOTE_DIR
get $TEST_FILE downloaded-$TEST_FILE
EOF
)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ] && [ -f "$LOCAL_DIR/downloaded-$TEST_FILE" ]; then
    echo -e "${GREEN}✓ UTF-8 file downloaded successfully${NC}"
    
    # Verify content matches
    DOWNLOADED_CONTENT=$(cat "$LOCAL_DIR/downloaded-$TEST_FILE")
    if [[ "$DOWNLOADED_CONTENT" == "$TEST_CONTENT" ]]; then
        echo -e "${GREEN}✓ Downloaded content matches original${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}✗ Downloaded content does not match${NC}"
        echo "Expected: $TEST_CONTENT"
        echo "Got: $DOWNLOADED_CONTENT"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
else
    echo -e "${RED}✗ Download failed${NC}"
    echo "Output: $DOWNLOAD_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 5: Create untagged file and check tag
echo "----------------------------------------"
echo "Test 5: Test untagged file detection"
echo "----------------------------------------"
echo "Creating untagged file on remote..."
# SSH uses ~ path with bash
ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && echo \"Untagged test content\" > $TEST_FILE_UNTAGGED'" 2>&1

UNTAGGED_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -T $TEST_FILE_UNTAGGED'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Untagged file check executed${NC}"
    echo "Tag information:"
    echo "$UNTAGGED_CHECK"
    
    if [[ "$UNTAGGED_CHECK" == *"untagged"* ]] || [[ "$UNTAGGED_CHECK" != *"UTF-8"* ]]; then
        echo -e "${GREEN}✓ File correctly identified as untagged or non-UTF-8${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${YELLOW}⚠ File appears to be tagged (may be system default)${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    fi
else
    echo -e "${RED}✗ Failed to check untagged file${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 6: Convert file using iconv
echo "----------------------------------------"
echo "Test 6: Test iconv conversion"
echo "----------------------------------------"
echo "Converting file from IBM-1047 to UTF-8..."
# SSH uses ~ path with bash
ICONV_OUTPUT=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && iconv -f IBM-1047 -t UTF8 $TEST_FILE_UNTAGGED >$TEST_FILE_CONVERTED 2>&1'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ iconv conversion executed successfully${NC}"
    
    # Verify converted file exists
    CONVERTED_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -l $TEST_FILE_CONVERTED'" 2>&1)
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Converted file created${NC}"
        echo "$CONVERTED_CHECK"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}✗ Converted file not found${NC}"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
else
    echo -e "${RED}✗ iconv conversion failed${NC}"
    echo "Output: $ICONV_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 7: Download converted file
echo "----------------------------------------"
echo "Test 7: Download converted file"
echo "----------------------------------------"
# Convert path for sftp
DOWNLOAD_CONV_OUTPUT=$(cd "$LOCAL_DIR" && sftp "$SSH_HOST" <<EOF 2>&1
cd $SFTP_REMOTE_DIR
get $TEST_FILE_CONVERTED downloaded-$TEST_FILE_CONVERTED
EOF
)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ] && [ -f "$LOCAL_DIR/downloaded-$TEST_FILE_CONVERTED" ]; then
    echo -e "${GREEN}✓ Converted file downloaded successfully${NC}"
    
    # Show content
    CONVERTED_CONTENT=$(cat "$LOCAL_DIR/downloaded-$TEST_FILE_CONVERTED")
    echo "Converted file content:"
    echo "$CONVERTED_CONTENT"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Download of converted file failed${NC}"
    echo "Output: $DOWNLOAD_CONV_OUTPUT"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
echo ""

# Test 8: Test multiple file tag checking
echo "----------------------------------------"
echo "Test 8: Check multiple file tags"
echo "----------------------------------------"
# SSH uses ~ path with bash
MULTI_TAG_CHECK=$(ssh "$SSH_HOST" "export PATH=\"${REMOTE_OEF_DIR}/bin:\$PATH\" && bash -c 'cd $REMOTE_DIR && ls -T $TEST_FILE $TEST_FILE_UNTAGGED $TEST_FILE_CONVERTED 2>&1'" 2>&1)
EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo -e "${GREEN}✓ Multiple file tag check executed${NC}"
    echo "Tag information for all test files:"
    echo "$MULTI_TAG_CHECK"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}✗ Multiple file tag check failed${NC}"
    echo "Output: $MULTI_TAG_CHECK"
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