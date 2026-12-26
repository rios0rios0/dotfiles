#!/bin/bash
set -euo pipefail

# Tests the global pre-commit hook run_after_linux-004-install-ggshield-hook.sh installs, through
# real commits in a sandbox home. ggshield is a stand-in that writes the hook ggshield 1.57.0 writes
# and answers its scan and its quota as each case says, so no case reaches GitGuardian. Covers the
# one case gitleaks steps in for (exit code 128 with no calls left) and each one it must not (a
# clean scan, a finding, a refused token, a server that is down, 128 with calls left or with a quota
# nobody can read), gitleaks missing, a gitleaks that exits 0 having printed an error, the second
# rule set, and a second apply. Then the real gitleaks, where it is installed (CI installs it): a
# secret staged, in the first commit, in a worktree, under `git commit -a` and under a git told to
# colour its diff is refused and never printed, and so is one behind a diff filter that fails, where
# gitleaks gets no diff to scan; one that is not part of the commit, or that .gitleaksignore or
# .gitleaks.toml allows, goes through.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
INSTALLER="$REPO_ROOT/.chezmoiscripts/run_after_linux-004-install-ggshield-hook.sh"
EXIT_CODE=0
# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "[test-ggshield-hook] testing the global pre-commit hook..." >&2

pass() { echo "[test-ggshield-hook] PASS: $1" >&2; }
fail() { echo "[test-ggshield-hook] FAIL: $1" >&2; EXIT_CODE=1; }

REAL_GITLEAKS="$(type -P gitleaks || true)"
# An inherited one of these would have the `git config --global` below write to the developer's own
# file, or the commits land in the repository whose hook runs this test.
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1 CALLS="$TMP/calls"
HOOK="$HOME/.local/share/ggshield/git-hooks/pre-commit"
RULES="$HOME/Development/github.com/rios0rios0/pipelines/global/scripts/tools/gitleaks/.gitleaks.toml"
mkdir -p "$HOME" "$TMP/ggshield" "$TMP/fake" "$TMP/real"
git config --global user.name 'Test Person'
git config --global user.email 'test@example.com'
git config --global core.hooksPath "$HOME/.local/share/ggshield/git-hooks"

# ggshield: its scan exits $SCAN, and its quota has $REMAINING calls left, or cannot be read.
cat >"$TMP/ggshield/ggshield" <<'STUB'
#!/bin/sh
echo "ggshield $1 $2" >>"$CALLS"
case "$1 $2" in
    "install --mode")
        mkdir -p "$HOME/.local/share/ggshield/git-hooks"
        cat >"$HOME/.local/share/ggshield/git-hooks/pre-commit" <<'HOOK'
#!/bin/sh

# ggshield-hook-version: 1

_ggshield_local_hook=$(git rev-parse --git-common-dir)/hooks/pre-commit
if [ -f "$_ggshield_local_hook" ]; then
    if ! "$_ggshield_local_hook" "$@"; then
        echo 'Local pre-commit hook failed, please see output above'
        exit 1
    fi
fi

ggshield secret scan pre-commit "$@"
HOOK
        chmod 700 "$HOME/.local/share/ggshield/git-hooks/pre-commit"
        ;;
    "secret scan") exit "$SCAN" ;;
    "quota --json")
        [ -n "$REMAINING" ] || exit 128
        printf '{"limit": 10000, "count": 1, "remaining": %s, "since": "2026-01-01"}\n' "$REMAINING"
        ;;
esac
STUB
# gitleaks: prints $PRINTS and exits $LEAKS.
cat >"$TMP/fake/gitleaks" <<'STUB'
#!/bin/sh
echo "gitleaks $*" >>"$CALLS"
[ -z "$PRINTS" ] || echo "$PRINTS"
exit "$LEAKS"
STUB
chmod +x "$TMP/ggshield/ggshield" "$TMP/fake/gitleaks"

export SCAN=0 REMAINING=0 PRINTS='' LEAKS=0
GITLEAKS_DIR="$TMP/fake"

# new_repo <name>: a repository with one commit, made without the hook.
new_repo() {
    git init --quiet "$TMP/$1"
    echo 'hello' >"$TMP/$1/readme.txt"
    git -C "$TMP/$1" add readme.txt
    git -C "$TMP/$1" commit --quiet --no-verify -m 'first'
}
# hooked <directory> <command>...: runs it there, with only the stand-ins and the system on PATH.
hooked() {
    local dir="$1"
    shift
    : >"$CALLS"
    RC=0
    (cd "$dir" && PATH="$TMP/ggshield:$GITLEAKS_DIR:$SYSTEM_PATH" "$@") >"$TMP/out" 2>&1 || RC=$?
}
commit() { local dir="$1"; shift; hooked "$dir" git commit --quiet -m 'change' "$@"; }
# expect <goes through|is refused> <the calls made, joined by commas> <description>: the last commit's
# outcome.
expect() {
    local outcome='is refused' calls
    [[ "$RC" -ne 0 ]] || outcome='goes through'
    calls="$(cut -d' ' -f1-2 "$CALLS" | paste -sd,)"
    if [[ "$outcome" == "$1" && "$calls" == "$2" ]]; then
        pass "$3"
    else
        fail "$3: expected it $1 with '$2', got it $outcome with '$calls': $(cat "$TMP/out")"
    fi
}

# given a home that chezmoi applies twice
# when the installer runs
# then ggshield's hook is there whole, with the part of our own after it once
apply() { PATH="$TMP/ggshield:$SYSTEM_PATH" bash "$INSTALLER" >"$TMP/out" 2>&1; }
apply
cp "$HOOK" "$TMP/first-hook"
apply
if cmp -s "$HOOK" "$TMP/first-hook" && [[ -x "$HOOK" ]] && sh -n "$HOOK" &&
    [[ "$(grep -c '^ggshield secret scan pre-commit "\$@"$' "$HOOK")" -eq 1 ]] &&
    [[ "$(grep -c '^scan_staged$' "$HOOK")" -eq 1 ]]; then
    pass "a second apply leaves the same hook, ggshield's part and ours once each"
else
    fail "the installed hook: $(cat "$TMP/out" "$HOOK")"
fi

# given each answer ggshield can give
# when a change is committed
# then gitleaks is asked only when ggshield fails with 128 and no calls are left
new_repo answers
try() { # try <ggshield's exit code> <calls left>
    SCAN="$1" REMAINING="$2"
    echo "$1 $2" >>"$TMP/answers/readme.txt"
    git -C "$TMP/answers" add readme.txt
    commit "$TMP/answers"
}
SCANNED='ggshield secret'
ASKED="$SCANNED,ggshield quota"
try 0 0; expect 'goes through' "$SCANNED" "a clean GitGuardian scan is the only scan"
try 1 0; expect 'is refused' "$SCANNED" "a commit GitGuardian finds a secret in"
try 3 0; expect 'is refused' "$SCANNED" "a commit GitGuardian refused the token for"
try 4 0; expect 'is refused' "$SCANNED" "a commit GitGuardian's server was not there to scan"
try 128 49; expect 'is refused' "$ASKED" "a commit that fails to be scanned with calls left"
try 128 ''; expect 'is refused' "$ASKED" "a commit that fails to be scanned with a quota nobody can read"
try 128 0; expect 'goes through' "$ASKED,gitleaks git" "a commit gitleaks scans because no calls are left"

# given no calls left
# when gitleaks finds something, or exits 0 after an error
# then the commit is refused and what gitleaks printed is shown
LEAKS=1 PRINTS='a finding' try 128 0
expect 'is refused' "$ASKED,gitleaks git" "a commit gitleaks finds a secret in"
LEAKS=0 PRINTS='an error of git' try 128 0
expect 'is refused' "$ASKED,gitleaks git" "a commit gitleaks exits 0 for, having printed an error"
if grep -q '^an error of git$' "$TMP/out"; then
    pass "what gitleaks printed is shown"
else
    fail "what gitleaks printed is not shown: $(cat "$TMP/out")"
fi

# given no calls left and no gitleaks
# when a change is committed
# then it is refused, and the hook says that nothing scanned it
if PATH="$SYSTEM_PATH" type -P gitleaks >/dev/null; then
    echo "[test-ggshield-hook] SKIP: the system has a gitleaks of its own, so none cannot be tried" >&2
else
    GITLEAKS_DIR="$TMP/none"
    try 128 0
    expect 'is refused' "$ASKED" "a commit with neither calls nor gitleaks"
    grep -q 'gitleaks is not installed, so nothing scanned this commit' "$TMP/out" ||
        fail "the hook does not say that nothing scanned the commit: $(cat "$TMP/out")"
    GITLEAKS_DIR="$TMP/fake"
fi

# given the shared pipelines' checkout
# when gitleaks steps in
# then it scans again with that checkout's rules
mkdir -p "${RULES%/*}"
: >"$RULES"
try 128 0
expect 'goes through' "$ASKED,gitleaks git,gitleaks git" "a commit scanned with both rule sets"
if [[ "$(sed -n 3p "$CALLS")" != *--config* && "$(sed -n 4p "$CALLS")" == *"--config $RULES" ]]; then
    pass "the second scan alone uses the pipelines' rules"
else
    fail "the scans' arguments: $(cat "$CALLS")"
fi
rm "$RULES"

# --- The real gitleaks ----------------------------------------------------------------------------

if [[ -z "$REAL_GITLEAKS" ]]; then
    # A skip on CI would pass a job that never ran the scan the hook relies on.
    if [[ -n "${CI:-}" ]]; then
        fail "gitleaks is not installed, so its scan was not tried"
    else
        echo "[test-ggshield-hook] SKIP: gitleaks is not installed, so its scan was not tried" >&2
    fi
    exit "$EXIT_CODE"
fi
ln -s "$REAL_GITLEAKS" "$TMP/real/gitleaks"
GITLEAKS_DIR="$TMP/real"
SCAN=128 REMAINING=0
# The value is made here, so that it stands in no file of the repository.
SECRET="$(printf 'fixture' | sha256sum | cut -c1-40)"
leak() { printf 'api_key = "%s"\n' "$SECRET" >"$1"; }

# refused <description>: the last commit was refused over conf.py's first line, and nothing the hook
# printed holds the value.
refused() {
    if [[ "$RC" -ne 0 ]] && grep -q '^Fingerprint: conf.py:generic-api-key:1$' "$TMP/out" && ! grep -q "$SECRET" "$TMP/out"; then
        pass "$1 is refused, and the secret is not printed"
    else
        fail "$1: rc=$RC, $(cat "$TMP/out")"
    fi
}
accepted() { if [[ "$RC" -eq 0 ]]; then pass "$1 goes through"; else fail "$1 is refused: $(cat "$TMP/out")"; fi; }

# given a repository with a secret staged
# when a commit takes it, or only another file
# then the first is refused and the second goes through
new_repo staged
leak "$TMP/staged/conf.py"
echo 'more' >>"$TMP/staged/readme.txt"
git -C "$TMP/staged" add .
commit "$TMP/staged"; refused "a staged secret"
commit "$TMP/staged" readme.txt; accepted "a commit of another file alone"

# given git told to colour its diff, in which no rule matches, by the repository or on the command
# line, which wins over every other setting
# when the secret is committed
# then it is refused all the same
git -C "$TMP/staged" config color.ui always
commit "$TMP/staged"; refused "a staged secret under color.ui=always"
hooked "$TMP/staged" git -c user.name="O'Neil Person" -c color.diff=always commit --quiet -m 'change'
refused "a staged secret under git -c color.diff=always"

# given the finding's fingerprint in .gitleaksignore, or its file allowed by .gitleaks.toml
# when the secret is committed
# then it goes through
echo 'conf.py:generic-api-key:1' >"$TMP/staged/.gitleaksignore"
commit "$TMP/staged"; accepted "a finding listed in .gitleaksignore"
new_repo allowed
printf '[extend]\nuseDefault = true\n[allowlist]\npaths = ["conf.py"]\n' >"$TMP/allowed/.gitleaks.toml"
leak "$TMP/allowed/conf.py"
git -C "$TMP/allowed" add .
commit "$TMP/allowed"; accepted "a file .gitleaks.toml allows"

# given a secret in a file that git ignores
# when another change is committed
# then it goes through
new_repo ignored
echo 'conf.py' >"$TMP/ignored/.gitignore"
leak "$TMP/ignored/conf.py"
git -C "$TMP/ignored" add .
commit "$TMP/ignored"; accepted "a commit beside an ignored file that holds a secret"

# given a secret in a tracked file, not staged
# when `git commit -a` stages it, into an index of its own
# then it is refused
new_repo all
echo 'nothing' >"$TMP/all/conf.py"
git -C "$TMP/all" add conf.py
git -C "$TMP/all" commit --quiet --no-verify -m 'second'
leak "$TMP/all/conf.py"
commit "$TMP/all" -a; refused "a secret under git commit -a"

# given a linked worktree, and a repository without a commit
# when the secret is committed there
# then it is refused
git -C "$TMP/all" worktree add --quiet "$TMP/worktree" HEAD~1
leak "$TMP/worktree/conf.py"
git -C "$TMP/worktree" add conf.py
commit "$TMP/worktree"; refused "a staged secret in a linked worktree"
git init --quiet "$TMP/unborn"
leak "$TMP/unborn/conf.py"
git -C "$TMP/unborn" add conf.py
commit "$TMP/unborn"; refused "a staged secret in a repository's first commit"

# given a diff filter that fails, so that git gives gitleaks no diff
# when the secret is committed
# then it is refused, though gitleaks 8.30.1 exits 0
new_repo filtered
git -C "$TMP/filtered" config diff.broken.textconv "$TMP/no-such-filter"
echo '*.py diff=broken' >"$TMP/filtered/.gitattributes"
leak "$TMP/filtered/conf.py"
git -C "$TMP/filtered" add .
commit "$TMP/filtered"
if [[ "$RC" -ne 0 ]] && grep -q 'no-such-filter' "$TMP/out" && grep -q 'could not scan (above)' "$TMP/out"; then
    pass "a commit whose diff git cannot give is refused, with git's error"
else
    fail "a commit whose diff git cannot give: rc=$RC, $(cat "$TMP/out")"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-ggshield-hook] all pre-commit hook tests passed" >&2
fi
exit "$EXIT_CODE"
