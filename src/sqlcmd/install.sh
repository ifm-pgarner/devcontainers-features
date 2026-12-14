#!/usr/bin/env bash
#-------------------------------------------------------------------------------------------------------------
# Installs Microsoft's `sqlcmd` CLI (go-sqlcmd) from the official Microsoft
# package repository (packages.microsoft.com), so the package is GPG-verified
# by apt. Supports Debian and Ubuntu base images.
#
# Credentials are NOT handled here: connection profiles live in
# ~/.sqlcmd/sqlconfig and are bind-mounted from the host by the consumer's
# devcontainer.json (see the README).
#-------------------------------------------------------------------------------------------------------------
set -euo pipefail

# Feature options are passed in as UPPERCASE environment variables.
VERSION="${VERSION:-latest}"

echo "Activating feature 'sqlcmd' (version=${VERSION})"

if ! command -v apt-get >/dev/null 2>&1; then
    echo "ERROR: this feature needs a Debian/Ubuntu base image (apt-get not found)." >&2
    exit 1
fi

# Read os-release in a subshell: it defines its own VERSION variable, which
# would otherwise overwrite the feature's VERSION option.
ID="$(. /etc/os-release && echo "${ID}")"
VERSION_ID="$(. /etc/os-release && echo "${VERSION_ID}")"
case "${ID}" in
    ubuntu | debian) ;;
    *)
        echo "ERROR: unsupported distro '${ID}'. Only Debian and Ubuntu are supported." >&2
        exit 1
        ;;
esac

# Microsoft publishes Debian repos by major version and Ubuntu repos by full VERSION_ID.
REPO_VERSION="${VERSION_ID}"
if [ "${ID}" = "debian" ]; then
    REPO_VERSION="${VERSION_ID%%.*}"
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y --no-install-recommends curl ca-certificates

# ---------------------------------------------------------------------------
# Register the Microsoft repository (the documented method: a small
# packages-microsoft-prod .deb that installs the signing key and sources list).
# ---------------------------------------------------------------------------
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

PROD_DEB="${TMP_DIR}/packages-microsoft-prod.deb"
curl -fsSL -o "${PROD_DEB}" "https://packages.microsoft.com/config/${ID}/${REPO_VERSION}/packages-microsoft-prod.deb"
dpkg -i "${PROD_DEB}"
apt-get update -y

# ---------------------------------------------------------------------------
# Install, optionally pinned. Pinned versions are matched as a prefix of the
# package version (1.8.0 matches 1.8.0-1).
# ---------------------------------------------------------------------------
PACKAGE="sqlcmd"
if [ "${VERSION}" != "latest" ]; then
    VERSION="${VERSION#v}"
    if ! [[ "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "ERROR: invalid version '${VERSION}' (expected e.g. 1.8.0 or 'latest')." >&2
        exit 1
    fi
    PKG_VERSION="$(apt-cache madison sqlcmd | awk '{print $3}' | grep -E "^${VERSION//./\\.}(-|$)" | head -n1 || true)"
    if [ -z "${PKG_VERSION}" ]; then
        echo "ERROR: sqlcmd version '${VERSION}' not found in the Microsoft repository." >&2
        exit 1
    fi
    PACKAGE="sqlcmd=${PKG_VERSION}"
fi

apt-get install -y --no-install-recommends "${PACKAGE}"
rm -rf /var/lib/apt/lists/*

if ! command -v sqlcmd >/dev/null 2>&1; then
    echo "ERROR: 'sqlcmd' was not found on PATH after installation." >&2
    exit 1
fi
echo "Installed: $(sqlcmd --version)"

echo "Done. 'sqlcmd' is on PATH. Bind-mount ~/.sqlcmd from the host to reuse your connection profiles."
