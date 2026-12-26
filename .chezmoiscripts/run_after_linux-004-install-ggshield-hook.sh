#!/bin/bash

# Idempotent: (re)generates the ggshield global pre-commit hook script at
# ~/.local/share/ggshield/git-hooks/pre-commit. The matching core.hooksPath
# in ~/.gitconfig is set by dot_gitconfig.tmpl — no git config mutation here.
#
# ggshield refuses every commit once the workspace has used up its GitGuardian
# calls, so a part of our own follows its hook: gitleaks scans the staged lines
# then. See "The Pre-Commit Secret Scan" in AGENTS.md before changing it.

set -euo pipefail

prefix="ggshield-hook"

ggshield_bin=""

# Non-interactive chezmoi runs may not have ~/.local/bin on PATH (pipx's default
# bin dir), so fall back to a direct file check before giving up.
if command -v ggshield &>/dev/null; then
    ggshield_bin="$(command -v ggshield)"
elif [[ -x "$HOME/.local/bin/ggshield" ]]; then
    ggshield_bin="$HOME/.local/bin/ggshield"
else
    echo "[$prefix] WARN: ggshield not found on PATH or at ~/.local/bin/ggshield, skipping" >&2
    exit 0
fi

# --mode global writes the hook script into the shared git-hooks dir.
# It also *attempts* to set core.hooksPath globally, but since we already
# own that setting via dot_gitconfig.tmpl the net result is unchanged.
"$ggshield_bin" install --mode global --force >&2 || {
    echo "[$prefix] ERROR: failed to install ggshield global hook" >&2
    exit 1
}

# Never create the file here: a hook without ggshield's part would scan nothing.
hook="$HOME/.local/share/ggshield/git-hooks/pre-commit"
if [[ ! -f "$hook" ]]; then
    echo "[$prefix] ERROR: ggshield did not write its hook to $hook" >&2
    exit 1
fi

# ggshield's hook ends on its scan, so this part starts from that scan's exit code.
cat >>"$hook" <<'HOOK'

# Added by the dotfiles, which write this file again on every apply: when the workspace has no
# GitGuardian calls left, gitleaks scans the staged lines. Any other failure refuses the commit.
code=$?
# 128 is ggshield's code for every failure without one of its own, so the quota is asked too.
if [ "$code" -ne 128 ] || ! ggshield quota --json 2>/dev/null | grep -Eq '"remaining": *(0|-[0-9]+)[,}]'; then
    exit "$code"
fi
if ! command -v gitleaks >/dev/null 2>&1; then
    echo '[ggshield-hook] ERROR: GitGuardian has no calls left and gitleaks is not installed, so nothing scanned this commit' >&2
    exit "$code"
fi
echo '[ggshield-hook] WARN: GitGuardian has no calls left, so gitleaks scans the staged lines instead' >&2

# gitleaks reads the diff git writes, and finds nothing in one git colours (`color.ui=always`). git
# reads this variable, where `git -c` puts its settings, after every other setting.
export GIT_CONFIG_PARAMETERS="${GIT_CONFIG_PARAMETERS:+$GIT_CONFIG_PARAMETERS }'color.diff=false'"

# A clean scan exits 0 and prints nothing. The exit code alone proves nothing: gitleaks 8.30.1 exits
# 0 when git fails to give it the diff, having only printed git's error.
scan_staged() {
    output=$(gitleaks git --staged --redact --verbose --no-banner --no-color --log-level error "$@" 2>&1) &&
        [ -z "$output" ] && return
    printf '%s\n' "$output" >&2
    echo '[ggshield-hook] ERROR: gitleaks found a possible secret or could not scan (above), so this commit is refused. For a false positive, add its Fingerprint to .gitleaksignore' >&2
    exit 1
}
scan_staged
# The second rule set of the shared pipelines' own gitleaks scan, where that checkout exists.
rules="$HOME/Development/github.com/rios0rios0/pipelines/global/scripts/tools/gitleaks/.gitleaks.toml"
if [ -f "$rules" ]; then
    scan_staged --config "$rules"
fi
HOOK

echo "[$prefix] global pre-commit hook ready" >&2
