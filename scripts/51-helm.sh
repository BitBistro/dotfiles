#!/bin/sh
set -eu
OSENV="${2:-linux}"

if [ "$OSENV" != "linux" ]; then
    exit 0
fi

if command -v helm >/dev/null 2>&1; then
    exit 0
fi

# Helm's apt repo signing key (Buildkite-hosted). Pinned on first use
# 2026-12-16; Helm does not publish the fingerprint. If this fails after a
# key rotation, confirm the new key with the Helm project before updating.
EXPECTED="DDF78C3E6EBB2D2CC223C95C62BA89D07698DBC6"
TMPKEY="$(mktemp)"
trap 'rm -f "$TMPKEY"' EXIT
curl -fsSL https://packages.buildkite.com/helm-linux/helm-debian/gpgkey | gpg --dearmor > "$TMPKEY"
FPR="$(gpg --show-keys --with-colons "$TMPKEY" 2>/dev/null | awk -F: '$1 == "fpr" {print $10; exit}')"
if [ "$FPR" != "$EXPECTED" ]; then
    echo "ERROR: Helm signing key fingerprint mismatch (expected $EXPECTED, got ${FPR:-none})" >&2
    exit 1
fi
sudo install -m 0644 "$TMPKEY" /usr/share/keyrings/helm.gpg
echo "deb [signed-by=/usr/share/keyrings/helm.gpg] https://packages.buildkite.com/helm-linux/helm-debian/any/ any main" | sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
sudo apt-get update
sudo apt-get install -y helm
