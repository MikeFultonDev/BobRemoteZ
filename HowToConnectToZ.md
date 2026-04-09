# How to connect to Z

## Overview

To connect to Z, short for z/OS, you need to use the following information:

- The name of the Z system. This can either be an IP address, a hostname, or an ssh host.
  Ideally this is an ssh host so that you can use the ssh command to connect.

If you want to run a command on Z, you will also need to know:

- the remote directory to run the command from. The default remote directory is "~/projects".
- the command to run.

When we connect to Z, we always want to first synchronize the current project to Z.
To perform the synchronization, we will use git, treating the local project as the primary
source of truth, and the remote Z system as the location we sync to.

If you want to build this project remotely on the Z system, you need to know:

- the name of the build command. The default is "build".

We will use git as follows:

- check if the Z system has a git repository in the remote directory that matches the
  local git repository. If not, an initial full git clone will be performed from the
  local system to the remote Z directory.
- check if the Z system is using the same branch as the local system. If not, change to that
  branch.
- have git create a patch file of changes between the local project and what is checked in to
  the github.com or github.ibm.com repository (NOT the Z system).
- use sftp to upload the patch file to the Z system.
- apply the git patch to the git repository on the remote system.

In order to run git on the Z system, we will need to know the location where git is
installed on the Z system.

## Configuration Information

We do not want to replicate any information that has already been defined.

- The ssh host information is already defined in the "~/.ssh/config" file.
- The name of the Z system is defined in the "settings.json" file under: "IBM Z Developer Experience.build.server".
- The name of the Z system remote directory to run commands from is defined in the "settings.json" file
  under: "IBM Z Developer Experience.build.serverRoot".
- The name of the Z system remote build command is defined in the "settings.json" file
  under: "IBM Z Developer Experience.build.buildFileName".
- The "settings.json" file may be at global scope, workspace scope, or folder scope.

```json
{
"IBM Z Developer Experience.build.buildFileName": "build",
"IBM Z Developer Experience.build.server": "user_z_system_name",
"IBM Z Developer Experience.build.serverRoot": "~/projects"
}
```

- The location of the git, bash, and gmake programs on the Z system is already defined
  in the .zdx.json file in the root of the current project.
  You want to look for the "remoteOefDir" property which
  indicates the root directory path of the remote OEF product files.
  The 'bin' directory in the "remoteOefDir" directory path is where the git, bash,
  and gmake programs are located. Look for "remoteOefDir" in the "buildSettings" section of the .zdx.json file, e.g.

```json
  "buildSettings": {
    "remoteOefDir": "/usr/lpp/IBM/foz/v1r1",
  }
```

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

## Important Notes for z/OS Bash Scripts

When generating bash scripts that will run on z/OS, there are critical differences from standard Unix/Linux systems:

### Shebang Line

**Always use `#!/bin/env bash` instead of `#!/bin/bash`**

On z/OS, bash is NOT necessarily located in `/bin`. The correct shebang line is:

```bash
#!/bin/env bash
```

This ensures the script will find bash regardless of where it's installed on the z/OS system.

### PATH Configuration

**CRITICAL**: Before running git, bash, or gmake commands on z/OS, you MUST export the PATH to include the OEF directory:

```bash
# Export PATH to include OEF bin directory
export PATH="${REMOTE_OEF_DIR}/bin:$PATH"
```

This ensures that git, bash, and gmake are accessible from the OEF installation directory. The `REMOTE_OEF_DIR` value comes from the `remoteOefDir` property in the `.zdx.json` file.

**Important Notes about GNU Make on z/OS**:
- GNU make is available as `gmake` (not `make`) in the OEF bin directory
- Always use `gmake` (not `./gmake`) - the PATH configuration allows direct command reference
- The PATH MUST be set before executing gmake, otherwise the command will not be found
- When you need to run make commands on z/OS, use `gmake` instead of `make`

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

### Example Script for z/OS

```bash
#!/bin/env bash

# Set up PATH for z/OS
REMOTE_OEF_DIR="/usr/lpp/IBM/foz/v1r1"  # Default OEF directory, get from .zdx.json
export PATH="${REMOTE_OEF_DIR}/bin:$PATH"

# Now you can safely use git, bash, and gmake commands
git status
bash --version
gmake --version

# Example: Run gmake and capture exit code
gmake
BUILD_EXIT_CODE=$?
echo "Build completed with exit code: $BUILD_EXIT_CODE"

if [ $BUILD_EXIT_CODE -eq 0 ]; then
    echo "Build successful"
else
    echo "Build failed with exit code: $BUILD_EXIT_CODE"
    exit $BUILD_EXIT_CODE
fi
```

### Why This Matters

- z/OS has a different filesystem structure than traditional Unix/Linux systems
- The Open Enterprise Foundation (OEF) provides Unix-like tools including git, bash, and gmake
- These tools are installed in a configurable location, not standard system paths
- Using `#!/bin/env bash` and properly setting PATH ensures scripts work correctly
- On z/OS, GNU make is called `gmake` (not `make`) to distinguish it from the system make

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

- Reference `gmake` directly (not `./gmake`)
- Ensure PATH includes OEF bin directory
- This allows using `gmake`, `git`, `bash` without full paths

**Example:**
```bash
export PATH="${REMOTE_OEF_DIR}/bin:$PATH"
gmake --version  # Works without ./ prefix
```
