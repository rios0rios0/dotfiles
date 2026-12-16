#!/bin/bash
set -euo pipefail

# Tests run_before_linux-005-export-private-key.sh.tmpl: the age keys it puts in place before every
# apply. The template is rendered with throwaway identities in place of the real public keys,
# `op.exe` is a stub that serves those identities, and /proc/version is swapped for a file the cases
# write, so nothing here reaches 1Password and the WSL-only backup keys are testable anywhere.
# Covers the silent pass while every key matches, the first fetch, a wrong key refused, a failed
# read or sign-in only warning, the backup keys staying off bare metal, ~/.ssh never being emptied,
# no chezmoi key (the repository holds no ciphertext, and .chezmoiremove deletes that key), and the
# aisync key: fetched when missing, another key in its file renamed and kept rather than overwritten
# (and left alone when 1Password fails), recognised without age-keygen's comment, and only warning
# when it cannot be fetched. A rotated backup key is kept the same way, since the archives written
# before are encrypted to it.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TEMPLATE="$REPO_ROOT/.chezmoiscripts/run_before_linux-005-export-private-key.sh.tmpl"
EXIT_CODE=0

pass() { echo "[test-export-keys] PASS: $1" >&2; }
fail() { echo "[test-export-keys] FAIL: $1" >&2; EXIT_CODE=1; }

echo "[test-export-keys] testing the age key export..." >&2

for tool in age-keygen chezmoi; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "[test-export-keys] SKIP: needs $tool" >&2
        exit 0
    fi
done

# Every case runs with post-quantum keys and again with classic ones (lib-age-keys.sh).
# shellcheck source=.github/ci/scripts/lib-age-keys.sh
source "$REPO_ROOT/.github/ci/scripts/lib-age-keys.sh"
age_each_kind test-export-keys

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Identities standing in for the two backup keys, aisync's and some other key, and the references
# the stub serves them under.
age_keygen "$TMP/backup.id"
age_keygen "$TMP/secretsbackup.id"
age_keygen "$TMP/other.id"
age_keygen "$TMP/aisync.id"
BACKUP_REF="op://Private/test-backup/private key"
SECRETSBACKUP_REF="op://Private/test-secretsbackup/private key"
AISYNC_REF="op://Private/test-aisync/private key"
override="$(jq -nc --arg b "$(age-keygen -y "$TMP/backup.id")" \
    --arg s "$(age-keygen -y "$TMP/secretsbackup.id")" --arg a "$(age-keygen -y "$TMP/aisync.id")" \
    --arg br "$BACKUP_REF" --arg sr "$SECRETSBACKUP_REF" --arg ar "$AISYNC_REF" \
    '{ageKeys: {omnirouteBackup: {recipient: $b, privateKey: $br},
      secretsBackup: {recipient: $s, privateKey: $sr}, aisync: {recipient: $a, privateKey: $ar}}}')"
printf 'sourceDir: "%s"\n' "$REPO_ROOT" >"$TMP/chezmoi.yaml"
chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "$override" <"$TEMPLATE" |
    sed "s|/proc/version|$TMP/proc-version|" >"$TMP/export.sh"
bash -n "$TMP/export.sh" || fail "the rendered script is not valid bash"

# op.exe stub: logs each call; `signin` fails with $OP_SIGNIN_FAIL; `read` prints the identity file
# its reference maps to ($OP_SERVE_<KIND> overrides it), or fails for the reference in $OP_READ_FAIL.
mkdir -p "$TMP/bin"
cat >"$TMP/bin/op.exe" <<'STUB'
#!/bin/bash
echo "$*" >>"$OP_LOG"
case "$1" in
    signin) exit "${OP_SIGNIN_FAIL:-0}" ;;
    read)
        ref=""
        for arg in "$@"; do
            case "$arg" in op://*) ref="$arg" ;; esac
        done
        [[ "$ref" == "${OP_READ_FAIL:-none}" ]] && exit 1
        case "$ref" in
            *test-backup*) cat "${OP_SERVE_BACKUP:-$BACKUP_ID}" ;;
            *test-secretsbackup*) cat "${OP_SERVE_SECRETSBACKUP:-$SECRETSBACKUP_ID}" ;;
            *test-aisync*) cat "${OP_SERVE_AISYNC:-$AISYNC_ID}" ;;
            *) exit 1 ;;
        esac
        ;;
esac
STUB
chmod +x "$TMP/bin/op.exe"
export OP_LOG="$TMP/op.log" BACKUP_ID="$TMP/backup.id" SECRETSBACKUP_ID="$TMP/secretsbackup.id" AISYNC_ID="$TMP/aisync.id"

# reset <wsl|metal> [no-aisync]: a fresh home, with the bridge's socket standing in ~/.ssh and,
# unless asked otherwise, aisync's key already in place, so the cases about the backup keys see
# only those.
reset() {
    local kernel="$1" option="${2:-}"
    rm -rf "${TMP:?}/home" "$OP_LOG"
    mkdir -p "$TMP/home/.ssh"
    : >"$TMP/home/.ssh/agent.sock"
    if [[ "$option" != no-aisync ]]; then
        mkdir -p "$TMP/home/.config/aisync"
        cp "$AISYNC_ID" "$TMP/home/.config/aisync/key.txt"
    fi
    : >"$OP_LOG"
    if [[ "$kernel" == wsl ]]; then
        echo "Linux version 6.6.87.2-microsoft-standard-WSL2" >"$TMP/proc-version"
    else
        echo "Linux version 6.11.0-generic" >"$TMP/proc-version"
    fi
}

# run: the rendered script with the stub ahead of PATH and the sandbox as HOME.
run() {
    local rc=0
    HOME="$TMP/home" PATH="$TMP/bin:$PATH" bash "$TMP/export.sh" >"$TMP/out" 2>&1 || rc=$?
    echo "$rc"
}
reads() { grep -c '^read' "$OP_LOG" || true; }
same() {
    local first="$1" second="$2"
    cmp -s "$first" "$second"
}
strays() { find "$TMP/home/.ssh" -name '*.??????' | wc -l; }

# given a WSL machine with neither backup key
reset wsl
# when / then: both are fetched, private, and exactly the identities 1Password holds, and no
# chezmoi key is asked for or written: nothing the apply deploys is encrypted any more
rc="$(run)"
if [[ "$rc" == 0 ]] && same "$TMP/home/.ssh/omniroute-backup-key" "$BACKUP_ID" &&
    same "$TMP/home/.ssh/secrets-backup-key" "$SECRETSBACKUP_ID" &&
    [[ "$(stat -c '%a' "$TMP/home/.ssh/omniroute-backup-key")" == 600 &&
       "$(stat -c '%a' "$TMP/home/.ssh/secrets-backup-key")" == 600 ]] &&
    [[ "$(stat -c '%a' "$TMP/home/.ssh")" == 700 ]] && grep -q -- '--account my' "$OP_LOG" &&
    [[ "$(reads)" == 2 && ! -e "$TMP/home/.ssh/chezmoi" ]] && ! grep -q chezmoi "$OP_LOG"; then
    pass "a WSL machine without keys gets both backup keys, 0600 in a 0700 ~/.ssh, and no chezmoi key"
else
    fail "first fetch on WSL: rc=$rc, reads=$(reads), $(cat "$TMP/out")"
fi
if [[ -e "$TMP/home/.ssh/agent.sock" ]]; then
    pass "the run leaves the rest of ~/.ssh alone"
else
    fail "the run deleted ~/.ssh/agent.sock"
fi

# given every key already in place
# when / then: nothing reaches 1Password, not even a sign-in, and each key is reported as in place
: >"$OP_LOG"
rc="$(run)"
if [[ "$rc" == 0 && ! -s "$OP_LOG" && "$(grep -c 'is already in place' "$TMP/out")" == 3 ]]; then
    pass "matching keys are left alone without 1Password, each reported as already in place"
else
    fail "matching keys: rc=$rc, op calls: $(cat "$OP_LOG")"
fi

# given a 1Password item that holds some other key
reset wsl
cp "$SECRETSBACKUP_ID" "$TMP/home/.ssh/secrets-backup-key"
# when / then: the wrong key is refused rather than written, and the apply goes on with a warning
rc="$(OP_SERVE_BACKUP="$TMP/other.id" run)"
if [[ "$rc" == 0 && ! -e "$TMP/home/.ssh/omniroute-backup-key" && "$(strays)" == 0 ]] &&
    grep -q "WARN: .*$BACKUP_REF" "$TMP/out"; then
    pass "a key for another recipient is refused"
else
    fail "wrong key: rc=$rc, $(cat "$TMP/out")"
fi

# given a backup key that cannot be fetched
reset wsl
# when / then: the other backup key still arrives, the apply goes on, and the warning names the item
rc="$(OP_READ_FAIL="$BACKUP_REF" run)"
if [[ "$rc" == 0 && ! -e "$TMP/home/.ssh/omniroute-backup-key" && "$(strays)" == 0 ]] &&
    same "$TMP/home/.ssh/secrets-backup-key" "$SECRETSBACKUP_ID" && grep -q "WARN: .*$BACKUP_REF" "$TMP/out"; then
    pass "a failed backup key only warns"
else
    fail "failed backup key: rc=$rc, $(cat "$TMP/out")"
fi

# given only the backup key missing, and a sign-in that fails
reset wsl
cp "$SECRETSBACKUP_ID" "$TMP/home/.ssh/secrets-backup-key"
# when / then: the apply goes on with warnings, and nothing calls it an error
rc="$(OP_SIGNIN_FAIL=1 run)"
if [[ "$rc" == 0 ]] && grep -q 'WARN: .*was not fetched' "$TMP/out" && ! grep -q 'ERROR' "$TMP/out"; then
    pass "a failed sign-in only warns"
else
    fail "sign-in failure: rc=$rc, $(cat "$TMP/out")"
fi

# given a bare-metal machine without keys, aisync's in place
reset metal
# when / then: nothing is fetched; the backups do not run there
rc="$(run)"
if [[ "$rc" == 0 && ! -e "$TMP/home/.ssh/omniroute-backup-key" && ! -e "$TMP/home/.ssh/secrets-backup-key" &&
    ! -s "$OP_LOG" ]]; then
    pass "bare metal gets no backup key, and reaches no 1Password while aisync's key is in place"
else
    fail "bare metal: rc=$rc, op calls: $(cat "$OP_LOG")"
fi

# given a machine without aisync's key
reset metal no-aisync
# when / then: it is fetched into aisync's own directory, private, and nothing else is
rc="$(run)"
key="$TMP/home/.config/aisync/key.txt"
if [[ "$rc" == 0 && "$(reads)" == 1 ]] && same "$key" "$AISYNC_ID" &&
    [[ "$(stat -c '%a' "$key")" == 600 && "$(stat -c '%a' "${key%/*}")" == 700 ]]; then
    pass "a missing aisync key is fetched to ~/.config/aisync/key.txt, 0600 in a 0700 directory"
else
    fail "aisync key: rc=$rc, reads=$(reads), $(cat "$TMP/out")"
fi

# given another key where aisync's should be -- one aisync's own init may have generated
reset metal no-aisync
mkdir -p "$TMP/home/.config/aisync"
cp "$TMP/other.id" "$TMP/home/.config/aisync/key.txt"
chmod 600 "$TMP/home/.config/aisync/key.txt"
# when / then: aifiles' key is fetched into its place, and the other one is renamed beside it, kept
# whole and still private, since something may be encrypted to it
rc="$(run)"
kept="$(find "$TMP/home/.config/aisync" -name 'key.txt.old-*')"
if [[ "$rc" == 0 && "$(reads)" == 1 && -n "$kept" && "$(wc -l <<<"$kept")" == 1 ]] &&
    same "$TMP/home/.config/aisync/key.txt" "$AISYNC_ID" && same "$kept" "$TMP/other.id" &&
    [[ "${kept##*/}" =~ ^key\.txt\.old-[0-9]{8}T[0-9]{6}Z$ && "$(stat -c '%a' "$kept")" == 600 ]] &&
    grep -q "moved .*key.txt, which held another key, to $kept: kept" "$TMP/out" &&
    [[ "$(find "$TMP/home/.config/aisync" -name 'key.txt.??????' | wc -l)" == 0 ]]; then
    pass "another aisync key is renamed to key.txt.old-<UTC time> and kept, and aifiles' key takes its place"
else
    fail "other aisync key: rc=$rc, op calls: $(cat "$OP_LOG"), files: $(ls -A "$TMP/home/.config/aisync"), $(cat "$TMP/out")"
fi
# when the next apply runs
rc="$(run)"
# then aifiles' key is in place, and nothing more is fetched or moved
if [[ "$rc" == 0 && "$(reads)" == 1 && "$(find "$TMP/home/.config/aisync" -name 'key.txt.old-*' | wc -l)" == 1 ]] &&
    grep -q 'the aisync age key at .* is already in place' "$TMP/out"; then
    pass "a replaced aisync key stays in place on the next apply"
else
    fail "after the replacement: rc=$rc, reads=$(reads), $(cat "$TMP/out")"
fi

# given another key where aisync's should be, and 1Password failing to return aifiles' key
reset metal no-aisync
mkdir -p "$TMP/home/.config/aisync"
cp "$TMP/other.id" "$TMP/home/.config/aisync/key.txt"
# when / then: the other key stays where it was, nothing is renamed, and the apply goes on with a
# warning
rc="$(OP_READ_FAIL="$AISYNC_REF" run)"
if [[ "$rc" == 0 ]] && same "$TMP/home/.config/aisync/key.txt" "$TMP/other.id" &&
    [[ -z "$(find "$TMP/home/.config/aisync" -name 'key.txt.*')" ]] &&
    grep -q 'WARN: 1Password did not return the aisync age key' "$TMP/out"; then
    pass "another aisync key stays in place when aifiles' key cannot be fetched"
else
    fail "other aisync key, failed read: rc=$rc, files: $(ls -A "$TMP/home/.config/aisync"), $(cat "$TMP/out")"
fi

# given aisync's key without the comment age-keygen writes, as aisync can import one
reset metal no-aisync
mkdir -p "$TMP/home/.config/aisync"
grep -E "$AGE_SECRET_KEY_RE" "$AISYNC_ID" >"$TMP/home/.config/aisync/key.txt"
# when / then: age-keygen recognises it, and 1Password is left alone
rc="$(run)"
if [[ "$rc" == 0 && ! -s "$OP_LOG" ]] && grep -q 'aisync age key .* is already in place' "$TMP/out"; then
    pass "a key without age-keygen's comment is recognised"
else
    fail "bare aisync key: rc=$rc, op calls: $(cat "$OP_LOG"), $(cat "$TMP/out")"
fi

# given an aisync key that cannot be fetched, then a sign-in that fails
reset metal no-aisync
# when / then: both only warn, and leave nothing staged
rc="$(OP_READ_FAIL="$AISYNC_REF" run)"
rc2="$(OP_SIGNIN_FAIL=1 run)"
if [[ "$rc" == 0 && "$rc2" == 0 && ! -e "$TMP/home/.config/aisync/key.txt" ]] &&
    [[ -z "$(find "$TMP/home/.config/aisync" -name 'key.txt.*')" ]] && grep -q 'WARN: .*key.txt was not fetched' "$TMP/out"; then
    pass "an aisync key that cannot be fetched only warns"
else
    fail "failed aisync key: rc=$rc/$rc2, $(cat "$TMP/out")"
fi

# given the backup keys a rotation replaced, on WSL
reset wsl
cp "$TMP/other.id" "$TMP/home/.ssh/omniroute-backup-key"
cp "$TMP/other.id" "$TMP/home/.ssh/secrets-backup-key"
chmod 600 "$TMP/home/.ssh/omniroute-backup-key" "$TMP/home/.ssh/secrets-backup-key"
# when / then: the new keys take their places, and each old one is renamed beside it, kept whole and
# private, since the archives written before are encrypted to it
rc="$(run)"
kept_backup="$(find "$TMP/home/.ssh" -name 'omniroute-backup-key.old-*')"
kept_secrets="$(find "$TMP/home/.ssh" -name 'secrets-backup-key.old-*')"
if [[ "$rc" == 0 && "$(reads)" == 2 && -n "$kept_backup" && -n "$kept_secrets" ]] &&
    same "$TMP/home/.ssh/omniroute-backup-key" "$BACKUP_ID" && same "$TMP/home/.ssh/secrets-backup-key" "$SECRETSBACKUP_ID" &&
    same "$kept_backup" "$TMP/other.id" && same "$kept_secrets" "$TMP/other.id" &&
    [[ "${kept_backup##*/}" =~ ^omniroute-backup-key\.old-[0-9]{8}T[0-9]{6}Z$ &&
       "${kept_secrets##*/}" =~ ^secrets-backup-key\.old-[0-9]{8}T[0-9]{6}Z$ &&
       "$(stat -c '%a' "$kept_backup")" == 600 && "$(stat -c '%a' "$kept_secrets")" == 600 ]] &&
    [[ "$(grep -c 'holds another key, which earlier backups are encrypted to' "$TMP/out")" == 2 ]]; then
    pass "a rotated backup key is replaced, the key it replaced kept beside it as <file>.old-<UTC time>"
else
    fail "rotated backup keys: rc=$rc, reads=$(reads), files: $(ls -A "$TMP/home/.ssh"), $(cat "$TMP/out")"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-export-keys] all key export tests passed" >&2
fi
exit "$EXIT_CODE"
