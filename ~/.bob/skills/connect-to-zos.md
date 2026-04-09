# Skill: Connecting to z/OS Systems

## Overview

This skill documents how to connect to z/OS (Z) systems from any workspace on this Mac. Use this information when you need to interact with remote z/OS mainframe systems.

## Key Concepts

To connect to a z/OS system, you need:

- **System Name**: Can be an IP address, hostname, or SSH host (preferably SSH host for easier connection)
- **Remote Directory**: Where to run commands (default: `~/projects`)
- **Build Command**: Name of the build command (default: `build`)

## Connection Workflow

When connecting to z/OS, always follow this workflow:

1. **Synchronize the project** - Use git to sync local project to remote z/OS system
2. **Local is source of truth** - Treat local project as primary, remote z/OS as sync target

### Git Synchronization Process

1. Check if z/OS system has matching git repository in remote directory
   - If not, perform initial full git clone from local to remote
2. Verify z/OS system is on same branch as local
   - If not, switch to matching branch
3. Create patch file of changes between local project and GitHub repository (NOT z/OS system)
4. Upload patch file to z/OS via SFTP
5. Apply git patch to remote repository

## Configuration Sources

**Do not replicate information already defined elsewhere.** Reference these existing configurations:

### 1. SSH Configuration
- **Location**: `~/.ssh/config`
- **Contains**: SSH host information

### 2. IBM Z Developer Experience Settings
- **Location**: `settings.json` (global, workspace, or folder scope)
- **Key Settings**:
  - `IBM Z Developer Experience.build.server` - z/OS system name
  - `IBM Z Developer Experience.build.serverRoot` - Remote directory path
  - `IBM Z Developer Experience.build.buildFileName` - Build command name

**Example settings.json:**
```json
{
  "IBM Z Developer Experience.build.buildFileName": "build",
  "IBM Z Developer Experience.build.server": "user_z_system_name",
  "IBM Z Developer Experience.build.serverRoot": "~/projects"
}
```

### 3. Project Configuration (.zdx.json)
- **Location**: Root of current project
- **Key Property**: `remoteOefDir` in `buildSettings` section
- **Purpose**: Indicates root directory of remote OEF product files
- **Important**: The `bin` directory within `remoteOefDir` contains git, bash, and gmake programs

**Example .zdx.json structure:**
```json
{
  "buildSettings": {
    "remoteOefDir": "/usr/lpp/IBM/foz/v1r1"
  }
}
```

## Required Information Checklist

Before connecting to z/OS, gather:

- [ ] z/OS system name (from settings.json or SSH config)
- [ ] Remote directory path (from settings.json, default: `~/projects`)
- [ ] Build command name (from settings.json, default: `build`)
- [ ] Git/bash/gmake location (from .zdx.json remoteOefDir + `/bin`)
- [ ] SSH access configured (in ~/.ssh/config)

## Usage Notes

- Always sync before running commands on z/OS
- Use git patches for efficient synchronization
- Reference existing configurations rather than duplicating
- The remote OEF bin directory path is: `{remoteOefDir}/bin`
- Git, bash, and gmake executables are in the OEF bin directory
- **Important**: On z/OS, use `gmake` (not `make`) for GNU make commands

## Common Tasks

### To run a command on z/OS:
1. Sync project using git workflow above
2. SSH to system using configured host
3. Navigate to remote directory
4. Execute command using remote bash/git/gmake from OEF bin

### To build project on z/OS:
1. Sync project
2. SSH to system
3. Navigate to remote directory
4. Run build command (from settings.json)
5. If using make, remember to use `gmake` instead of `make`

## Critical: z/OS Shell Requirements for SSH Commands

**IMPORTANT**: The default z/OS shell is NOT UTF-8/ASCII aware, but bash IS. All SSH commands must run inside bash to handle UTF-8 content correctly.

### Why This Matters

- **Default z/OS shell**: Not UTF-8/ASCII aware - can corrupt UTF-8 content
- **bash shell**: UTF-8/ASCII aware - handles UTF-8 content correctly
- **Impact**: Without using bash, file content can be corrupted during remote operations

### Required SSH Command Syntax

**All SSH commands MUST use this syntax:**

```bash
ssh host "bash -c 'command'"
```

**Examples:**

```bash
# Wrong - uses default shell (may corrupt UTF-8 content)
ssh host "cd ~/projects && cat file.txt"

# Correct - uses bash shell (handles UTF-8 correctly)
ssh host "bash -c 'cd ~/projects && cat file.txt'"

# Multiple commands in bash
ssh host "bash -c 'cd ~/projects && ls -l && cat file.txt'"

# With variables (note the quoting)
REMOTE_DIR="~/projects"
ssh host "bash -c 'cd $REMOTE_DIR && pwd'"
```

### Quoting Rules for bash -c

When using `bash -c`, follow these quoting rules:

1. **Outer quotes**: Use double quotes for the SSH command
2. **Inner quotes**: Use single quotes for the bash -c command
3. **Variable expansion**: Variables outside single quotes will be expanded by the local shell
4. **Escaping**: If you need single quotes inside the bash command, escape them or use double quotes

**Examples:**

```bash
# Simple command
ssh host "bash -c 'echo Hello'"

# Command with local variable expansion
FILE="test.txt"
ssh host "bash -c 'cat $FILE'"  # $FILE expanded locally

# Command with remote variable
ssh host "bash -c 'echo $HOME'"  # $HOME expanded remotely

# Complex command with pipes
ssh host "bash -c 'ls -l | grep txt'"
```

## File Transfer and Encoding on z/OS

### Uploading Files to z/OS

When transferring files to z/OS, proper encoding handling is critical:

- **Use `sftp` (not `scp`)** to transfer files
- After upload, tag files as UTF-8: `chtag -tc UTF8 <file>`
- This ensures proper encoding handling by z/OS

**Example:**
```bash
# Upload file using sftp
sftp user@zos_host <<EOF
put localfile.txt remotedir/localfile.txt
EOF

# Tag the file as UTF-8
ssh user@zos_host "chtag -tc UTF8 remotedir/localfile.txt"
```

### Downloading Files from z/OS

Before downloading files, check their encoding:

1. **Check file encoding first**: `ls -T <file>`
2. **File tag possibilities**:
   - **Untagged**: Treat as IBM-1047, convert before download
   - **ISO8859-1 (ASCII)**: Download directly with sftp
   - **UTF-8**: Download directly with sftp
   - **Other code page**: Convert first using iconv

**Conversion syntax**: `iconv -f <code page> -t UTF8 <infile> >outfile`

**Example for IBM-1047**:
```bash
# Check file encoding
ssh user@zos_host "ls -T remotefile.txt"

# If untagged or IBM-1047, convert to UTF-8
ssh user@zos_host "iconv -f IBM-1047 -t UTF8 remotefile.txt >remotefile_utf8.txt"

# Download the converted file
sftp user@zos_host <<EOF
get remotefile_utf8.txt
EOF
```

### PATH Configuration

**CRITICAL**: Before running git, bash, or gmake commands on z/OS, you MUST export the PATH to include the OEF directory:

```bash
# Export PATH to include OEF bin directory
export PATH="${REMOTE_OEF_DIR}/bin:$PATH"
```

**Important Notes**:
- Reference `gmake` directly (not `./gmake`)
- The PATH MUST be set before executing gmake, otherwise the command will not be found
- This allows using `gmake`, `git`, `bash` without full paths
- The `REMOTE_OEF_DIR` value comes from the `remoteOefDir` property in the `.zdx.json` file

**Example:**
```bash
export PATH="${REMOTE_OEF_DIR}/bin:$PATH"
gmake --version  # Works without ./ prefix
```

### Build Exit Codes

Build commands on z/OS return exit codes that indicate success or failure:

- **Exit code 0**: Build completed successfully
- **Non-zero exit code**: Build failed or encountered errors
- **Exit code 8**: Common z/OS build warning/error code

**Always capture and report exit codes** when running build commands:

```bash
# Run build and capture exit code
gmake
BUILD_EXIT_CODE=$?
echo "Build completed with exit code: $BUILD_EXIT_CODE"

# Check if build succeeded
if [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo "Build successful"
else
    echo "Build failed with exit code: $BUILD_EXIT_CODE"
fi
```

**Important**: Exit codes provide critical information about build status. Always check and report them to understand whether a build succeeded or failed.