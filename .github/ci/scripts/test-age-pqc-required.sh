#!/bin/bash
set -euo pipefail

# Checks that every device refuses classic age keys. age 1.4.0 refuses every key that is not
# post-quantum when AGE_PQC_REQUIRED is YES -- it encrypts to no classic recipient and decrypts no
# file encrypted to one -- and with the variable unset only warns. Each place that sets it is
# checked here but Windows' user variable, which test-age-pqc-required-windows.ps1 covers:
#
#   - ~/.zshenv on Linux and Android, sourced under zsh as in production: every shell exports YES,
#     its children inherit it, and a value the shell inherited stays, which is how a file written to
#     a classic key is still opened on purpose;
#   - every systemd user unit whose ExecStart runs a script that calls age, since no unit reads
#     ~/.zshenv. The units are found from their ExecStart lines and the scripts' sources, templates
#     they include and all, so a new unit or a new caller of age cannot be missed, and finding none
#     fails rather than passing a check that checked nothing.
#
# Then age itself, run with the value ~/.zshenv sets: a classic recipient refused, a file encrypted
# to one refused, a post-quantum round trip as the backups make it, a kept classic key beside the
# post-quantum one harming nothing, as the restores pass every kept key, and the documented way to
# open a classic file on purpose (ALLOW_ONLY_DECRYPT), which still refuses to encrypt to one. That
# needs age 1.4.0, the first to read the variable: an older age skips it on a workstation, and fails
# it on CI, where a skip would pass a job that checked nothing.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"
EXIT_CODE=0

pass() { echo "[test-age-pqc-required] PASS: $1" >&2; }
fail() {
    echo "[test-age-pqc-required] FAIL: $1" >&2
    EXIT_CODE=1
}
# expect <description> <expected> <actual>
expect() {
    if [[ "$3" == "$2" ]]; then
        pass "$1"
    else
        fail "$1 (expected '$2', got '$3')"
    fi
}

echo "[test-age-pqc-required] testing that every device refuses classic age keys..." >&2

for tool in chezmoi zsh; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "[test-age-pqc-required] FAIL: $tool is not on PATH" >&2
        exit 1
    fi
done
ZSH_BIN="$(command -v zsh)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home"

# --- ~/.zshenv, as chezmoi renders it for each platform that deploys it -------------------------

cat >"$TMP/chezmoi.yaml" <<EOF
sourceDir: "$REPO_ROOT"
data:
  deviceName: "testdevice"
EOF
# The block, from its heading to the next one, of the file chezmoi renders for the platform $1. The
# render goes to a file first, so that no reader stopping early can fail it with SIGPIPE.
render_block() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" \
        --override-data "{\"chezmoi\":{\"os\":\"$1\"}}" <"$REPO_ROOT/dot_zshenv.tmpl" >"$TMP/zshenv-$1"
    awk '/^###### age: Post-Quantum Keys Only/ { found = 1; print; next }
         found && /^###### / { found = 0; done = 1 }
         found && !done' "$TMP/zshenv-$1"
}

# shell_value <block> [VAR=value...]: what AGE_PQC_REQUIRED is in a zsh that sources the block,
# started with nothing of the developer's but the given variables, and in a bash it then starts.
shell_value() {
    local block="$1"
    shift
    env -i HOME="$TMP/home" PATH="$SYSTEM_PATH" "$@" "$ZSH_BIN" -f -c \
        'source "$1"; print -rn -- "${AGE_PQC_REQUIRED-unset} "; "$2" -c '\''printf %s "${AGE_PQC_REQUIRED-unset}"'\' \
        zsh "$block" "$BASH"
}

VALUE=""
for os in linux android; do
    render_block "$os" >"$TMP/block-$os.zsh"
    if ! grep -q 'AGE_PQC_REQUIRED' "$TMP/block-$os.zsh"; then
        fail "$os: no block headed 'age: Post-Quantum Keys Only' that sets AGE_PQC_REQUIRED in the render of dot_zshenv.tmpl"
        continue
    fi
    # given a shell that inherited no value / when it sources the block / then it and its children
    # run with YES
    expect "$os: a shell that inherited no AGE_PQC_REQUIRED exports YES, which its children inherit" \
        "YES YES" "$(shell_value "$TMP/block-$os.zsh")"
    expect "$os: an empty AGE_PQC_REQUIRED, which age takes for unset, becomes YES" \
        "YES YES" "$(shell_value "$TMP/block-$os.zsh" AGE_PQC_REQUIRED=)"
    expect "$os: a value the shell inherited stays, so a classic file can still be opened on purpose" \
        "ALLOW_ONLY_DECRYPT ALLOW_ONLY_DECRYPT" \
        "$(shell_value "$TMP/block-$os.zsh" AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT)"
    os_value="$(shell_value "$TMP/block-$os.zsh")"
    VALUE="${os_value%% *}"
done
[[ -n "$VALUE" ]] || VALUE=YES

# --- the systemd user units that run age ---------------------------------------------------------

# calls_age <file>: true when the file, or a template it includes, runs `age` with an option.
# Comment lines do not count; age-keygen, which reads no AGE_PQC_REQUIRED, does not either.
calls_age() {
    local file="$1" included
    awk '!/^[[:space:]]*#/ && /(^|[^[:alnum:]_.-])age[[:space:]]+-/ { found = 1 } END { exit !found }' "$file" &&
        return 0
    while IFS= read -r included; do
        [[ -f "$REPO_ROOT/.chezmoitemplates/$included" ]] || continue
        calls_age "$REPO_ROOT/.chezmoitemplates/$included" && return 0
    done < <(grep -oE '(template|includeTemplate) "[^"]+"' -- "$file" | sed -E 's/^[a-zA-Z]+ "(.*)"$/\1/')
    return 1
}

# given a script that calls age / when calls_age reads it / then it counts, and comments do not
check_dir="$TMP/calls-age"
mkdir -p "$check_dir"
printf '#!/bin/bash\ntar -cf - x | age -e -i "$key" -o out.age\n' >"$check_dir/caller"
printf '#!/bin/bash\n# age -d is described here, never run\nage-keygen -y "$key"\nstorage -x\n' >"$check_dir/bystander"
if calls_age "$check_dir/caller" && ! calls_age "$check_dir/bystander"; then
    pass "a script that runs age counts as calling it; a comment, age-keygen and a word ending in age do not"
else
    fail "calls_age misreads which scripts run age"
fi

units_found=0
for unit in "$REPO_ROOT"/dot_config/systemd/user/*.service "$REPO_ROOT"/dot_config/systemd/user/*.service.tmpl; do
    [[ -f "$unit" ]] || continue
    while IFS= read -r exec_start; do
        command_path="${exec_start#ExecStart=}"
        command_path="${command_path%% *}"
        # systemd's prefixes before the path (-, @, :, +, !) change how it runs, not what
        while [[ "$command_path" == [-@:+!]* ]]; do command_path="${command_path:1}"; done
        [[ "$command_path" == '%h/.local/bin/'* ]] || continue
        name="${command_path#%h/.local/bin/}"
        script=""
        for candidate in "$REPO_ROOT/dot_local/bin/executable_$name" "$REPO_ROOT/dot_local/bin/executable_$name.tmpl"; do
            [[ -f "$candidate" ]] && script="$candidate"
        done
        # A program the repository does not write (Ollama's server, npiperelay) runs no age of ours.
        [[ -n "$script" ]] || continue
        calls_age "$script" || continue
        units_found=$((units_found + 1))
        unit_name="$(basename "$unit")"
        if grep -qxF "Environment=AGE_PQC_REQUIRED=$VALUE" "$unit"; then
            pass "$unit_name, which runs $name, sets AGE_PQC_REQUIRED=$VALUE as every shell does"
        else
            fail "$unit_name runs $name, which calls age, but sets no Environment=AGE_PQC_REQUIRED=$VALUE: a unit reads no ~/.zshenv, so age would accept classic keys there"
        fi
    done < <(grep -E '^ExecStart=' -- "$unit")
done
if [[ "$units_found" -gt 0 ]]; then
    pass "found $units_found systemd units that run age"
else
    fail "no systemd unit runs a script that calls age, so this check found nothing to check"
fi

# --- age itself, with that value -----------------------------------------------------------------

skip_age() {
    if [[ -n "${CI:-}" ]]; then
        fail "$1"
    else
        echo "[test-age-pqc-required] SKIP: $1" >&2
    fi
}

# version_below <version> <floor>: true when the dotted version is older than the floor.
version_below() {
    local -a have want
    local i
    IFS=. read -r -a have <<<"$1"
    IFS=. read -r -a want <<<"$2"
    for i in 0 1 2; do
        if ((${have[i]:-0} != ${want[i]:-0})); then
            ((${have[i]:-0} < ${want[i]:-0}))
            return
        fi
    done
    return 1
}

age_version=""
if command -v age >/dev/null 2>&1 && [[ "$(age --version 2>/dev/null || true)" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]]; then
    age_version="${BASH_REMATCH[1]}"
fi
if ! command -v age >/dev/null 2>&1 || ! command -v age-keygen >/dev/null 2>&1; then
    skip_age "age's own behaviour: age or age-keygen is not on PATH"
elif [[ -n "$age_version" ]] && version_below "$age_version" 1.4.0; then
    skip_age "age's own behaviour: age $age_version reads no AGE_PQC_REQUIRED; 1.4.0 or later does"
else
    age-keygen -pq=false -o "$TMP/classic.key" 2>/dev/null
    age-keygen -pq=true -o "$TMP/pq.key" 2>/dev/null
    classic_recipient="$(age-keygen -y "$TMP/classic.key")"
    printf 'fixture-plaintext-placeholder\n' >"$TMP/plain"
    AGE_PQC_REQUIRED=ALLOW_INSECURE AGE_PQC_WARNINGS=SILENCE_I_KNOW_ITS_NOT_SAFE \
        age -e -r "$classic_recipient" -o "$TMP/classic.age" "$TMP/plain"

    # given the value every shell exports / when age encrypts to a classic recipient / then it
    # refuses
    if AGE_PQC_REQUIRED="$VALUE" age -e -r "$classic_recipient" -o "$TMP/refused.age" "$TMP/plain" 2>"$TMP/err"; then
        fail "AGE_PQC_REQUIRED=$VALUE: age encrypted to a classic recipient"
    elif grep -q 'refusing to encrypt to recipients that are not post-quantum' "$TMP/err"; then
        pass "AGE_PQC_REQUIRED=$VALUE: age refuses to encrypt to a classic recipient"
    else
        fail "AGE_PQC_REQUIRED=$VALUE: age failed to encrypt to a classic recipient, but not by refusing it: $(cat "$TMP/err")"
    fi

    # when age decrypts a file encrypted to a classic key, with that key / then it refuses
    if AGE_PQC_REQUIRED="$VALUE" age -d -i "$TMP/classic.key" -o "$TMP/out" "$TMP/classic.age" 2>"$TMP/err"; then
        fail "AGE_PQC_REQUIRED=$VALUE: age decrypted a file encrypted to a classic key"
    elif grep -q 'refusing to decrypt a file that is not encrypted to post-quantum recipients' "$TMP/err"; then
        pass "AGE_PQC_REQUIRED=$VALUE: age refuses to decrypt a file encrypted to a classic key"
    else
        fail "AGE_PQC_REQUIRED=$VALUE: age failed to decrypt a classic file, but not by refusing it: $(cat "$TMP/err")"
    fi

    # when a post-quantum key encrypts and decrypts, as the backups do (-e -i) / then the round
    # trip holds
    if AGE_PQC_REQUIRED="$VALUE" age -e -i "$TMP/pq.key" -o "$TMP/pq.age" "$TMP/plain" 2>"$TMP/err" &&
        AGE_PQC_REQUIRED="$VALUE" age -d -i "$TMP/pq.key" -o "$TMP/out" "$TMP/pq.age" 2>>"$TMP/err" &&
        cmp -s "$TMP/plain" "$TMP/out" && [[ ! -s "$TMP/err" ]]; then
        pass "AGE_PQC_REQUIRED=$VALUE: a post-quantum key encrypts and decrypts, with no warning"
    else
        fail "AGE_PQC_REQUIRED=$VALUE: the post-quantum round trip failed or warned: $(cat "$TMP/err")"
    fi

    # when a kept classic key is offered beside the post-quantum one, as the restores offer every
    # <key>.old-* / then the post-quantum file still opens
    rm -f "$TMP/out"
    if AGE_PQC_REQUIRED="$VALUE" age -d -i "$TMP/pq.key" -i "$TMP/classic.key" -o "$TMP/out" "$TMP/pq.age" 2>"$TMP/err" &&
        cmp -s "$TMP/plain" "$TMP/out"; then
        pass "AGE_PQC_REQUIRED=$VALUE: a classic key offered beside the post-quantum one keeps nothing from opening"
    else
        fail "AGE_PQC_REQUIRED=$VALUE: a classic key offered beside the post-quantum one broke the decryption: $(cat "$TMP/err")"
    fi

    # when ALLOW_ONLY_DECRYPT is set on purpose / then the classic file opens, and encrypting to a
    # classic recipient is still refused
    rm -f "$TMP/out"
    if AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT age -d -i "$TMP/classic.key" -o "$TMP/out" "$TMP/classic.age" 2>/dev/null &&
        cmp -s "$TMP/plain" "$TMP/out"; then
        pass "AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT opens a file encrypted to a classic key, with that key"
    else
        fail "AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT does not open a file encrypted to a classic key, as ~/.zshenv says it does"
    fi
    if AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT age -e -r "$classic_recipient" -o "$TMP/refused.age" "$TMP/plain" 2>/dev/null; then
        fail "AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT: age encrypted to a classic recipient"
    else
        pass "AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT still refuses to encrypt to a classic recipient"
    fi
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-age-pqc-required] all post-quantum age tests passed" >&2
fi
exit "$EXIT_CODE"
