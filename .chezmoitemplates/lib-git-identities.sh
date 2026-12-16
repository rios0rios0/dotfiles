# shellcheck shell=bash
#
# write_git_identity <alias>: writes the git identity it reads on stdin -- the config
# .chezmoitemplates/lib-git-identities.tmpl renders for one ssh: entry of this device's 1Password
# note -- to ~/.config/git/identities/<alias>, which dot_gitconfig.tmpl includes for every workspace
# named <alias>. write_git_remotes <alias>: writes the remote rewrites it reads on stdin -- the
# remotes the library renders for that entry on WSL and Android -- to ~/.config/git/remotes/<alias>,
# which dot_gitconfig.tmpl includes for the same workspaces, deepest first.
# prune_git_identities <alias>... and prune_git_remotes <alias>...: delete every file of that kind
# this library wrote that is not among <alias>..., so a key taken off the note stops being an
# identity on the next apply. run_after_linux-003-write-git-identities.sh.tmpl and
# run_after_android-002-write-git-identities.sh.tmpl both pull this in. See "Git Identities per
# Workspace" in AGENTS.md.
#
# Each file starts with GIT_IDENTITY_MARKER, and a prune deletes nothing else: a file without it is
# somebody's own, which a repository can include as well. A file is staged beside its target and
# renamed over it, so git never reads half of one, and a file already in place is left alone, so an
# apply with nothing to change says nothing. `mv -T` fails on a directory at the target instead of
# moving the file into it.

GIT_IDENTITIES_DIR="$HOME/.config/git/identities"
GIT_REMOTES_DIR="$HOME/.config/git/remotes"
GIT_IDENTITY_MARKER="# Written by chezmoi from this device's 1Password note; edits here are overwritten."

# _write_git_file <dir> <what> <alias>: writes stdin, after the marker, to <dir>/<alias>; <what>
# names the file in messages ("the identity").
_write_git_file() {
    local dir="$1" what="$2" alias="$3" target staged
    target="$dir/$alias"
    if ! mkdir -p "$dir" || ! staged="$(mktemp "$dir/.$alias.XXXXXX")"; then
        echo "[git-identities] ERROR: could not stage $what \"$alias\" in $dir" >&2
        return 1
    fi
    if ! { printf '%s\n' "$GIT_IDENTITY_MARKER" && cat; } >"$staged"; then
        rm -f "$staged"
        echo "[git-identities] ERROR: could not stage $what \"$alias\" beside $target" >&2
        return 1
    fi
    if [[ -f "$target" ]] && cmp -s "$staged" "$target"; then
        rm -f "$staged"
        return 0
    fi
    chmod 0644 "$staged"
    if ! command mv -fT "$staged" "$target"; then
        rm -f "$staged"
        echo "[git-identities] ERROR: could not move $what \"$alias\" into place at $target" >&2
        return 1
    fi
    echo "[git-identities] wrote $what \"$alias\" to $target" >&2
}

# _prune_git_files <dir> <what> <alias>...: deletes every file in <dir> that starts with the marker
# and is not named after one of <alias>...
_prune_git_files() {
    local dir="$1" what="$2" file name keep first
    shift 2
    [[ -d "$dir" ]] || return 0
    for file in "$dir"/*; do
        [[ -f "$file" && ! -L "$file" ]] || continue
        name="${file##*/}"
        for keep in "$@"; do
            [[ "$name" == "$keep" ]] && continue 2
        done
        first=""
        IFS= read -r first <"$file" || true
        [[ "$first" == "$GIT_IDENTITY_MARKER" ]] || continue
        if ! rm -f "$file"; then
            echo "[git-identities] ERROR: could not remove $what \"$name\" at $file" >&2
            return 1
        fi
        echo "[git-identities] removed $what \"$name\": the device note no longer has it" >&2
    done
}

write_git_identity() { _write_git_file "$GIT_IDENTITIES_DIR" "the identity" "$1"; }
write_git_remotes() { _write_git_file "$GIT_REMOTES_DIR" "the remote rewrites of" "$1"; }
prune_git_identities() { _prune_git_files "$GIT_IDENTITIES_DIR" "the identity" "$@"; }
prune_git_remotes() { _prune_git_files "$GIT_REMOTES_DIR" "the remote rewrites of" "$@"; }
