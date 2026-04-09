# z/OS Connection Testing Suite

This directory contains test scripts to validate z/OS connection functionality, workspace synchronization, and build operations.

## Overview

The test suite validates the following capabilities:
- Remote command execution on z/OS
- Workspace file synchronization
- Default build operations
- Custom build command execution

## Prerequisites

- SSH access configured for host `fultonm_9_47_80_126`
- SSH key authentication set up
- z/OS remote directory: `~/projects`
- Git installed on z/OS system

## Critical: z/OS Shell Requirements for SSH Commands

**IMPORTANT**: The default z/OS shell is NOT UTF-8/ASCII aware, but bash IS. All SSH commands must run inside bash to handle UTF-8 content correctly.

### Why This Matters

- **Default z/OS shell**: Not UTF-8/ASCII aware - can corrupt UTF-8 content
- **bash shell**: UTF-8/ASCII aware - handles UTF-8 content correctly
- **Impact**: Without using bash, file content can be corrupted during remote operations (as seen in Test 5 of test-workspace-sync.sh)

### Required SSH Command Syntax

**All SSH commands MUST use this syntax:**

```bash
ssh host "bash -c 'command'"
```

**Examples:**

```bash
# Wrong - uses default shell (may corrupt UTF-8 content)
ssh user@zos_host "cd ~/projects && cat file.txt"

# Correct - uses bash shell (handles UTF-8 correctly)
ssh user@zos_host "bash -c 'cd ~/projects && cat file.txt'"

# Multiple commands in bash
ssh user@zos_host "bash -c 'cd ~/projects && ls -l && cat file.txt'"

# With variables (note the quoting)
REMOTE_DIR="~/projects"
ssh user@zos_host "bash -c 'cd $REMOTE_DIR && pwd'"
```

### Quoting Rules for bash -c

When using `bash -c`, follow these quoting rules:

1. **Outer quotes**: Use double quotes for the SSH command
2. **Inner quotes**: Use single quotes for the bash -c command
3. **Variable expansion**: Variables outside single quotes will be expanded by the local shell
4. **Escaping**: If you need quotes inside the bash command, use proper escaping

**All test scripts in this directory have been updated to use bash for SSH commands.**

## z/OS Specific Notes

**Important differences when working with z/OS:**

- **GNU Make**: z/OS uses `gmake` instead of `make` for GNU make commands. The `gmake` command is available in the OEF (Open Enterprise Foundation) bin directory.
- **File Transfer**: Use `sftp` (not `scp`) for file transfers to ensure proper handling.
- **File Encoding**: Files must be tagged with proper encoding after upload using `chtag -tc UTF8 <file>`.
- **Build Commands**: When running build scripts that use make, ensure they call `gmake` rather than `make`.
- **PATH Configuration**: **CRITICAL** - PATH MUST include the OEF bin directory before running `gmake`, `git`, or `bash` commands.

### PATH Configuration Requirements

**Before executing any build commands on z/OS, you MUST configure the PATH:**

```bash
# Export PATH to include OEF bin directory
export PATH="${REMOTE_OEF_DIR}/bin:$PATH"
```

- The `REMOTE_OEF_DIR` value comes from the `remoteOefDir` property in `.zdx.json`
- Default OEF directory is `/usr/lpp/IBM/foz/v1r1` but should be read from configuration
- Use `gmake` (not `./gmake`) after PATH is configured
- Without proper PATH configuration, gmake and other OEF tools will not be found

### Build Exit Code Handling

**All build commands return exit codes that must be captured and reported:**

- **Exit code 0**: Build completed successfully
- **Non-zero exit code**: Build failed or encountered errors
- **Exit code 8**: Common z/OS build warning/error code

**Always capture and display exit codes:**

```bash
# Run build command
gmake
BUILD_EXIT_CODE=$?
echo "Build completed with exit code: $BUILD_EXIT_CODE"

# Check result
if [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo "Build successful"
else
    echo "Build failed with exit code: $BUILD_EXIT_CODE"
fi
```

**Why exit codes matter:**
- They provide critical information about build success/failure
- Exit code 0 indicates success, non-zero indicates failure
- Different exit codes can indicate different types of errors
- Tests should verify that exit codes are properly captured and reported

## File Transfer and Encoding Procedures

### Uploading Files to z/OS

When transferring files to z/OS, follow these steps:

1. **Use sftp (not scp)** for file transfers
2. **Tag files as UTF-8** after upload using `chtag -tc UTF8 <file>`
3. **Verify the tag** using `ls -T <file>`

**Example:**
```bash
# Upload file using sftp
sftp user@zos_host <<EOF
cd ~/projects
put localfile.txt
EOF

# Tag the file as UTF-8
ssh user@zos_host "cd ~/projects && chtag -tc UTF8 localfile.txt"

# Verify the tag
ssh user@zos_host "cd ~/projects && ls -T localfile.txt"
```

### Downloading Files from z/OS

Before downloading files, check their encoding:

1. **Check file encoding**: `ls -T <file>`
2. **Handle based on tag**:
   - **Untagged**: Treat as IBM-1047, convert before download
   - **ISO8859-1 (ASCII)**: Download directly with sftp
   - **UTF-8**: Download directly with sftp
   - **Other code page**: Convert first using iconv

**Conversion example for IBM-1047:**
```bash
# Check file encoding
ssh user@zos_host "ls -T ~/projects/file.txt"

# If untagged or IBM-1047, convert to UTF-8
ssh user@zos_host "iconv -f IBM-1047 -t UTF8 ~/projects/file.txt >~/projects/file_utf8.txt"

# Download the converted file
sftp user@zos_host <<EOF
get ~/projects/file_utf8.txt
EOF
```

### PATH Requirements

For `gmake`, `git`, and `bash` to work without full paths:

1. **Export PATH** to include OEF bin directory:
   ```bash
   export PATH="${REMOTE_OEF_DIR}/bin:$PATH"
   ```

2. **Reference commands directly**:
   ```bash
   gmake --version  # Not ./gmake
   git status
   bash --version
   ```

3. **Get REMOTE_OEF_DIR** from `.zdx.json` file's `buildSettings.remoteOefDir` property

### File Tag Checking Procedures

To verify file encoding tags on z/OS:

```bash
# Check single file
ssh user@zos_host "ls -T ~/projects/file.txt"

# Check multiple files
ssh user@zos_host "cd ~/projects && ls -T *.txt"

# Expected output formats:
# - "t UTF-8" = UTF-8 tagged file
# - "t ISO8859-1" = ASCII tagged file
# - "- untagged" = No encoding tag (treat as IBM-1047)
```

## Test Files

### 1. test-remote-command.sh
**Purpose**: Validates remote command execution and output capture

**Tests**:
- Execute simple commands (`ls -l`, `pwd`) on z/OS
- Verify stdout is properly captured
- Test stderr handling with error-producing commands
- Validate command exit codes

**How to run**:
```bash
cd Testing
./test-remote-command.sh
```

**Expected results**:
- ✓ Simple commands execute successfully
- ✓ stdout displays remote directory contents
- ✓ stderr is captured for error commands
- ✓ Exit codes are properly returned

---

### 2. test-workspace-sync.sh
**Purpose**: Validates workspace synchronization to z/OS

**Tests**:
- Create a test file locally
- Sync file to z/OS remote directory using `sftp`
- Tag file as UTF-8 using `chtag`
- Verify file exists on remote system
- Check file encoding tag
- Check git status on remote

**How to run**:
```bash
cd Testing
./test-workspace-sync.sh
```

**Expected results**:
- ✓ Test file created locally
- ✓ File successfully synced to z/OS using sftp
- ✓ File tagged as UTF-8
- ✓ Remote file verification passes
- ✓ File encoding tag is correct
- ✓ Git status shows synchronized state

**Note**: This test uses `sftp` for proper file transfer and includes encoding tag verification.

---

### 3. test-build-default.sh
**Purpose**: Validates default build command execution with PATH configuration and exit code handling

**Tests**:
- Configure PATH to include OEF bin directory
- Execute default build command on z/OS
- Capture stdout and stderr output
- Verify exit code capture and reporting (tests exit codes 0 and 8)
- Verify build completion status
- Test build with various flags and environment variables

**How to run**:
```bash
cd Testing
./test-build-default.sh
```

**Expected results**:
- ✓ PATH configured with OEF bin directory
- ✓ Build command executes with proper PATH
- ✓ Build output is captured
- ✓ Exit code 0 captured correctly
- ✓ Exit code 8 captured correctly
- ✓ Build completes successfully
- ✓ Exit codes properly reported

**Note**:
- This test now includes PATH configuration before running gmake
- Tests verify that exit codes are properly captured and reported
- If the sample-build script is not found, this test falls back to using `gmake` (GNU make on z/OS)

---

### 4. test-build-custom.sh
**Purpose**: Validates custom build command execution with PATH configuration and exit code handling

**Tests**:
- Configure PATH to include OEF bin directory
- Execute custom build command (e.g., `zdxbuild`)
- Capture stdout and stderr output
- Verify exit code capture and reporting (tests exit codes 0 and 8)
- Verify build completion status
- Handle build failures gracefully
- Test with various command arguments and environment variables

**How to run**:
```bash
cd Testing
./test-build-custom.sh [custom-build-command]
```

**Expected results**:
- ✓ PATH configured with OEF bin directory
- ✓ Custom build command executes with proper PATH
- ✓ Build output is captured
- ✓ Exit code 0 captured correctly
- ✓ Exit code 8 captured correctly
- ✓ Build completes successfully
- ✓ Exit codes properly reported

**Note**:
- This test now includes PATH configuration before running custom build commands
- Tests verify that exit codes are properly captured and reported
- A test `zdxbuild` script is available in the root directory for testing purposes

---

### 5. sample-build
**Purpose**: Sample build script for testing purposes

**Features**:
- Outputs to both stdout and stderr
- Returns configurable success/failure status
- Can be copied to z/OS for testing
- Simulates real build behavior

**Usage**:
```bash
# Copy to z/OS using sftp
sftp fultonm_9_47_80_126 <<EOF
cd ~/projects
put sample-build
EOF

# Tag as UTF-8 and make executable
ssh fultonm_9_47_80_126 "cd ~/projects && chtag -tc UTF8 sample-build && chmod +x sample-build"

# Execute remotely
ssh fultonm_9_47_80_126 "cd ~/projects && ./sample-build"
```

---

### 6. test-file-encoding.sh
**Purpose**: Validates file encoding handling procedures on z/OS

**Tests**:
- Upload file with sftp
- Tag file as UTF-8 with chtag
- Verify file encoding tag with ls -T
- Download UTF-8 tagged file
- Detect untagged files
- Convert files using iconv (IBM-1047 to UTF-8)
- Download converted files
- Check multiple file tags

**How to run**:
```bash
cd Testing
./test-file-encoding.sh
```

**Expected results**:
- ✓ File uploaded successfully with sftp
- ✓ File tagged as UTF-8
- ✓ File tag verified correctly
- ✓ UTF-8 file downloaded with correct content
- ✓ Untagged files detected
- ✓ iconv conversion successful
- ✓ Converted file downloaded
- ✓ Multiple file tags checked

**Note**: This test comprehensively validates the entire file encoding workflow including upload, tagging, verification, conversion, and download procedures.

---

## Running All Tests

To run all tests sequentially:

```bash
cd Testing
for test in test-*.sh; do
    echo "=========================================="
    echo "Running: $test"
    echo "=========================================="
    ./$test
    echo ""
done
```

## Test Output Format

Each test script follows this output format:

```
========================================
TEST: [Test Name]
========================================
Description: [What is being tested]

[Test execution output]

Result: ✓ PASS / ✗ FAIL
========================================
```

## Troubleshooting

### SSH Connection Issues
- Verify SSH key is loaded: `ssh-add -l`
- Test manual connection: `ssh fultonm_9_47_80_126`
- Check SSH config: `~/.ssh/config`

### Permission Issues
- Ensure test scripts are executable: `chmod +x test-*.sh`
- Verify remote directory permissions: `ssh fultonm_9_47_80_126 "ls -ld ~/projects"`

### Sync Issues
- Check sftp is available: `which sftp`
- Verify remote path exists: `ssh fultonm_9_47_80_126 "mkdir -p ~/projects"`
- Ensure files are tagged after upload: `ssh fultonm_9_47_80_126 "ls -T ~/projects/filename"`
- Note: Tests use `sftp` for proper file transfer and encoding handling

### Build Issues
- Verify build script is executable on z/OS
- Check build dependencies are installed
- Review build output for specific errors

## Configuration

All tests use the following configuration:
- **SSH Host**: `fultonm_9_47_80_126`
- **Remote Directory**: `~/projects`
- **Local Directory**: `/Users/fultonm/BobRemoteZ`

To modify these settings, edit the variables at the top of each test script.

## Notes

- Tests are designed to be non-destructive
- Test files are prefixed with `test-` for easy cleanup
- All tests include cleanup procedures
- Tests can be run independently or as a suite