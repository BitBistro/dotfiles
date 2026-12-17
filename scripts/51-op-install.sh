#!/bin/bash
# Install 1Password CLI (op) into ~/.local/bin
set -eu

# BASEDIR="$1"
OSENV="${2:-linux}"

if [ "$OSENV" != "linux" ] && [ "$OSENV" != "darwin" ]; then
    exit 0
fi

# Detect architecture
case "$(uname -m)" in
    x86_64|amd64) _ARCH="amd64" ;;
    aarch64|arm64) _ARCH="arm64" ;;
    *) echo "Unsupported arch: $(uname -m)" >&2; exit 255 ;;
esac

INSTALL_DIR="$HOME/.local/bin"
INSTALL_PATH="$INSTALL_DIR/op"

# 1Password's CLI signing key, as given in its install docs
# (gpg --receive-keys from keyserver.ubuntu.com; see 1password.dev/cli).
# The zip ships op.sig; op is installed only if it verifies against this key.
OP_SIGNING_FPR="3FEF9748469ADBE15DA7CA80AC2D62742012EA22"
OP_KEY_URL="https://keyserver.ubuntu.com/pks/lookup?op=get&options=mr&search=0x${OP_SIGNING_FPR}"

# Check dependencies
for dep in unzip gpg; do
    if ! command -v "$dep" >/dev/null 2>&1; then
        echo "missing dependency: $dep" >&2
        exit 255
    fi
done

# Fetch release metadata from 1Password release history page
release_html="$(curl -fsSL 'https://app-updates.agilebits.com/product_history/CLI2')" || exit 255
_DL="$(printf '%s\n' "$release_html" | grep -oE "https://[^\"]+op_linux_${_ARCH}[^\"]+\.zip" | grep -v 'beta' | awk 'NR==1')"
_VER_TAG="$(echo "$_DL" | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' | awk 'NR==1')"
_LATEST_VER="${_VER_TAG#v}"

if [ -z "$_LATEST_VER" ] || [ -z "$_DL" ]; then
    echo "Could not determine latest 1Password CLI version or download URL" >&2
    exit 255
fi

# Check if current install matches latest version
if [ -x "$INSTALL_PATH" ]; then
    _CURRENT_VER_OUT="$("$INSTALL_PATH" --version 2>/dev/null || true)"
    _CURRENT_VER="$(echo "$_CURRENT_VER_OUT" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | awk 'NR==1' || true)"
    if [ "$_CURRENT_VER" = "$_LATEST_VER" ]; then
        echo "Already have the latest 1Password CLI ($_LATEST_VER)"
        exit 0
    fi
fi

tmpdir="$(mktemp -d)"
trap '[ -n "$tmpdir" ] && [ -d "$tmpdir" ] && rm -rf "$tmpdir"' EXIT
zip_tmp="$tmpdir/op.zip"

echo "Updating 1Password CLI to ${_LATEST_VER}"
echo "Downloading $_DL"
curl -fsSL "$_DL" -o "$zip_tmp" || exit 255

unzip -q -o "$zip_tmp" op op.sig -d "$tmpdir" || exit 255

# Verify in a throwaway keyring; never touch the user's.
gnupg_tmp="$tmpdir/gnupg"
install -d -m 700 "$gnupg_tmp"
curl -fsSL "$OP_KEY_URL" | gpg -q --homedir "$gnupg_tmp" --import 2>/dev/null || {
    echo "could not fetch 1Password signing key $OP_SIGNING_FPR" >&2
    exit 255
}
# VALIDSIG's last field is the signing key's primary fingerprint.
_SIGNER="$(gpg --homedir "$gnupg_tmp" --status-fd 1 --verify "$tmpdir/op.sig" "$tmpdir/op" 2>/dev/null \
    | awk '$2 == "VALIDSIG" {print $NF}')" || true
if [ "$_SIGNER" != "$OP_SIGNING_FPR" ]; then
    echo "1Password CLI signature check failed (signer: ${_SIGNER:-none})" >&2
    exit 255
fi
echo "Verified op signature from $OP_SIGNING_FPR"

mkdir -p "$INSTALL_DIR"
install -m 0755 "$tmpdir/op" "$INSTALL_PATH"
echo "Installed 1Password CLI to $INSTALL_PATH"
