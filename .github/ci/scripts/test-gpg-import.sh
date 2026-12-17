#!/bin/bash
set -euo pipefail

# Tests the GPG import, run_after_linux-002-import-gpg-keys.sh.tmpl, against a mock 1Password serving
# a device note of its own and a stub gpg that records what it is given. Each key reaches gpg as a
# file in a folder of its own, 600 in the 700 folder mktemp made, and its password on file descriptor
# 3, never on gpg's command line, which any local user can read in /proc/<pid>/cmdline: both arrive
# whole, a password holding a double quote, a dollar, a backtick, a single quote, a backslash and a
# command substitution included, and a key whose item holds no password with an empty one. Outside
# its here-documents the script holds no key and no password, and nowhere a title. The folder is gone
# when the script ends, when gpg fails too, and a ~/.gpg of the user's own is left alone, which the
# import once deleted. Nothing it prints holds a key or a password. A key that is empty, or whose key
# or password holds the line that ends its here-documents, is skipped with a warning, and a note with
# no key to import renders no script, which chezmoi never runs.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"
IMPORT="$REPO_ROOT/.chezmoiscripts/run_after_linux-002-import-gpg-keys.sh.tmpl"
EXIT_CODE=0
FAILURES=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "[test-gpg-import] testing the GPG import..." >&2

pass() { echo "[test-gpg-import] PASS: $1" >&2; }
fail() { echo "[test-gpg-import] FAIL: $1" >&2; EXIT_CODE=1; FAILURES=$((FAILURES + 1)); }

for tool in chezmoi jq; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "[test-gpg-import] FAIL: $tool is not on PATH" >&2
        exit 1
    fi
done

# --- A mock 1Password ---------------------------------------------------------------------------

# `op item get <name>` answers with $MOCK_ITEMS/<name>.json, and fails like op for any other name;
# `op read op://Private/<id>/private.key` answers with $MOCK_ITEMS/<id>.key as it is. POSIX sh,
# because chezmoi executes it directly.
cat >"$TMP/op" <<'EOF'
#!/bin/sh
while [ "${1:-}" = "--session" ]; do shift 2; done
case "$1 ${2:-}" in
    "item get") shift 2 ;;
    "read "*)
        shift
        for arg in "$@"; do
            case "$arg" in
                op://Private/*/private.key)
                    id="${arg#op://Private/}"
                    id="${id%/private.key}"
                    if [ -f "$MOCK_ITEMS/$id.key" ]; then
                        cat "$MOCK_ITEMS/$id.key"
                        exit 0
                    fi
                    ;;
            esac
        done
        echo "[ERROR] could not read secret" >&2
        exit 1
        ;;
    "account list") echo '[{"shorthand":"my","url":"https://my.1password.com","email":"test@example.com","user_uuid":"test-user-uuid","account_uuid":"test-account-uuid"}]'; exit 0 ;;
    "signin"*) echo "mock-session-token"; exit 0 ;;
    *) echo '{}'; exit 0 ;;
esac
name=""
while [ $# -gt 0 ]; do
    case "$1" in
        --format|--vault|--account) shift; [ $# -gt 0 ] && shift ;;
        *) [ -z "$name" ] && name="$1"; shift ;;
    esac
done
if [ ! -f "$MOCK_ITEMS/$name.json" ]; then
    echo "[ERROR] \"$name\" isn't an item in any vault" >&2
    exit 1
fi
cat "$MOCK_ITEMS/$name.json"
EOF
chmod +x "$TMP/op"

ITEMS="$TMP/items"
mkdir -p "$ITEMS"

# gpg_item <title> <id> <key> [<password>]: a GPG key's item, a Secure Note whose private.key
# attachment holds the key, and whose `password` field, left out when no password is given, unlocks
# it. Placeholders only: nothing here is shaped like a key.
gpg_item() {
    local fields='[{"id": "notesPlain", "label": "notesPlain"}]'
    if [[ $# -gt 3 ]]; then
        fields="$(jq -cn --arg p "$4" '[{id: "notesPlain", label: "notesPlain"}, {id: "password", label: "password", value: $p}]')"
    fi
    jq -n --arg t "$1" --arg i "$2" --argjson f "$fields" '{id: $i, title: $t, category: "SECURE_NOTE", fields: $f}' >"$ITEMS/$1.json"
    printf '%s' "$3" >"$ITEMS/$2.key"
}
# device_note <device> <notesPlain>
device_note() {
    jq -n --arg t "Device: $1" --arg n "$2" '{title: $t, fields: [{id: "notesPlain", label: "notesPlain", value: $n}]}' \
        >"$ITEMS/Device: $1.json"
}

# The password that would end, expand or run in a double-quoted bash string, as the import once
# pasted it into one, and the keys: the first in a code block with blank lines inside it, which
# the import trims, as it trims the backticks.
PASSWORD='fixture "pass" $HOME `id` it'"'"'s $(echo injected) \ end'
KEY_ONE=$'fixture-gpg-key-placeholder-one\nfixture-gpg-key-line-two'
KEY_TWO='fixture-gpg-key-placeholder-three'
gpg_item 'gpg:me@example.com' gpg-me $'```\n\n'"$KEY_ONE"$'\n\n```' "$PASSWORD"
gpg_item 'gpg:nopass@example.com' gpg-nopass "$KEY_TWO"
gpg_item 'gpg:key-end-line@example.com' gpg-key-end-line $'fixture-gpg-key-placeholder-four\nCHEZMOI_GPG_KEY_END\nfixture-gpg-key-line-five'
gpg_item 'gpg:password-end-line@example.com' gpg-password-end-line 'fixture-gpg-key-placeholder-six' 'CHEZMOI_GPG_KEY_END'
gpg_item 'gpg:empty@example.com' gpg-empty $'```\n\n```'
SKIPPED=('gpg:key-end-line@example.com' 'gpg:password-end-line@example.com' 'gpg:empty@example.com')
device_note gpg-keys $'gpg:me@example.com\ngpg:key-end-line@example.com\ngpg:nopass@example.com\ngpg:password-end-line@example.com\ngpg:empty@example.com'
device_note skipped-only $'gpg:key-end-line@example.com\ngpg:empty@example.com'
device_note no-gpg ''

# Every value that must never reach a command line or what anything prints: the password, and
# each line of each key, those of the skipped keys included.
SECRETS=("$PASSWORD" fixture-gpg-key-placeholder-one fixture-gpg-key-line-two fixture-gpg-key-placeholder-three
    fixture-gpg-key-placeholder-four fixture-gpg-key-line-five fixture-gpg-key-placeholder-six)

printf 'sourceDir: "%s"\nonePassword:\n  command: "%s"\ndata:\n  deviceName: "gpg-keys"\n' \
    "$REPO_ROOT" "$TMP/op" >"$TMP/chezmoi.yaml"

# render <device>: the import rendered for that device on Linux, its warnings in $TMP/render-err.
render() {
    MOCK_ITEMS="$ITEMS" chezmoi execute-template --config "$TMP/chezmoi.yaml" \
        --override-data '{"deviceName":"'"$1"'","chezmoi":{"os":"linux","kernel":{"osrelease":"6.6.87.2-microsoft-standard-WSL2","ostype":"Linux","version":"#1 SMP"}}}' \
        <"$IMPORT" 2>"$TMP/render-err"
}

# leaks <file>...: succeeds when any of the files holds a secret.
leaks() {
    local secret
    for secret in "${SECRETS[@]}"; do
        grep -qF -- "$secret" "$@" 2>/dev/null && return 0
    done
    return 1
}

# --- What renders -------------------------------------------------------------------------------

before=$FAILURES
# given the note with two keys to import and three to skip
# when
if ! render gpg-keys >"$TMP/import.sh"; then
    fail "the import does not render: $(cat "$TMP/render-err")"
    exit 1
fi
# then each skipped key is named in a warning, with the reason, and no secret is printed
for title in "${SKIPPED[@]}"; do
    grep -qF "[linux-gpg-keys] WARN: skipped \"$title\": " "$TMP/render-err" ||
        fail "no warning names the skipped key '$title': $(grep -F 'linux-gpg-keys' "$TMP/render-err" | tr '\n' ' ')"
done
if leaks "$TMP/render-err"; then
    fail "rendering the import prints a key or a password"
fi
# and outside its here-documents the script holds no key and no password: no command line can
awk '/<<'"'"'CHEZMOI_GPG_KEY_END'"'"'$/ { print; skip = 1; next } /^CHEZMOI_GPG_KEY_END$/ { skip = 0 } !skip' \
    "$TMP/import.sh" >"$TMP/import-code"
if leaks "$TMP/import-code"; then
    fail "the import holds a key or a password outside its here-documents: $(grep -nF -e fixture -e pass "$TMP/import-code" | tr '\n' ' ')"
fi
# and nowhere a title, which once named the file a key passed through
if grep -qF 'example.com' "$TMP/import.sh"; then
    fail "the import holds a title: $(grep -nF 'example.com' "$TMP/import.sh" | tr '\n' ' ')"
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the import warns about each key it skips, and holds no key or password outside its here-documents, and no title"
fi

before=$FAILURES
for device in skipped-only no-gpg; do
    # given a note whose GPG keys are all skipped, and one that lists none
    # when
    if ! render "$device" >"$TMP/import-$device.sh"; then
        fail "$device: the import does not render: $(cat "$TMP/render-err")"
        continue
    fi
    # then it renders nothing but whitespace, which chezmoi never runs
    if grep -q '[^[:space:]]' "$TMP/import-$device.sh"; then
        fail "$device: the import renders a script though it has no key to import"
    fi
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the import renders no script for a note with no key it can import"
fi

# --- What gpg is given --------------------------------------------------------------------------

# A gpg that records its arguments, one a line, what it reads on file descriptor 3, the key file it
# is given and its mode and folder, then exits $GPG_STATUS. It never prints a key.
mkdir -p "$TMP/bin"
cat >"$TMP/bin/gpg" <<EOF
#!$BASH
n=\$(( \$(cat "\$LOG/count" 2>/dev/null || echo 0) + 1 ))
echo "\$n" >"\$LOG/count"
printf '%s\n' "\$@" >"\$LOG/argv-\$n"
if ! cat <&3 >"\$LOG/passphrase-\$n" 2>/dev/null; then
    echo "no file descriptor 3" >"\$LOG/passphrase-\$n"
fi
key="" previous=""
for arg in "\$@"; do
    [[ "\$previous" == --import ]] && key="\$arg"
    previous="\$arg"
done
cp "\$key" "\$LOG/key-\$n"
stat -c %a "\$key" >"\$LOG/key-mode-\$n"
stat -c %a "\${key%/*}" >"\$LOG/folder-mode-\$n"
echo "\${key%/*}" >"\$LOG/folder-\$n"
echo "gpg: key 0000000000000000: secret key imported" >&2
exit "\${GPG_STATUS:-0}"
EOF
chmod +x "$TMP/bin/gpg"

# run_import <case> [<gpg's exit status>]: runs the rendered import under bash, with the stub gpg
# before the system's own directories, a home holding a ~/.gpg of the user's own, and a TMPDIR of
# its own; what it prints in $TMP/<case>/out and err, gpg's records in $TMP/<case>/log.
run_import() {
    local dir="$TMP/$1"
    mkdir -p "$dir/home/.gpg" "$dir/tmp" "$dir/log"
    printf 'mine\n' >"$dir/home/.gpg/keep"
    HOME="$dir/home" TMPDIR="$dir/tmp" LOG="$dir/log" GPG_STATUS="${2:-0}" PATH="$TMP/bin:$SYSTEM_PATH" \
        "$BASH" "$TMP/import.sh" >"$dir/out" 2>"$dir/err"
}

before=$FAILURES
# given the rendered import
# when
if ! run_import imported; then
    fail "the import fails: $(cat "$TMP/imported/err")"
fi
log="$TMP/imported/log"
# then gpg runs once for each key it can import
calls="$(cat "$log/count" 2>/dev/null || echo 0)"
[[ "$calls" == 2 ]] || fail "gpg runs $calls times, not once for each of the two keys"
# and is given the password on file descriptor 3 in batch mode, through the loopback pinentry, and
# never on its command line, nor any key
for n in 1 2; do
    [[ -f "$log/argv-$n" ]] || continue
    for flag in --batch --pinentry-mode loopback --passphrase-fd 3 --import; do
        grep -qxF -- "$flag" "$log/argv-$n" || fail "gpg's call $n lacks '$flag': $(paste -sd' ' "$log/argv-$n")"
    done
    if grep -qxF -- --passphrase "$log/argv-$n" || leaks "$log/argv-$n"; then
        fail "gpg's call $n is given a password or a key on its command line"
    fi
done
# and the first key arrives whole, trimmed of its code block, with its password, the second with
# an empty one
printf '%s\n' "$KEY_ONE" >"$TMP/want-key-1"
printf '%s\n' "$KEY_TWO" >"$TMP/want-key-2"
printf '%s\n' "$PASSWORD" >"$TMP/want-passphrase-1"
printf '\n' >"$TMP/want-passphrase-2"
for n in 1 2; do
    cmp -s "$TMP/want-key-$n" "$log/key-$n" 2>/dev/null || fail "gpg's call $n is not given its key whole"
    cmp -s "$TMP/want-passphrase-$n" "$log/passphrase-$n" 2>/dev/null ||
        fail "gpg's call $n does not read its password whole on file descriptor 3"
    # in a file only its owner can read, in a folder only its owner can enter, which mktemp made
    [[ "$(cat "$log/key-mode-$n" 2>/dev/null)" == 600 ]] || fail "gpg's call $n is given a key file at mode $(cat "$log/key-mode-$n" 2>/dev/null), not 600"
    [[ "$(cat "$log/folder-mode-$n" 2>/dev/null)" == 700 ]] || fail "gpg's call $n is given a key in a folder at mode $(cat "$log/folder-mode-$n" 2>/dev/null), not 700"
    [[ "$(cat "$log/folder-$n" 2>/dev/null)" == "$TMP/imported/tmp/"* ]] ||
        fail "gpg's call $n is given a key outside a folder of TMPDIR: $(cat "$log/folder-$n" 2>/dev/null)"
done
# and the folder is gone, the user's ~/.gpg is left alone, and nothing else is written in the home
[[ -z "$(find "$TMP/imported/tmp" -mindepth 1)" ]] || fail "the import leaves '$(find "$TMP/imported/tmp" -mindepth 1 | tr '\n' ' ')' behind"
[[ "$(find "$TMP/imported/home" -mindepth 1 -printf '%P\n' | sort | paste -sd'|' -)" == '.gpg|.gpg/keep' ]] ||
    fail "the import changes the home: $(find "$TMP/imported/home" -mindepth 1 -printf '%P ')"
# and nothing it prints holds a key or a password
if leaks "$TMP/imported/out" "$TMP/imported/err"; then
    fail "the import prints a key or a password"
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "gpg is given each key whole in a 600 file of a 700 folder, and its password on file descriptor 3, never on a command line, the folder is gone afterwards, ~/.gpg is left alone, and nothing printed holds a secret"
fi

before=$FAILURES
# given a gpg that fails
# when
if run_import failed 2; then
    fail "the import succeeds though gpg fails"
fi
# then the import stops at the first key, and the folder is gone all the same
[[ "$(cat "$TMP/failed/log/count" 2>/dev/null || echo 0)" == 1 ]] || fail "the import goes on after gpg fails"
[[ -z "$(find "$TMP/failed/tmp" -mindepth 1)" ]] || fail "a failed import leaves '$(find "$TMP/failed/tmp" -mindepth 1 | tr '\n' ' ')' behind"
[[ -f "$TMP/failed/home/.gpg/keep" ]] || fail "a failed import deletes ~/.gpg"
if leaks "$TMP/failed/out" "$TMP/failed/err"; then
    fail "a failed import prints a key or a password"
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "a gpg that fails fails the import, which leaves no key behind and prints none"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-gpg-import] all GPG import tests passed" >&2
fi
exit $EXIT_CODE
