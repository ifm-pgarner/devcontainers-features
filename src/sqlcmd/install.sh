#!/usr/bin/env bash
#-------------------------------------------------------------------------------------------------------------
# Installs Microsoft's `sqlcmd` CLI (go-sqlcmd) into /usr/local/bin so every
# user in the container can run it.
#
# Downloads the prebuilt binary from the microsoft/go-sqlcmd GitHub releases
# (distro-independent, unlike the Microsoft apt repo which lags new Ubuntu
# releases) and verifies it against the SHA256 digest GitHub publishes for the
# release asset.
#
# Credentials are NOT handled here: connection profiles live in
# ~/.sqlcmd/sqlconfig and are bind-mounted from the host by the consumer's
# devcontainer.json (see the README).
#-------------------------------------------------------------------------------------------------------------
set -euo pipefail

# Feature options are passed in as UPPERCASE environment variables.
VERSION="${VERSION:-latest}"
TARGET_DIR="/usr/local/bin"
REPO="microsoft/go-sqlcmd"

echo "Activating feature 'sqlcmd' (version=${VERSION})"

# ---------------------------------------------------------------------------
# Ensure the tools we need are present.
# ---------------------------------------------------------------------------
missing=0
for tool in curl tar bzip2 sha256sum; do
    command -v "${tool}" >/dev/null 2>&1 || missing=1
done
if [ "${missing}" -eq 1 ]; then
    if command -v apt-get >/dev/null 2>&1; then
        echo "Installing prerequisites with apt-get..."
        apt-get update -y
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends curl ca-certificates tar bzip2 coreutils
        rm -rf /var/lib/apt/lists/*
    else
        echo "ERROR: curl, tar, bzip2 and sha256sum are required and no apt-get was found to install them." >&2
        exit 1
    fi
fi

case "$(uname -m)" in
    x86_64 | amd64)  ARCH="amd64" ;;
    aarch64 | arm64) ARCH="arm64" ;;
    *)
        echo "ERROR: unsupported architecture '$(uname -m)'." >&2
        exit 1
        ;;
esac

# ---------------------------------------------------------------------------
# Resolve 'latest' via the /releases/latest redirect (no API rate limit).
# ---------------------------------------------------------------------------
if [ "${VERSION}" = "latest" ]; then
    LATEST_URL="$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/${REPO}/releases/latest")"
    VERSION="${LATEST_URL##*/}"
fi
VERSION="${VERSION#v}"
if ! [[ "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "ERROR: could not determine a valid sqlcmd version (got '${VERSION}')." >&2
    exit 1
fi

FILE="sqlcmd-linux-${ARCH}.tar.bz2"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

# ---------------------------------------------------------------------------
# Look up the published SHA256 digest for this asset. Fail closed if there is
# none (older releases did not publish digests).
# ---------------------------------------------------------------------------
curl -fsSL -o "${TMP_DIR}/release.json" "https://api.github.com/repos/${REPO}/releases/tags/v${VERSION}"
# Split the JSON into one line per asset (each starts with its API url), then
# pick the digest from the line for our asset. Avoids needing jq.
EXPECTED_SHA="$(tr -d '\n' < "${TMP_DIR}/release.json" \
    | sed 's|"url": *"[^"]*/releases/assets/|\n&|g' \
    | grep -E "\"name\": *\"${FILE}\"" \
    | grep -oE '"digest": *"sha256:[0-9a-f]{64}"' \
    | grep -oE '[0-9a-f]{64}' | head -n1 || true)"
if [ -z "${EXPECTED_SHA}" ]; then
    echo "ERROR: no SHA256 digest is published for ${FILE} in sqlcmd v${VERSION}; refusing to install unverified. Use a newer version." >&2
    exit 1
fi

echo "Downloading ${FILE} (v${VERSION})..."
curl -fsSL -o "${TMP_DIR}/${FILE}" "https://github.com/${REPO}/releases/download/v${VERSION}/${FILE}"

echo "Verifying SHA256 checksum..."
echo "${EXPECTED_SHA}  ${TMP_DIR}/${FILE}" | sha256sum -c -

mkdir "${TMP_DIR}/out"
tar -xjf "${TMP_DIR}/${FILE}" -C "${TMP_DIR}/out"
BIN="$(find "${TMP_DIR}/out" -type f -name sqlcmd | head -n1)"
if [ -z "${BIN}" ]; then
    echo "ERROR: 'sqlcmd' binary not found in ${FILE}." >&2
    exit 1
fi
install -m 0755 "${BIN}" "${TARGET_DIR}/sqlcmd"

if ! command -v sqlcmd >/dev/null 2>&1; then
    echo "ERROR: 'sqlcmd' was not found on PATH after installation." >&2
    exit 1
fi
echo "Installed: $(sqlcmd --version)"

echo "Done. 'sqlcmd' is on PATH. Bind-mount ~/.sqlcmd from the host to reuse your connection profiles."
