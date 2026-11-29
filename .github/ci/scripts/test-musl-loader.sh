#!/bin/bash
set -euo pipefail

# Exercises .chezmoiscripts/run_after_android-012-patch-musl-loader.sh. The
# script rewrites a byte of the loader every Claude Code launch goes through, on
# every apply, so the patch itself, its idempotence, the layouts it must leave
# alone and the restore after a failed check are covered explicitly.
#
# The loaders are stand-ins: filler around a string table shaped like musl's,
# compared byte for byte against an expected copy built the same way. The
# Claude versions and patchelf are stubs whose shebang is this bash's own path,
# so they run on Termux (no /bin/bash) as well as on CI. The script is invoked
# through `bash` because its shebang points at Termux's bash.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
SCRIPT="$REPO_ROOT/.chezmoiscripts/run_after_android-012-patch-musl-loader.sh"
BASH_BIN="$(command -v bash)"
EXIT_CODE=0
CASE_INDEX=0

echo "[test-musl-loader] testing the musl loader's LD_PRELOAD patch..." >&2

if [[ ! -f "$SCRIPT" ]]; then
    echo "[test-musl-loader] FAIL: script not found at $SCRIPT" >&2
    exit 1
fi

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

# The preload handed to the check has to load, because bionic refuses to start a
# program whose LD_PRELOAD library is missing or broken, where glibc only warns:
# Termux's own library where there is one, a plain file anywhere else.
if [[ -n "${LD_PRELOAD:-}" && -f "${LD_PRELOAD%%[: ]*}" ]]; then
    PRELOAD_FIXTURE="${LD_PRELOAD%%[: ]*}"
else
    PRELOAD_FIXTURE="$SANDBOX/libpreload-fixture.so"
    : >"$PRELOAD_FIXTURE"
fi

pass() { echo "[test-musl-loader] PASS: $1" >&2; }
fail() { echo "[test-musl-loader] FAIL: $1" >&2; EXIT_CODE=1; }

check() {
    local description="$1"
    local condition="$2"

    if [[ "$condition" = "true" ]]; then
        pass "$description"
    else
        fail "$description"
    fi
}

# Writes a stand-in loader: filler, then each argument as a NUL-terminated
# string side by side, as musl keeps getenv's keys, then more filler.
make_loader() {
    local path="$1"
    local entry
    shift

    mkdir -p "$(dirname "$path")"
    {
        printf '\177ELF'
        head -c 4096 /dev/zero | tr '\0' 'x'
        for entry in "$@"; do
            printf '%s\0' "$entry"
        done
        head -c 4096 /dev/zero | tr '\0' 'y'
    } >"$path"
    chmod 0700 "$path"
}

# Installs a stub Claude version that logs the version, its arguments and the
# LD_PRELOAD it saw, then exits with the given status.
make_version() {
    local version="$1"
    local status="$2"
    local path="$CASE_HOME/.local/share/claude/versions/$version"

    mkdir -p "$(dirname "$path")"
    printf '#!%s\nprintf "%%s|%%s|%%s\\n" %q "$*" "${LD_PRELOAD-<unset>}" >>%q\nexit %s\n' \
        "$BASH_BIN" "$version" "$CASE_DIR/runs.log" "$status" >"$path"
    chmod 0755 "$path"
}

# Installs a stub patchelf that reports the given interpreter for any binary.
make_patchelf() {
    local interpreter="$1"

    mkdir -p "$CASE_DIR/bin"
    printf '#!%s\n[[ "$1" = --print-interpreter ]] && printf "%%s\\n" %q\n' \
        "$BASH_BIN" "$interpreter" >"$CASE_DIR/bin/patchelf"
    chmod 0755 "$CASE_DIR/bin/patchelf"
}

new_case() {
    CASE_INDEX=$((CASE_INDEX + 1))
    CASE_DIR="$SANDBOX/case-$CASE_INDEX"
    CASE_HOME="$CASE_DIR/home"
    LOADER="$CASE_HOME/.local/musl-loader/lib/ld-musl-aarch64.so.1"
    mkdir -p "$CASE_HOME" "$CASE_DIR/bin"
    : >"$CASE_DIR/runs.log"
}

# Runs the script against the case's home, with the case's stubs first on PATH.
run_script() {
    set +e
    output="$(HOME="$CASE_HOME" PATH="$CASE_DIR/bin:$PATH" "$@" bash "$SCRIPT" 2>&1)"
    rc=$?
    set -e
}

same_file() { cmp -s "$1" "$2" && echo true || echo false; }
loader_dir_holds_only_the_loader() {
    [[ "$(ls -A "$(dirname "$LOADER")")" = "ld-musl-aarch64.so.1" ]] && echo true || echo false
}

# --- the patch -----------------------------------------------------------------

new_case
make_loader "$LOADER" LD_LIBRARY_PATH LD_PRELOAD
make_loader "$CASE_DIR/expected" LD_LIBRARY_PATH 'LD_PRELOA='
run_script env
check "turns the one LD_PRELOAD into LD_PRELOA= and changes nothing else" "$(same_file "$LOADER" "$CASE_DIR/expected")"
check "keeps the loader's mode" "$([[ "$(stat -c %a "$LOADER")" = 700 ]] && echo true || echo false)"
check "exits 0 and says what it did" "$([[ "$rc" -eq 0 && "$output" == *"made the musl loader ignore LD_PRELOAD"* ]] && echo true || echo false)"
check "leaves no temporary file beside the loader" "$(loader_dir_holds_only_the_loader)"

command cp -p "$LOADER" "$CASE_DIR/after-first-run"
run_script env
check "leaves a patched loader byte for byte on the next apply" "$(same_file "$LOADER" "$CASE_DIR/after-first-run")"
check "stays silent on the next apply" "$([[ "$rc" -eq 0 && -z "$output" ]] && echo true || echo false)"

new_case
make_loader "$LOADER" LD_PRELOAD_X LD_LIBRARY_PATH LD_PRELOAD
make_loader "$CASE_DIR/expected" LD_PRELOAD_X LD_LIBRARY_PATH 'LD_PRELOA='
run_script env
check "patches only the NUL-terminated LD_PRELOAD, not a longer name that starts with it" "$(same_file "$LOADER" "$CASE_DIR/expected")"

# --- layouts it leaves alone ---------------------------------------------------

new_case
run_script env
check "exits 0 and stays silent without a loader" "$([[ "$rc" -eq 0 && -z "$output" ]] && echo true || echo false)"
check "creates nothing without a loader" "$([[ ! -e "$CASE_HOME/.local" ]] && echo true || echo false)"

new_case
make_loader "$LOADER" LD_PRELOAD LD_LIBRARY_PATH LD_PRELOAD
command cp -p "$LOADER" "$CASE_DIR/original"
run_script env
check "leaves a loader with two LD_PRELOAD strings alone" "$(same_file "$LOADER" "$CASE_DIR/original")"
check "warns about the two LD_PRELOAD strings and still exits 0" "$([[ "$rc" -eq 0 && "$output" == *"WARN"*"leaving it alone"* ]] && echo true || echo false)"

new_case
make_loader "$LOADER" LD_LIBRARY_PATH
command cp -p "$LOADER" "$CASE_DIR/original"
run_script env
check "leaves a loader without LD_PRELOAD alone, and warns" "$([[ "$(same_file "$LOADER" "$CASE_DIR/original")" = true && "$rc" -eq 0 && "$output" == *"WARN"* ]] && echo true || echo false)"

# --- the check through the newest installed Claude version ---------------------

new_case
make_loader "$LOADER" LD_LIBRARY_PATH LD_PRELOAD
make_loader "$CASE_DIR/expected" LD_LIBRARY_PATH 'LD_PRELOA='
make_patchelf "$LOADER"
make_version 2.1.9 1
make_version 2.1.10 0
run_script env LD_PRELOAD="$PRELOAD_FIXTURE"
check "keeps the patch when the newest version starts through it" "$(same_file "$LOADER" "$CASE_DIR/expected")"
check "checks the newest version by semver (2.1.10, not 2.1.9), as ugrep --version, with the preload in place" "$([[ "$(cat "$CASE_DIR/runs.log")" = "2.1.10|--version|$PRELOAD_FIXTURE" ]] && echo true || echo false)"

new_case
make_loader "$LOADER" LD_LIBRARY_PATH LD_PRELOAD
make_patchelf "$LOADER"
make_version 2.1.10 0
run_script env -u LD_PRELOAD TERMUX_ETC_LD_PRELOAD="$PRELOAD_FIXTURE"
check "hands the check the preload the wrapper parked when LD_PRELOAD is unset" "$([[ "$(cat "$CASE_DIR/runs.log")" = "2.1.10|--version|$PRELOAD_FIXTURE" ]] && echo true || echo false)"

# A stale parked entry goes in TERMUX_ETC_LD_PRELOAD, never LD_PRELOAD: on
# Termux a missing LD_PRELOAD library would stop the script's own bash.
new_case
make_loader "$LOADER" LD_LIBRARY_PATH LD_PRELOAD
make_loader "$CASE_DIR/expected" LD_LIBRARY_PATH 'LD_PRELOA='
make_patchelf "$LOADER"
make_version 2.1.10 0
run_script env -u LD_PRELOAD TERMUX_ETC_LD_PRELOAD="$CASE_DIR/gone/libtermux-exec.so:$PRELOAD_FIXTURE"
check "drops a preload entry that no longer exists before the check, and keeps the patch" "$([[ "$(cat "$CASE_DIR/runs.log")" = "2.1.10|--version|$PRELOAD_FIXTURE" && "$(same_file "$LOADER" "$CASE_DIR/expected")" = true ]] && echo true || echo false)"

new_case
make_loader "$LOADER" LD_LIBRARY_PATH LD_PRELOAD
command cp -p "$LOADER" "$CASE_DIR/original"
make_patchelf "$LOADER"
make_version 2.1.10 1
run_script env
check "restores the original loader when the newest version fails through the patch" "$(same_file "$LOADER" "$CASE_DIR/original")"
check "warns about the restore and still exits 0" "$([[ "$rc" -eq 0 && "$output" == *"WARN"*"restored the original"* ]] && echo true || echo false)"
check "leaves no temporary file beside the restored loader" "$(loader_dir_holds_only_the_loader)"

new_case
make_loader "$LOADER" LD_LIBRARY_PATH LD_PRELOAD
make_loader "$CASE_DIR/expected" LD_LIBRARY_PATH 'LD_PRELOA='
make_patchelf "/elsewhere/ld-musl-aarch64.so.1"
make_version 2.1.10 1
run_script env
check "skips the check when the newest version uses another loader" "$([[ "$(same_file "$LOADER" "$CASE_DIR/expected")" = true && ! -s "$CASE_DIR/runs.log" ]] && echo true || echo false)"

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-musl-loader] all musl loader patch tests passed" >&2
fi

exit $EXIT_CODE
