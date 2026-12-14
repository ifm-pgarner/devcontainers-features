#!/bin/bash
#-------------------------------------------------------------------------------------------------------------
# Default test for the sqlcmd feature. Run automatically by:
#   devcontainer features test -f sqlcmd -i mcr.microsoft.com/devcontainers/base:ubuntu .
#-------------------------------------------------------------------------------------------------------------
set -e

source dev-container-features-test-lib

check "sqlcmd on PATH"   bash -lc "command -v sqlcmd"
check "sqlcmd --version" bash -lc "sqlcmd --version"
check "sqlcmd --help"    bash -lc "sqlcmd --help >/dev/null"

# Usable by the non-root container user, not only root.
check "runs as non-root user" bash -lc 'if [ "$(id -u)" -eq 0 ]; then su vscode -c "sqlcmd --version"; else sqlcmd --version; fi'

reportResults
