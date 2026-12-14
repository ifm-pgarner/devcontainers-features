#!/bin/bash
#-------------------------------------------------------------------------------------------------------------
# Scenario test: install a pinned version. Matches "install_pinned_version" in scenarios.json.
#-------------------------------------------------------------------------------------------------------------
set -e

source dev-container-features-test-lib

check "sqlcmd on PATH"           bash -lc "command -v sqlcmd"
check "pinned version installed" bash -lc "sqlcmd --version | grep -F 1.10.0"

reportResults
