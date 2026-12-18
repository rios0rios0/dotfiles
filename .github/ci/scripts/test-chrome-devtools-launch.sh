#!/bin/bash
set -euo pipefail

# Guards ~/.local/bin/chrome-devtools-mcp-launch, which starts the Chrome DevTools MCP server and
# adds --headless only when the session has no display: a headed Chrome cannot start without one
# (tmux, SSH, the tailnet), while a desktop session should show the browser. Everything else the
# configs pass -- the pin and every other flag -- must reach the server untouched, and the launcher
# must write nothing to stdout, which is the server's protocol channel.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
LAUNCHER="$REPO_ROOT/dot_local/bin/executable_chrome-devtools-mcp-launch"
EXIT_CODE=0

# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"

echo "[test-chrome-devtools-launch] testing the Chrome DevTools MCP launcher..." >&2

pass() { echo "[test-chrome-devtools-launch] PASS: $1" >&2; }
fail() { echo "[test-chrome-devtools-launch] FAIL: $1" >&2; EXIT_CODE=1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# A stand-in for the server: it writes each argument it receives on a line of its own to
# $ARGS_FILE, so a test reads exactly what the launcher passed on, an argument with a space
# included. Its shebang is the running bash, since `env -i` drops Termux's preload.
SERVER="$TMP/server"
printf '#!%s\nprintf "%%s\\n" "$@" > "$ARGS_FILE"\n' "$BASH" > "$SERVER"
chmod +x "$SERVER"

CASE=0

# launch <VAR=value...> -- <args...>: runs the launcher through `sh` under `env -i`, with the
# system PATH, ARGS_FILE and only the given variables, and keeps what it wrote to stdout in
# $STDOUT_FILE. Both files are fresh per case, so no case reads another's; it runs in the
# current shell (never in `$(...)`), so the caller sees the names it chose.
launch() {
    local vars=()
    while [[ "$1" != "--" ]]; do
        vars+=("$1")
        shift
    done
    shift
    CASE=$((CASE + 1))
    ARGS_FILE="$TMP/args.$CASE"
    STDOUT_FILE="$TMP/stdout.$CASE"
    env -i PATH="$SYSTEM_PATH" ARGS_FILE="$ARGS_FILE" "${vars[@]}" sh "$LAUNCHER" "$@" > "$STDOUT_FILE"
}

# expect_args <description> <expected...>: whether the last case's server got exactly <expected>.
expect_args() {
    local description="$1"
    shift
    local got want
    got="$(cat "$ARGS_FILE" 2>/dev/null || echo '<the server never ran>')"
    want="$(printf '%s\n' "$@")"
    if [[ "$got" == "$want" ]]; then
        pass "$description"
    else
        fail "$description: the server got [$(tr '\n' ' ' <<<"$got")], expected [$(tr '\n' ' ' <<<"$want")]"
    fi
}

# given a desktop session with an X11 display
# when the launcher starts the server
# then the command reaches it unchanged, with no --headless, and nothing is written to stdout
launch DISPLAY=:0 -- "$SERVER" -y "chrome-devtools-mcp@1.0.0" --isolated "a b"
out="$(cat "$STDOUT_FILE")"
expect_args "a session with DISPLAY gets a visible browser" -y "chrome-devtools-mcp@1.0.0" --isolated "a b"
[[ -z "$out" ]] && pass "the launcher writes nothing to stdout" || fail "the launcher wrote to stdout: $out"

# given a desktop session with a Wayland display only
# when the launcher starts the server
# then it is not headless either
launch WAYLAND_DISPLAY=wayland-0 -- "$SERVER" --isolated
expect_args "a session with WAYLAND_DISPLAY only gets a visible browser" --isolated

# given a session with no display, as tmux, SSH and the tailnet are
# when the launcher starts the server
# then --headless is added after the configured arguments, which stay as they were
launch -- "$SERVER" -y "chrome-devtools-mcp@1.0.0" --isolated "a b"
expect_args "a session without a display gets --headless" -y "chrome-devtools-mcp@1.0.0" --isolated "a b" --headless

# given a session whose DISPLAY is set but empty
# when the launcher starts the server
# then it counts as no display, since a headed Chrome would fail the same way
launch DISPLAY= -- "$SERVER" --isolated
expect_args "an empty DISPLAY counts as no display" --isolated --headless

# given no command at all
# when the launcher runs
# then it refuses with a usage status, without writing to stdout
status=0
launch DISPLAY=:0 -- 2> /dev/null || status=$?
out="$(cat "$STDOUT_FILE")"
if [[ "$status" -eq 64 && -z "$out" ]]; then
    pass "no command is refused with status 64"
else
    fail "no command: status $status, stdout [$out]"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-chrome-devtools-launch] all launcher tests passed" >&2
fi
exit $EXIT_CODE
