#!/bin/bash
set -euo pipefail

# Tests `install_autobump` in the Linux dependency installer without the network, as
# test-aisync-install.sh does for aisync: the function is lifted out of the installer, which renders
# it unchanged, `run_remote_installer` is a stub that records its call and stands in for autobump's
# install.sh, and `autobump` is a stub that records its arguments. Covers the install when autobump
# is missing, the skip when it is there, the self-update that keeps it current on every run (as
# install_aisync does with aisync), a first install found in ~/.local/bin before any shell put it
# on PATH, a failed self-update only warning, and a failed install failing before any self-update.
# The wiring: the Linux installer calls it, and the Android one, which builds autobump from source,
# never self-updates it.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"
LINUX_INSTALLER="$REPO_ROOT/.chezmoiscripts/run_once_before_linux-002-install-dependencies.sh.tmpl"
ANDROID_INSTALLER="$REPO_ROOT/.chezmoiscripts/run_once_before_android-002-install-dependencies.sh.tmpl"
INSTALL_URL="https://raw.githubusercontent.com/rios0rios0/autobump/main/install.sh"
EXIT_CODE=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "[test-autobump-install] testing the autobump install and self-update..." >&2

pass() { echo "[test-autobump-install] PASS: $1" >&2; }
fail() { echo "[test-autobump-install] FAIL: $1" >&2; EXIT_CODE=1; }

FUNCTION="$(sed -n '/^install_autobump() {$/,/^}$/p' "$LINUX_INSTALLER")"
if [[ -z "$FUNCTION" ]]; then
    fail "install_autobump was not found in the Linux installer"
    exit 1
fi
# shellcheck source=/dev/null
source <(printf '%s\n' "$FUNCTION")

# write_autobump <dir>: an autobump that records where it ran from and its arguments, and whose
# `self-update` exits $UPDATE_STATUS.
write_autobump() {
    local dir="$1"
    mkdir -p "$dir"
    cat >"$dir/autobump" <<'STUB'
#!/bin/bash
echo "$0 $*" >>"$CALLS"
if [[ "${1:-}" == self-update ]]; then
    exit "${UPDATE_STATUS:-0}"
fi
STUB
    chmod +x "$dir/autobump"
}

# Stands in for the library's `run_remote_installer`: records the call, then leaves autobump in
# ~/.local/bin as install.sh does, unless $INSTALLER_FAIL is set.
run_remote_installer() {
    echo "installer $*" >>"$CALLS"
    [[ -z "${INSTALLER_FAIL:-}" ]] || return 1
    write_autobump "$HOME/.local/bin"
}

CASE=0
new_case() {
    CASE=$((CASE + 1))
    export HOME="$TMP/case-$CASE/home"
    export CALLS="$TMP/case-$CASE/calls"
    mkdir -p "$HOME"
    : >"$CALLS"
    unset INSTALLER_FAIL UPDATE_STATUS
}

# run_function [dir]: install_autobump with PATH holding only the system's own directories (and
# the given one first), so the machine's real autobump can never answer.
run_function() {
    local path="$SYSTEM_PATH"
    if [[ -n "${1:-}" ]]; then
        path="$1:$path"
    fi
    PATH="$path" install_autobump >"$TMP/out" 2>&1 && STATUS=0 || STATUS=$?
}

# --- autobump already installed ----------------------------------------------------------------
new_case
write_autobump "$TMP/case-$CASE/bin"
run_function "$TMP/case-$CASE/bin"
if [[ "$STATUS" -eq 0 ]] && ! grep -q '^installer ' "$CALLS" && grep -q "already installed, skipping" "$TMP/out"; then
    pass "skips the install when autobump is already on PATH"
else
    fail "skips the install when autobump is already on PATH (status $STATUS, calls: $(cat "$CALLS"))"
fi
if [[ "$(cat "$CALLS")" == "$TMP/case-$CASE/bin/autobump self-update --force" ]]; then
    pass "self-updates an installed autobump on every run, without a prompt"
else
    fail "self-updates an installed autobump on every run, without a prompt (calls: $(cat "$CALLS"))"
fi

# --- autobump missing ----------------------------------------------------------------------------
new_case
run_function
if [[ "$STATUS" -eq 0 && "$(head -1 "$CALLS")" == "installer autobump $INSTALL_URL" ]]; then
    pass "installs a missing autobump through the upstream install.sh"
else
    fail "installs a missing autobump through the upstream install.sh (status $STATUS, calls: $(cat "$CALLS"))"
fi
if [[ "$(sed -n 2p "$CALLS")" == "$HOME/.local/bin/autobump self-update --force" ]]; then
    pass "self-updates the autobump it just put in ~/.local/bin, which PATH lacked"
else
    fail "self-updates the autobump it just put in ~/.local/bin, which PATH lacked (calls: $(cat "$CALLS"))"
fi

# --- failures --------------------------------------------------------------------------------
new_case
write_autobump "$TMP/case-$CASE/bin"
export UPDATE_STATUS=1
run_function "$TMP/case-$CASE/bin"
if [[ "$STATUS" -eq 0 ]] && grep -q "WARN: autobump self-update failed; continuing" "$TMP/out"; then
    pass "a failed self-update only warns"
else
    fail "a failed self-update only warns (status $STATUS, $(cat "$TMP/out"))"
fi

new_case
INSTALLER_FAIL=1 run_function
if [[ "$STATUS" -ne 0 ]] && ! grep -q 'self-update' "$CALLS"; then
    pass "a failed install fails before any self-update"
else
    fail "a failed install fails before any self-update (status $STATUS, calls: $(cat "$CALLS"))"
fi

# --- wiring -------------------------------------------------------------------------------------
if grep -q '^install_autobump$' "$LINUX_INSTALLER"; then
    pass "the Linux installer calls install_autobump"
else
    fail "the Linux installer calls install_autobump"
fi

# Termux builds autobump from source so it resolves names through bionic; a self-update there would
# swap that build for a release binary that cannot, so it is never run, as with terra.
ANDROID_FUNCTION="$(sed -n '/^install_autobump() {$/,/^}$/p' "$ANDROID_INSTALLER")"
# Comment lines are dropped: the function's own comment says why it never self-updates.
if [[ -n "$ANDROID_FUNCTION" ]] && ! grep -v '^[[:space:]]*#' <<<"$ANDROID_FUNCTION" | grep -q 'self-update'; then
    pass "the Android installer builds autobump from source and never self-updates it"
else
    fail "the Android installer builds autobump from source and never self-updates it"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-autobump-install] all autobump install tests passed" >&2
fi
exit "$EXIT_CODE"
