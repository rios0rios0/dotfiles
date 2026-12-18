#!/bin/bash
set -euo pipefail

# Tests the 1Password SSH agent's config, AppData/Local/1Password/config/ssh/agent.toml.tmpl, which
# Windows renders from the device note's `ssh:` lines into
# %LOCALAPPDATA%\1Password\config\ssh\agent.toml, against the mock 1Password's agent-keys and
# agent-none devices. The agent offers the keys the file lists alone, in its order, reads a file
# that exists as the whole list, even an empty one, and stops on one it cannot parse (see "The
# 1Password Agent Offers the Device's Keys Alone (Windows)" in AGENTS.md), so:
#
# - the agent-keys device's note lists two SSH Key items, the first of them twice, among a PEM line,
#   a Secure Note and an SSH Key item without an ID under `ssh:`, and a GPG line: the file is the
#   header and the two keys, by their items' IDs, in the note's order, each once, byte for byte;
# - every line of it is a comment, a blank line, `[[ssh-keys]]` or `item = "<ID>"`, and each table
#   holds one item and nothing else, no vault or account, so the file is TOML the agent can read;
# - each key offered is named, and each item the agent could not offer named with a warning;
# - a checkout under Git for Windows' core.autocrlf renders the same file with CRLF line endings,
#   which TOML reads as newlines, and no CR anywhere else;
# - the agent-none device's note lists no SSH Key item the agent could offer: the template renders
#   nothing, not even a newline, with a warning, so chezmoi writes no file;
# - a real apply of that one target in a sandbox home, scripts excluded, writes the agent-keys file
#   byte for byte, and deletes it once the note lists no key, which leaves the agent's default.
#
# `make test ONLY=chezmoiignore` checks that the file goes to Windows alone, and
# `make test ONLY=item-names` that both title shapes render the same bytes.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MOCK_OP="$REPO_ROOT/.github/ci/fixtures/mock-op.sh"
TEMPLATE="$REPO_ROOT/AppData/Local/1Password/config/ssh/agent.toml.tmpl"
TARGET="AppData/Local/1Password/config/ssh/agent.toml"
EXIT_CODE=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "[test-ssh-agent-config] testing the 1Password SSH agent's config Windows renders..." >&2

pass() { echo "[test-ssh-agent-config] PASS: $1" >&2; }
fail() { echo "[test-ssh-agent-config] FAIL: $1" >&2; EXIT_CODE=1; }

if ! command -v chezmoi >/dev/null 2>&1; then
    echo "[test-ssh-agent-config] FAIL: chezmoi is not on PATH" >&2
    exit 1
fi

# A config of its own, naming this checkout as the source and the mock 1Password.
cat >"$TMP/chezmoi.yaml" <<EOF
sourceDir: "$REPO_ROOT"
onePassword:
  command: "$MOCK_OP"
data:
  deviceName: "testdevice"
EOF

# windows <device>: chezmoi's data for a Windows device of that name.
windows() { printf '{"deviceName":"%s","chezmoi":{"os":"windows"}}' "$1"; }

# render <device>: the file the device's note gives, in $TMP/<device>.toml, and what chezmoi said
# while rendering it, in $TMP/<device>.err.
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "$(windows "$1")" \
        <"$TEMPLATE" >"$TMP/$1.toml" 2>"$TMP/$1.err"
}

# said <device> <text>: how many lines chezmoi said while rendering the device's file hold the text.
said() { grep -cF -- "[ssh-agent-config] $2" "$TMP/$1.err" || true; }

# The agent-keys device's file: the header, then its two SSH Key items by ID, in the note's order.
EXPECTED="$TMP/expected.toml"
cat >"$EXPECTED" <<'EOF'
# The 1Password SSH agent's own config: the agent offers these keys alone, in this order. chezmoi
# writes it on every apply from the ssh: lines of this device's note in 1Password, each key by its
# item's ID, so change the note rather than this file. Should SSH or commit signing stop finding a
# key, delete this file: the agent then offers every key of its default vaults again, until the
# next apply writes the file back.

[[ssh-keys]]
item = "fixturedesktopmine00000001"

[[ssh-keys]]
item = "fixturedesktopacme00000002"
EOF

# --- A note that lists keys -----------------------------------------------------------------------

# given the agent-keys device's note: `ssh:desktop@mine`, a PEM line, a Secure Note and an SSH Key
# item without an ID under `ssh:`, a GPG line, `ssh:desktop@acme`, and `ssh:desktop@mine` again
# when
if ! render agent-keys; then
    fail "the template does not render for agent-keys: $(grep -v '^\[mock-op\]' "$TMP/agent-keys.err" | tail -n 1)"
else
    # then the file is the header and the two keys, by ID, in the note's order, each once
    if cmp -s "$EXPECTED" "$TMP/agent-keys.toml"; then
        pass "the file lists the note's two SSH keys by ID, in its order, each once, byte for byte"
    else
        fail "the file is not the expected one: $(diff "$EXPECTED" "$TMP/agent-keys.toml" | grep '^[<>]' | head -n 4 | tr '\n' ' ')"
    fi

    # and every line is a comment, a blank line, a table or the item it names, one per table
    stray="$(grep -cvE '^(#( .*)?|\[\[ssh-keys\]\]|item = "[A-Za-z0-9_-]+")?$' "$TMP/agent-keys.toml" ||
        true)"
    tables="$(grep -vE '^(#.*)?$' "$TMP/agent-keys.toml" | paste -d'|' - - |
        grep -cxE '\[\[ssh-keys\]\]\|item = "[A-Za-z0-9_-]+"' || true)"
    entries="$(grep -cvE '^(#.*)?$' "$TMP/agent-keys.toml" || true)"
    if [[ "$stray" == "0" ]] && [[ "$tables" == "2" ]] && [[ "$entries" == "4" ]]; then
        pass "every line is a comment, a blank line, [[ssh-keys]] or its one item, so the agent can read it"
    else
        fail "the file holds $stray lines of no known shape and $tables tables of one item each in $entries lines"
    fi

    # and each key offered, and each item left out, is named once
    if [[ "$(said agent-keys 'the agent offers "ssh:desktop@mine"')" == "1" ]] &&
        [[ "$(said agent-keys 'the agent offers "ssh:desktop@acme"')" == "1" ]] &&
        [[ "$(said agent-keys 'WARN: left out "ssh:desktop@notes": its item is not an SSH Key item')" == "1" ]] &&
        [[ "$(said agent-keys 'WARN: left out "ssh:desktop@no-id": its item has no ID')" == "1" ]] &&
        [[ "$(said agent-keys 'WARN: the note lists no SSH key')" == "0" ]]; then
        pass "each key offered is named once, and each item the agent could not offer with a warning"
    else
        fail "the render did not name what it offered and left out: $(grep -F '[ssh-agent-config]' "$TMP/agent-keys.err" | tr '\n' ' ')"
    fi
fi

# --- A Windows checkout ---------------------------------------------------------------------------

# given the template as a Windows checkout under core.autocrlf holds it, every line ending in CRLF
awk '{ printf "%s\r\n", $0 }' "$TEMPLATE" >"$TMP/agent.toml.crlf.tmpl"
# when
if ! chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "$(windows agent-keys)" \
    <"$TMP/agent.toml.crlf.tmpl" >"$TMP/crlf.toml" 2>"$TMP/crlf.err"; then
    fail "the template does not render from a CRLF checkout: $(grep -v '^\[mock-op\]' "$TMP/crlf.err" | tail -n 1)"
else
    # then every line ends in CRLF, which TOML reads as a newline, no CR stands anywhere else, and
    # without them the file is the same
    lines="$(grep -c '' "$TMP/crlf.toml" || true)"
    crlf="$(grep -c $'\r$' "$TMP/crlf.toml" || true)"
    cr="$(tr -cd '\r' <"$TMP/crlf.toml" | wc -c | tr -d ' ')"
    if [[ "$lines" -gt 0 ]] && [[ "$crlf" == "$lines" ]] && [[ "$cr" == "$lines" ]] &&
        tr -d '\r' <"$TMP/crlf.toml" | cmp -s "$EXPECTED" -; then
        pass "a CRLF checkout renders the same file with CRLF line endings, and no CR elsewhere"
    else
        fail "a CRLF checkout rendered $lines lines, $crlf ending in CRLF, with $cr CRs"
    fi
fi

# --- A note that lists no key the agent can offer -------------------------------------------------

# given the agent-none device's note: a PEM line, a Secure Note under `ssh:` and a GPG line
# when
if ! render agent-none; then
    fail "the template does not render for agent-none: $(grep -v '^\[mock-op\]' "$TMP/agent-none.err" | tail -n 1)"
# then nothing, not even a newline, which chezmoi reads as no file, and a warning that says so
elif [[ ! -s "$TMP/agent-none.toml" ]] &&
    [[ "$(said agent-none 'WARN: the note lists no SSH key the agent can offer, so no agent.toml is written')" == "1" ]] &&
    [[ "$(said agent-none 'WARN: left out "ssh:desktop@notes"')" == "1" ]]; then
    pass "a note with no SSH key the agent can offer renders nothing, with a warning"
else
    fail "a note with no SSH key rendered $(wc -c <"$TMP/agent-none.toml") bytes and said: $(grep -F '[ssh-agent-config]' "$TMP/agent-none.err" | tr '\n' ' ')"
fi

# --- chezmoi's apply, in a sandbox home -----------------------------------------------------------

# apply <device>: chezmoi's apply of the agent's config alone, scripts excluded, into a sandbox home
# with a state file of its own. An apply of one target creates no folder above it, which a whole
# apply does from the source tree, so the home holds the folder.
home="$TMP/home"
mkdir -p "$home/$(dirname "$TARGET")"
apply() {
    chezmoi --config "$TMP/chezmoi.yaml" --destination "$home" \
        --persistent-state "$TMP/state.boltdb" --override-data "$(windows "$1")" --no-tty \
        apply --force --exclude scripts "$home/$TARGET" \
        >"$TMP/apply.out" 2>"$TMP/apply.err"
}

# given a home without the file
# when the agent-keys device applies
if ! apply agent-keys; then
    fail "the apply for agent-keys failed: $(grep -v -e '^\[mock-op\]' -e 'warning:' "$TMP/apply.err" | tail -n 1)"
# then the file is written, byte for byte
elif cmp -s "$EXPECTED" "$home/$TARGET"; then
    pass "an apply writes the file, byte for byte"
else
    fail "an apply did not write the expected file"
fi

# given that file
# when the device's note no longer lists a key the agent can offer
if ! apply agent-none; then
    fail "the apply for agent-none failed: $(grep -v -e '^\[mock-op\]' -e 'warning:' "$TMP/apply.err" | tail -n 1)"
# then the apply deletes it, so the agent offers its default keys again
elif [[ ! -e "$home/$TARGET" ]]; then
    pass "an apply deletes the file once the note lists no key the agent can offer"
else
    fail "an apply left the file behind for a note that lists no key the agent can offer"
fi

exit "$EXIT_CODE"
