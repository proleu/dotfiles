#!/bin/bash
# Prepare this host to work with the personal knowledge base: an Obsidian vault in a private git repository.
#
# Idempotent. It clones the vault when the vault is absent. It never changes an existing vault.
# On a host with systemd, it also installs a user timer that runs `just sync` in the vault.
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

step "Sync timer"
if ! systemctl --user show-environment >/dev/null 2>&1; then
    info "skipped: this host has no systemd user manager"
elif ! JUST="$(command -v just)"; then
    info "skipped: just is not installed"
else
    UNIT_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user"
    mkdir -p "$UNIT_DIR"
    # systemd does not search PATH for the command, thus the unit has the full path of just.
    cat > "${UNIT_DIR}/pkb-sync.service" <<EOF
[Unit]
Description=Sync the personal knowledge base with its git remote

[Service]
Type=oneshot
ExecStart=${JUST} --justfile ${PKB_DIR}/justfile sync
EOF
    cat > "${UNIT_DIR}/pkb-sync.timer" <<EOF
[Unit]
Description=Sync the personal knowledge base each 15 minutes

[Timer]
OnStartupSec=2min
OnUnitActiveSec=15min

[Install]
WantedBy=timers.target
EOF
    systemctl --user daemon-reload
    systemctl --user enable --now pkb-sync.timer
    info "enabled: pkb-sync.timer (see: systemctl --user status pkb-sync.service)"
fi

step "Next"
info "Open Obsidian, select 'Open folder as vault', and select $PKB_DIR"
