#!/data/data/com.termux/files/usr/bin/bash

# Makes the musl loader that runs Claude Code ignore LD_PRELOAD.
#
# Claude Code's Termux build is a musl binary whose PT_INTERP the claude wrapper
# points at ~/.local/musl-loader/lib/ld-musl-aarch64.so.1. Every Termux shell
# exports LD_PRELOAD for termux-exec, a bionic library, and a musl loader that
# reads it dies on the first bionic symbol (`Error relocating ...: symbol not
# found`, exit 127). The wrapper and claude-exec-shim keep LD_PRELOAD away from
# the binary on the paths they own, but Claude Code also runs the binary itself
# from tool-call shells, as `grep` (ugrep), `find` (bfs) and `rg`. Behind a
# server-side flag (`tengu_playful_dusk` in 2.1.332) the shell snapshot inlines
# `process.execPath`, the musl binary, instead of reading $CLAUDE_CODE_EXECPATH,
# so no variable reaches those calls and every `grep` and `find` exits 127.
# The loader is on every one of those paths, so it is where the fix holds.
#
# musl's loader reads its preload list with getenv("LD_PRELOAD"), and that is
# the only copy of the string in the binary. Turning its last byte into `=`
# makes the lookup a no-op: musl's getenv returns NULL for any name holding
# `=`, so no environment can match it. Nothing else changes: children of the
# musl binary still inherit LD_PRELOAD, so a bionic program it starts (`find
# -exec`) keeps termux-exec.
#
# The loader is seeded outside this repo (examples/claude-code.md in
# rios0rios0/termux-etc-redirect), and seeding it again brings back an unpatched
# copy, so this is a `run_after_` script that re-checks on every `chezmoi
# apply`. It patches a copy, swaps it in with a rename (a running Claude keeps
# the inode it mapped), then runs the newest installed Claude version as ugrep
# through the patched loader and puts the original back if that fails.

set -euo pipefail

prefix="musl-loader"

: "${PREFIX:=/data/data/com.termux/files/usr}"

loader="$HOME/.local/musl-loader/lib/ld-musl-aarch64.so.1"
versionsDir="$HOME/.local/share/claude/versions"

readonly WANTED="LD_PRELOAD"
readonly BLIND="LD_PRELOA="

[[ -f "$loader" ]] || exit 0

# Prints the byte offset of each NUL-terminated copy of $1 in $2, so a longer
# name that merely starts with it (`LD_PRELOAD_X`) is not mistaken for musl's
# lookup key.
offsets_of() {
    local needle="$1"
    local file="$2"
    local offset

    while IFS=: read -r offset _; do
        if [[ "$(od -An -tx1 -j "$((offset + ${#needle}))" -N1 "$file" | tr -d ' ')" = "00" ]]; then
            printf '%s\n' "$offset"
        fi
    done < <(LC_ALL=C grep -a -o -b -F -- "$needle" "$file" || true)
}

# Prints the newest semver-named executable in $versionsDir, the version the
# claude wrapper starts.
newest_version() {
    local entry
    local name
    local versions=()

    [[ -d "$versionsDir" ]] || return 0

    for entry in "$versionsDir"/*; do
        [[ -f "$entry" && -x "$entry" ]] || continue
        name="${entry##*/}"
        [[ "$name" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
        versions+=("$name")
    done

    [[ "${#versions[@]}" -gt 0 ]] || return 0
    printf '%s\n' "${versions[@]}" | sort -V | tail -n 1
}

# Keeps the entries of a preload list that exist. Bionic refuses to start a
# program whose LD_PRELOAD names a missing library, so a stale entry (a parked
# value from before termux-exec renamed its library) would fail the check for
# a reason that has nothing to do with the loader.
existing_preloads() {
    local entry
    local entries=()
    local kept=()

    IFS=': ' read -r -a entries <<<"$1"
    for entry in "${entries[@]}"; do
        if [[ -f "$entry" ]]; then
            kept+=("$entry")
        fi
    done

    local IFS=:
    printf '%s' "${kept[*]}"
}

# Runs the newest Claude version the way Claude Code's `grep` does, with
# Termux's preload in place. Returns 0 when there is nothing it can check: no
# installed version, no patchelf to read its interpreter, or an interpreter
# other than this loader, where a failure would say nothing about the patch.
loader_runs_claude() {
    local version
    local bin
    local interpreter
    local preload

    preload="$(existing_preloads "${LD_PRELOAD:-${TERMUX_ETC_LD_PRELOAD:-}}")"
    version="$(newest_version)"
    [[ -n "$version" ]] || return 0
    bin="$versionsDir/$version"

    command -v patchelf >/dev/null 2>&1 || return 0
    interpreter="$(patchelf --print-interpreter "$bin" 2>/dev/null || true)"
    [[ "$interpreter" = "$loader" ]] || return 0

    LD_PRELOAD="$preload" bash -c 'exec -a ugrep "$0" --version' "$bin" >/dev/null 2>&1
}

mapfile -t wanted < <(offsets_of "$WANTED" "$loader")
mapfile -t blind < <(offsets_of "$BLIND" "$loader")

# Already patched: nothing to say on every apply.
if [[ "${#wanted[@]}" -eq 0 && "${#blind[@]}" -eq 1 ]]; then
    exit 0
fi

if [[ "${#wanted[@]}" -ne 1 || "${#blind[@]}" -ne 0 ]]; then
    echo "[$prefix] WARN: '$loader' holds ${#wanted[@]} '$WANTED' and ${#blind[@]} '$BLIND' strings, not one and none; leaving it alone" >&2
    exit 0
fi

dir="$(dirname "$loader")"
patched="$(mktemp "$dir/.ld-musl-patched.XXXXXX")"
original="$(mktemp "$dir/.ld-musl-original.XXXXXX")"
trap 'rm -f "$patched" "$original"' EXIT

cp -p "$loader" "$patched"
cp -p "$loader" "$original"

# The two names share their first nine bytes, so only the last one changes.
printf '%s' "${BLIND: -1}" | dd of="$patched" bs=1 seek="$((wanted[0] + ${#WANTED} - 1))" conv=notrunc status=none

mapfile -t left < <(offsets_of "$WANTED" "$patched")
mapfile -t made < <(offsets_of "$BLIND" "$patched")

if [[ "${#left[@]}" -ne 0 || "${#made[@]}" -ne 1 || "${made[0]}" != "${wanted[0]}" ]] ||
    [[ "$(stat -c %s "$patched")" != "$(stat -c %s "$loader")" ]]; then
    echo "[$prefix] WARN: patching '$loader' did not produce exactly one '$BLIND'; leaving it alone" >&2
    exit 0
fi

mv -f "$patched" "$loader"

if ! loader_runs_claude; then
    mv -f "$original" "$loader"
    echo "[$prefix] WARN: Claude Code did not start through the patched loader; restored the original '$loader'" >&2
    exit 0
fi

echo "[$prefix] made the musl loader ignore LD_PRELOAD: $loader" >&2
