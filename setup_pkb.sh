#!/bin/bash
# Prepare this host to work with the personal knowledge base: an Obsidian vault in a private git repository.
#
# Idempotent. It clones the vault when the vault is absent. It never changes an existing vault.
#
# Environment:
#   PKB_DIR     Vault location. Default: ~/pkb.
#   PKB_REMOTE  Git remote of the vault. Default: git@github.com:proleu/pkb.git.
set -euo pipefail

PKB_DIR="${PKB_DIR:-${HOME}/pkb}"
PKB_REMOTE="${PKB_REMOTE:-git@github.com:proleu/pkb.git}"

step() { echo; echo "==> $*"; }
info() { echo "    $*"; }

step "Vault"
if [ -d "${PKB_DIR}/.git" ]; then
    info "present: $PKB_DIR"
elif [ -e "$PKB_DIR" ]; then
    echo "error: $PKB_DIR exists and is not a git repository" >&2
    exit 1
elif ! git clone "$PKB_REMOTE" "$PKB_DIR"; then
    echo "error: cannot clone $PKB_REMOTE; check that this host has access to the repository" >&2
    exit 1
fi

step "Next"
info "Open Obsidian, select 'Open folder as vault', and select $PKB_DIR"
