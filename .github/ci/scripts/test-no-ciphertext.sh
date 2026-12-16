#!/bin/bash
set -euo pipefail

# Guards "No Ciphertext in the Repository" (see CLAUDE.md). The repository is public, and whatever it
# commits encrypted stays fetchable from its history after its key is retired, so the only safe amount
# of ciphertext in it is none: a secret is a 1Password field that a template reads when it renders,
# never `chezmoi add --encrypt`. Fails when a tracked path carries chezmoi's `encrypted_` attribute or
# age's `.age` suffix, when a tracked file starts with age's binary header or holds its armored form
# anywhere (a template could hand that to chezmoi's `decrypt`), and when .chezmoidata/age-keys.yaml
# names a recipient that is not post-quantum (`age1pq1`). Each check first runs against scratch
# repositories that break it, and one that breaks none, so a check gone blind fails here instead of
# passing everything.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
EXIT_CODE=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass() { echo "[test-no-ciphertext] PASS: $1" >&2; }
fail() {
    echo "[test-no-ciphertext] FAIL: $1" >&2
    EXIT_CODE=1
}

# age's binary format opens with this line. Its armored form is the same bytes in base64 between
# PEM-style lines, built here from their parts so that this file never holds one whole and cannot trip
# its own check.
BINARY_HEADER='age-encryption.org/v1'
printf -v DASHES -- '-%.0s' 1 2 3 4 5
ARMOR_BEGIN="${DASHES}BEGIN AGE ENCRYPTED FILE${DASHES}"
ARMOR_END="${DASHES}END AGE ENCRYPTED FILE${DASHES}"
# A classic recipient is `age1` and 58 bech32 characters. The charset has no `1`, so no classic
# recipient can start with `age1pq1`.
BECH32='qpzry9x8gf2tvdw0s3jn54khce6mua7l'
CLASSIC_RE="(^|[^[:alnum:]])(age1[$BECH32]{58})([^[:alnum:]]|$)"

# Each check prints what it finds, one per line, and nothing when the repository is clean. A git
# command that fails prints an `ERROR:` line instead, so a check that cannot run never passes for one
# that found nothing; git grep's 1 only means no file matched.

# encrypted_paths <repo>: the tracked paths named as ciphertext. chezmoi reads `encrypted_` as an
# attribute first in a name or right after `create_` or `modify_`, and `chezmoi add --encrypt` writes
# it whatever the encryption (`.age` for age, `.asc` for gpg); `.age` is age's own suffix.
encrypted_paths() {
    local rc=0
    git -C "$1" ls-files -z >"$TMP/out" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
        printf 'ERROR: git ls-files failed in %s (%s)\n' "$1" "$rc"
        return
    fi
    tr '\0' '\n' <"$TMP/out" | grep -E '(^|/)((create|modify)_)?encrypted_[^/]*$|\.age$' || true
}

# binary_ciphertext <repo>: the tracked files whose first line is age's header. git grep lists the
# files holding it as a whole line, binary ones included, and the shell reads each one's first line.
binary_ciphertext() {
    local repo="$1" path first rc=0
    git -C "$repo" grep -z -l -a -E -e "^${BINARY_HEADER//./\\.}\$" >"$TMP/out" || rc=$?
    if [[ "$rc" -gt 1 ]]; then
        printf 'ERROR: git grep failed in %s (%s)\n' "$repo" "$rc"
        return
    fi
    while IFS= read -r -d '' path; do
        first=""
        IFS= read -r first <"$repo/$path" || true
        if [[ "$first" == "$BINARY_HEADER" ]]; then
            printf '%s\n' "$path"
        fi
    done <"$TMP/out"
}

# armored_ciphertext <repo>: the tracked files holding age's armored form anywhere.
armored_ciphertext() {
    local rc=0
    git -C "$1" grep -z -l -a -F -e "$ARMOR_BEGIN" >"$TMP/out" || rc=$?
    if [[ "$rc" -gt 1 ]]; then
        printf 'ERROR: git grep failed in %s (%s)\n' "$1" "$rc"
        return
    fi
    tr '\0' '\n' <"$TMP/out"
}

# weak_recipients <file>: every recipient in the key list that is not post-quantum: a `recipient:`
# value that does not start with `age1pq1`, or a classic recipient on any other line. A list naming
# no recipient at all is reported too, so that a change of format cannot turn this into a check that
# finds nothing.
weak_recipients() {
    local file="$1" line value found=0
    if [[ ! -f "$file" ]]; then
        printf 'no file at %s\n' "$file"
        return
    fi
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*recipient:(.*)$ ]]; then
            found=$((found + 1))
            value="${BASH_REMATCH[1]%%#*}"
            value="${value//[\"\'[:space:]]/}"
            if [[ "$value" != age1pq1* ]]; then
                printf 'recipient %s\n' "${value:-(empty)}"
            fi
        elif [[ "$line" =~ $CLASSIC_RE ]]; then
            printf 'classic recipient %s\n' "${BASH_REMATCH[2]}"
        fi
    done <"$file"
    if [[ "$found" -eq 0 ]]; then
        printf 'no recipient in %s\n' "$file"
    fi
}

# new_repo <name>: an empty scratch repository at $REPO, cut off from the developer's git config.
new_repo() {
    REPO="$TMP/$1"
    mkdir -p "$REPO"
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$REPO" -c init.defaultBranch=main init -q
}

# track: stages everything in $REPO, which is all the checks need: they read the index and the files
# it tracks.
track() {
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$REPO" add -A
}

# report <found> <pass> <fail> <advice>: a check against this repository.
report() {
    if [[ -z "$1" ]]; then
        pass "$2"
    elif [[ "$1" == ERROR:* ]]; then
        fail "${1#ERROR: }"
    else
        fail "$3: ${1//$'\n'/, }; $4"
    fi
}

# expect <what> <expected> <actual>
expect() {
    if [[ "$3" == "$2" ]]; then
        pass "$1"
    else
        fail "$1: expected [${2//$'\n'/, }], found [${3//$'\n'/, }]"
    fi
}

echo "[test-no-ciphertext] checking that the repository holds no ciphertext..." >&2

# given a repository that names age in its paths and prose, and holds no ciphertext
new_repo clean
mkdir -p "$REPO/.chezmoidata" "$REPO/scripts" "$REPO/dot_aws"
printf "keys:\n  backup:\n    recipient: 'age1pq1fixture-recipient-placeholder'\n" >"$REPO/.chezmoidata/age-keys.yaml"
printf 'An age file starts with %s, then its stanzas.\n' "$BINARY_HEADER" >"$REPO/notes.md"
: >"$REPO/scripts/lib-age-keys.sh"
: >"$REPO/dot_aws/private_credentials.tmpl"
: >"$REPO/private_encrypted_notes.txt"
track
# when / then: no check finds anything
expect "no path is taken for ciphertext by its name alone" "" "$(encrypted_paths "$REPO")"
expect "the header quoted in prose is not taken for ciphertext" "" "$(binary_ciphertext "$REPO")"
expect "no armored ciphertext is found where there is none" "" "$(armored_ciphertext "$REPO")"
expect "a post-quantum recipient passes" "" "$(weak_recipients "$REPO/.chezmoidata/age-keys.yaml")"

# given a source with every name chezmoi or age gives ciphertext
new_repo names
mkdir -p "$REPO/dot_aws"
: >"$REPO/dot_aws/encrypted_credentials.age"
: >"$REPO/encrypted_private_dot_npmrc.asc"
: >"$REPO/modify_encrypted_dot_netrc"
: >"$REPO/backup.tar.age"
track
# when / then: each is found
expect "chezmoi's encrypted files and age's .age files are found by name" \
    $'backup.tar.age\ndot_aws/encrypted_credentials.age\nencrypted_private_dot_npmrc.asc\nmodify_encrypted_dot_netrc' \
    "$(encrypted_paths "$REPO")"

# given age's binary format under a name that does not say so, and the header on a later line
new_repo binary
printf '%s\n-> X25519 fixture-stanza-placeholder\n--- fixture-mac-placeholder\n\000\001\002\n' \
    "$BINARY_HEADER" >"$REPO/settings.dat"
printf 'notes\n%s\n' "$BINARY_HEADER" >"$REPO/format.md"
track
# when / then: only the file that starts with it is found
expect "a file that starts with age's header is found, binary content and all" "settings.dat" \
    "$(binary_ciphertext "$REPO")"

# given a template that hands chezmoi's decrypt an armored age file
new_repo armored
printf '{{ decrypt "%s\nfixture-base64-placeholder\n%s" }}\n' "$ARMOR_BEGIN" "$ARMOR_END" >"$REPO/dot_token.tmpl"
track
# when / then
expect "armored ciphertext inside a file is found" "dot_token.tmpl" "$(armored_ciphertext "$REPO")"

# given key lists that name a classic recipient, under `recipient:` or elsewhere, or none at all
printf -v QS 'q%.0s' {1..58}
mkdir -p "$TMP/keys"
printf "keys:\n  backup:\n    recipient: 'age1%s'\n" "$QS" >"$TMP/keys/classic.yaml"
printf "keys:\n  backup:\n    recipient: 'age1pq1fixture-recipient-placeholder'\n    previous: age1%s\n" "$QS" \
    >"$TMP/keys/elsewhere.yaml"
printf 'keys: {}\n' >"$TMP/keys/none.yaml"
# when / then: each is reported
expect "a classic recipient is reported" "recipient age1$QS" "$(weak_recipients "$TMP/keys/classic.yaml")"
expect "a classic recipient outside \`recipient:\` is reported" "classic recipient age1$QS" \
    "$(weak_recipients "$TMP/keys/elsewhere.yaml")"
expect "a key list naming no recipient is reported" "no recipient in $TMP/keys/none.yaml" \
    "$(weak_recipients "$TMP/keys/none.yaml")"

# given this repository
if ! git -C "$REPO_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    fail "$REPO_ROOT is no git checkout, so nothing says which files it tracks"
else
    # when / then: none of the checks finds anything
    advice="a secret is a 1Password field that a template reads (see \"No Ciphertext in the Repository\" in CLAUDE.md); once pushed, treat what it held as published and rotate it"
    report "$(encrypted_paths "$REPO_ROOT")" "no tracked path is named as ciphertext" \
        "tracked paths named as ciphertext" "$advice"
    report "$(binary_ciphertext "$REPO_ROOT")" "no tracked file starts with age's header" \
        "tracked files that start with age's header" "$advice"
    report "$(armored_ciphertext "$REPO_ROOT")" "no tracked file holds armored age ciphertext" \
        "tracked files holding armored age ciphertext" "$advice"
    report "$(weak_recipients "$REPO_ROOT/.chezmoidata/age-keys.yaml")" \
        "every recipient in .chezmoidata/age-keys.yaml is post-quantum" ".chezmoidata/age-keys.yaml" \
        "every key there is post-quantum (age1pq1), see \"Age Keys\" in CLAUDE.md"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-no-ciphertext] all no-ciphertext tests passed" >&2
fi

exit $EXIT_CODE
