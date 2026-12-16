#!/bin/bash
set -euo pipefail

# Exercises the GVM block of dot_zshenv.tmpl, which decides which Go every shell on the machine
# runs.
#
# The property under test is agreement with gvm itself. gvm exports gvm_go_name together with
# GOROOT, GOPATH and a PATH led by the Go it chose -- `gvm use`, or the default its loader restores
# in every interactive shell -- and every shell started from one inherits them: IDE terminals,
# `make`, scripts, Claude Code's Bash tool. A block that puts another Go first on PATH pairs that
# `go` with the other version's GOROOT, and every build fails:
#   compile: version "go1.27.4" does not match go tool version "go1.27.5"
# The fake `go` below fails a build the same way whenever GOROOT is not its own root, so each case
# builds against the environment the block leaves, and a mismatch cannot pass unnoticed.
#
# CI has no gvm, so the loader is a stand-in: scripts/gvm, scripts/gvm-default and the
# environments/ files are written in the shapes gvm 1.0.22 writes, with the behaviour this block
# meets -- the loader unsets GOROOT, GOPATH and gvm_go_name and sources environments/default, `gvm
# use` sources environments/<name>, a named pkgset puts itself in front of GOPATH, and `gvm use
# system` points GOROOT at the system's Go while gos/system stays empty.
#
# Cases run under zsh, the shell that sources this file in production.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"
ZSHENV_TMPL="$REPO_ROOT/dot_zshenv.tmpl"
ZSHRC_TMPL="$REPO_ROOT/dot_zshrc.tmpl"
EXIT_CODE=0
CASE_INDEX=0

echo "[test-gvm-resolution] testing GVM version selection in dot_zshenv.tmpl..." >&2

if ! command -v zsh >/dev/null 2>&1; then
    echo "[test-gvm-resolution] FAIL: zsh not installed" >&2
    exit 1
fi
ZSH_BIN="$(command -v zsh)"
if ! command -v chezmoi >/dev/null 2>&1; then
    echo "[test-gvm-resolution] FAIL: chezmoi is not on PATH, so dot_zshenv.tmpl cannot be rendered" >&2
    exit 1
fi

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

run_case() {
    local description="$1"
    local expected="$2"
    local actual="$3"

    if [[ "$actual" == "$expected" ]]; then
        echo "[test-gvm-resolution] PASS: $description" >&2
    else
        echo "[test-gvm-resolution] FAIL: $description" >&2
        echo "  expected: '$expected'" >&2
        echo "  actual:   '$actual'" >&2
        EXIT_CODE=1
    fi
}

# The block is taken from the file chezmoi renders, as zsh reads it: from its heading to the
# module-cache pin that follows the non-Android branch. Both checks fail loudly if the block is
# renamed or moved, rather than silently testing nothing.
cat >"$SANDBOX/chezmoi.yaml" <<EOF
sourceDir: "$REPO_ROOT"
data:
  deviceName: "testdevice"
EOF
render() {
    chezmoi execute-template --config "$SANDBOX/chezmoi.yaml" \
        --override-data "{\"chezmoi\":{\"os\":\"$1\"}}" <"$ZSHENV_TMPL"
}
render linux | awk '/^# GVM - Go version manager/ { found = 1 }
                    found && /^# Pin the Go module cache/ { exit }
                    found' >"$SANDBOX/gvm.zsh"
if ! grep -q 'gvm_go_name' "$SANDBOX/gvm.zsh"; then
    echo "[test-gvm-resolution] FAIL: no GVM block that reads gvm_go_name in the Linux render of dot_zshenv.tmpl" >&2
    exit 1
fi

# given the Android render
render android >"$SANDBOX/zshenv-android"
# when / then it carries no GVM block at all: Termux's Go is its own package
if grep -q -E 'GVM_ROOT|gvm_go_name' "$SANDBOX/zshenv-android"; then
    run_case "Android's ~/.zshenv carries no GVM block" "absent" "present"
else
    run_case "Android's ~/.zshenv carries no GVM block" "absent" "absent"
fi

# ~/.zshrc's GoLang section, which loads gvm in interactive shells
awk '/^###### GoLang/ { found = 1; next }
     found && /^###### / { exit }
     found' "$ZSHRC_TMPL" >"$SANDBOX/zshrc-gvm.zsh"
if ! grep -q 'scripts/gvm' "$SANDBOX/zshrc-gvm.zsh" || grep -q '{{' "$SANDBOX/zshrc-gvm.zsh"; then
    echo "[test-gvm-resolution] FAIL: dot_zshrc.tmpl's GoLang section no longer loads gvm, or now holds template directives" >&2
    exit 1
fi

# What a shell runs: the version of the `go` first on PATH, GOROOT, GOPATH, and whether a build
# goes through. Paths are printed under the case's home, which the callers shorten to `~`.
cat >"$SANDBOX/report.zsh" <<'EOF'
_report_go="none"
_report_build="n/a"
if whence -p go >/dev/null; then
    _report_go="$(go version)"
    _report_go="${${_report_go#go version }%% *}"
    if go build 2>/dev/null; then _report_build="ok"; else _report_build="fail"; fi
fi
print -r -- "go=$_report_go root=${GOROOT-unset} gopath=${GOPATH-unset} build=$_report_build"
EOF
# A shell started from another: ~/.zshenv's block, then the report
printf 'source %q\nsource %q\n' "$SANDBOX/gvm.zsh" "$SANDBOX/report.zsh" >"$SANDBOX/child.zsh"
# An interactive shell started from another: ~/.zshenv's block, ~/.zshrc's gvm, then the report
printf 'source %q\nsource %q\nsource %q\n' \
    "$SANDBOX/gvm.zsh" "$SANDBOX/zshrc-gvm.zsh" "$SANDBOX/report.zsh" >"$SANDBOX/child-interactive.zsh"

# Writes a fake `go` for one version: `go version` answers whatever GOROOT says, as the real one
# does, and `go build` fails as the real compiler does when GOROOT is not this go's own root.
write_fake_go() {
    local file="$1"
    local version="$2"
    cat >"$file" <<EOF
#!$BASH
own="\$(cd "\$(dirname "\$0")/.." && pwd -P)"
case "\$1" in
    version) echo "go version $version linux/amd64" ;;
    build)
        if [[ -n "\${GOROOT:-}" ]]; then
            root="\$(cd "\$GOROOT" 2>/dev/null && pwd -P)" || root="\$GOROOT"
            if [[ "\$root" != "\$own" ]]; then
                echo "compile: version \"\${GOROOT##*/}\" does not match go tool version \"$version\"" >&2
                exit 1
            fi
        fi
        ;;
esac
EOF
    chmod +x "$file"
}

# Writes environments/<version> in the shape `gvm install` does
write_environment() {
    local root="$1"
    local version="$2"
    cat >"$root/environments/$version" <<EOF
export GVM_ROOT; GVM_ROOT="$root"
export gvm_go_name; gvm_go_name="$version"
export gvm_pkgset_name; gvm_pkgset_name="global"
export GOROOT; GOROOT="\$GVM_ROOT/gos/$version"
export GOPATH; GOPATH="\$GVM_ROOT/pkgsets/$version/global"
export GVM_OVERLAY_PREFIX; GVM_OVERLAY_PREFIX="\${GVM_ROOT}/pkgsets/$version/global/overlay"
export PATH; PATH="\${GVM_ROOT}/pkgsets/$version/global/bin:\${GVM_ROOT}/gos/$version/bin:\${GVM_OVERLAY_PREFIX}/bin:\${GVM_ROOT}/bin:\${PATH}"
EOF
}

# Writes environments/<version>@<pkgset> in the shape `gvm pkgset create` does: the version's
# environment, then the pkgset in front of GOPATH and PATH
write_pkgset_environment() {
    local root="$1"
    local version="$2"
    local pkgset="$3"
    mkdir -p "$root/pkgsets/$version/$pkgset/bin" "$root/pkgsets/$version/$pkgset/overlay/bin"
    {
        cat "$root/environments/$version"
        echo "export gvm_pkgset_name=\"$pkgset\""
        echo "export GOPATH; GOPATH=\"$root/pkgsets/$version/$pkgset:\$GOPATH\""
        echo "export PATH; PATH=\"$root/pkgsets/$version/$pkgset/bin:\$PATH\""
    } >"$root/environments/$version@$pkgset"
}

# Builds a fake gvm root with a loader: `make_gvm <case-home> <default> <version>...`, the default
# empty for none
make_gvm() {
    local home="$1"
    local default="$2"
    shift 2
    local root="$home/.gvm"
    local version
    mkdir -p "$root/bin" "$root/scripts" "$root/environments" "$root/gos/system" "$root/pkgsets/system/global/bin"
    for version in "$@"; do
        mkdir -p "$root/gos/$version/bin" "$root/pkgsets/$version/global/bin" "$root/pkgsets/$version/global/overlay/bin"
        write_fake_go "$root/gos/$version/bin/go" "$version"
        write_environment "$root" "$version"
    done
    if [[ -n "$default" ]]; then
        cp "$root/environments/$default" "$root/environments/default"
    fi
    printf 'export GVM_ROOT=%s\n. $GVM_ROOT/scripts/gvm-default\n' "$root" >"$root/scripts/gvm"
    cat >"$root/scripts/gvm-default" <<'EOF'
unset GOROOT
unset GOARCH
unset GOOS
unset GOPATH
unset GOBIN

unset gvm_go_name
unset gvm_pkgset_name

export PATH="$GVM_ROOT/bin:$PATH"
[ -f "$GVM_ROOT/environments/default" ] && . "$GVM_ROOT/environments/default"
# gvm's command, cut down to what the cases drive: `use` sources the version's environment, as
# scripts/env/use does, and `list` marks gvm_go_name, as scripts/list does
gvm() {
    case "$1" in
        use) . "$GVM_ROOT/environments/$2" ;;
        list)
            for _gvm_version in $(command ls -1 "$GVM_ROOT/gos"); do
                if [ "$_gvm_version" = "$gvm_go_name" ]; then echo "=> $_gvm_version"; else echo "   $_gvm_version"; fi
            done
            ;;
    esac
}
EOF
}

# The variables a shell inherits from one where gvm sourced <environment>: `inherit_from <case-home>
# <environment>`, one NAME=value per line
inherit_from() {
    env -i HOME="$1" PATH="$SYSTEM_PATH" "$BASH" -c '
        . "$1"
        for name in GVM_ROOT gvm_go_name gvm_pkgset_name GOROOT GOPATH PATH; do
            printf "%s=%s\n" "$name" "${!name}"
        done' _ "$1/.gvm/environments/$2"
}

# Runs a non-interactive zsh with HOME in the sandbox, nothing else of this machine's environment
# but SYSTEM_PATH, and the given NAME=value pairs (a later one replaces an earlier one), and prints
# what it runs: `resolve <case-home> [NAME=value...]`
resolve() {
    local home="$1"
    shift
    env -i HOME="$home" PATH="$SYSTEM_PATH" "$@" "$ZSH_BIN" -f "$SANDBOX/child.zsh" 2>&1 | sed "s|$home|~|g"
}

# Runs an interactive zsh the same way: ~/.zshenv's block, then ~/.zshrc's gvm, then the commands
interactive() {
    local home="$1"
    local commands="$2"
    shift 2
    env -i HOME="$home" PATH="$SYSTEM_PATH" "$@" "$ZSH_BIN" -f -i -c "
        source '$SANDBOX/gvm.zsh'
        source '$SANDBOX/zshrc-gvm.zsh'
        $commands
    " 2>&1 | sed "s|$home|~|g"
}

# Returns through the global $HOME_DIR rather than stdout: a command substitution would run the
# counter in a subshell, so every case would be handed the same directory.
new_home() {
    CASE_INDEX=$((CASE_INDEX + 1))
    HOME_DIR="$SANDBOX/home-$CASE_INDEX"
    mkdir -p "$HOME_DIR"
}

# given three installed versions and nothing inherited from gvm: an IDE, a systemd unit
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.25.0 go1.26.0 go1.27.0
# when / then the newest is used, and no GOROOT is exported for it
run_case "uses the newest installed version when no gvm selection is inherited" \
    "go=go1.27.0 root=unset gopath=~/.gvm/pkgsets/go1.27.0/global build=ok" \
    "$(resolve "$HOME_DIR")"

# given a shell started from one where gvm's default, older than the newest, is selected
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.25.0 go1.26.0 go1.27.0
mapfile -t inherited < <(inherit_from "$HOME_DIR" default)
# when / then that default is kept, with its own GOROOT, instead of the newest under it
run_case "keeps gvm's default when it is older than the newest installed version" \
    "go=go1.26.0 root=~/.gvm/gos/go1.26.0 gopath=~/.gvm/pkgsets/go1.26.0/global build=ok" \
    "$(resolve "$HOME_DIR" "${inherited[@]}")"

# given a shell started from one that ran `gvm use` for a third version and a named pkgset
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.25.0 go1.26.0 go1.27.0
write_pkgset_environment "$HOME_DIR/.gvm" go1.25.0 work
mapfile -t inherited < <(inherit_from "$HOME_DIR" go1.25.0@work)
# when / then that version and gvm's GOPATH list, the pkgset before its global one, are kept
run_case "follows a gvm use selection with a named pkgset, keeping gvm's GOPATH list" \
    "go=go1.25.0 root=~/.gvm/gos/go1.25.0 gopath=~/.gvm/pkgsets/go1.25.0/work:~/.gvm/pkgsets/go1.25.0/global build=ok" \
    "$(resolve "$HOME_DIR" "${inherited[@]}")"

# given a selection of a named pkgset that has since been deleted
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.25.0 go1.26.0 go1.27.0
write_pkgset_environment "$HOME_DIR/.gvm" go1.25.0 gone
mapfile -t inherited < <(inherit_from "$HOME_DIR" go1.25.0@gone)
rm -rf "$HOME_DIR/.gvm/pkgsets/go1.25.0/gone"
# when / then the version stays and its global pkgset takes the deleted one's place
run_case "falls back to the version's global pkgset when the selected one is gone" \
    "go=go1.25.0 root=~/.gvm/gos/go1.25.0 gopath=~/.gvm/pkgsets/go1.25.0/global build=ok" \
    "$(resolve "$HOME_DIR" "${inherited[@]}")"

# given a selection of a version that has since been uninstalled, its GOROOT gone with it
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.20.0 go1.25.0 go1.26.0 go1.27.0
mapfile -t inherited < <(inherit_from "$HOME_DIR" go1.20.0)
rm -rf "$HOME_DIR/.gvm/gos/go1.20.0" "$HOME_DIR/.gvm/pkgsets/go1.20.0"
# when / then the newest is used and the dangling GOROOT is unset
run_case "uses the newest version and drops GOROOT when the selected version is uninstalled" \
    "go=go1.27.0 root=unset gopath=~/.gvm/pkgsets/go1.27.0/global build=ok" \
    "$(resolve "$HOME_DIR" "${inherited[@]}")"

# given a selection whose GOROOT names another installed version than gvm_go_name
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.25.0 go1.26.0 go1.27.0
mapfile -t inherited < <(inherit_from "$HOME_DIR" go1.26.0)
# when / then gvm_go_name's version runs, and the contradicting GOROOT is unset
run_case "unsets a GOROOT that contradicts gvm_go_name and runs gvm_go_name's version" \
    "go=go1.26.0 root=unset gopath=~/.gvm/pkgsets/go1.26.0/global build=ok" \
    "$(resolve "$HOME_DIR" "${inherited[@]}" GOROOT="$HOME_DIR/.gvm/gos/go1.25.0")"

# given `gvm use system`: gos/system is empty, and gvm points GOROOT at the system's Go
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.26.0 go1.27.0
mkdir -p "$HOME_DIR/system-go/bin"
write_fake_go "$HOME_DIR/system-go/bin/go" go1.24.0
cat >"$HOME_DIR/.gvm/environments/system" <<EOF
export GVM_ROOT; GVM_ROOT="$HOME_DIR/.gvm"
export gvm_go_name; gvm_go_name="system"
export gvm_pkgset_name; gvm_pkgset_name="global"
export GOROOT; GOROOT="$HOME_DIR/system-go"
export GOPATH; GOPATH="$HOME_DIR/.gvm/pkgsets/system/global"
export PATH; PATH="$HOME_DIR/.gvm/pkgsets/system/global/bin:$HOME_DIR/system-go/bin:$HOME_DIR/.gvm/bin:\$PATH"
EOF
mapfile -t inherited < <(inherit_from "$HOME_DIR" system)
# when / then the system's Go is kept, with its GOROOT
run_case "follows gvm use system to the Go GOROOT names" \
    "go=go1.24.0 root=~/system-go gopath=~/.gvm/pkgsets/system/global build=ok" \
    "$(resolve "$HOME_DIR" "${inherited[@]}")"

# given a system selection that lost its GOROOT
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.26.0 go1.27.0
# when / then nothing names the system's Go, so the newest is used
run_case "uses the newest version for a system selection without GOROOT" \
    "go=go1.27.0 root=unset gopath=~/.gvm/pkgsets/go1.27.0/global build=ok" \
    "$(resolve "$HOME_DIR" gvm_go_name=system gvm_pkgset_name=global)"

# given a GOROOT inherited without any gvm selection, naming the newest version
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.26.0 go1.27.0
# when / then it is left alone, since it names the go put first on PATH
run_case "keeps an inherited GOROOT that names the newest version" \
    "go=go1.27.0 root=~/.gvm/gos/go1.27.0 gopath=~/.gvm/pkgsets/go1.27.0/global build=ok" \
    "$(resolve "$HOME_DIR" GOROOT="$HOME_DIR/.gvm/gos/go1.27.0")"

# given a GOROOT inherited without any gvm selection, naming another version
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.26.0 go1.27.0
# when / then it is unset, so the newest runs with its own root
run_case "unsets an inherited GOROOT that names another version than the newest" \
    "go=go1.27.0 root=unset gopath=~/.gvm/pkgsets/go1.27.0/global build=ok" \
    "$(resolve "$HOME_DIR" GOROOT="$HOME_DIR/.gvm/gos/go1.26.0")"

# given a machine without gvm and a GOROOT set by someone else
new_home
mkdir -p "$HOME_DIR/elsewhere"
# when / then the block touches nothing: PATH, GOROOT and GOPATH stay as inherited (compared as
# such, since the host may have a Go of its own on SYSTEM_PATH -- CI's runner does)
run_case "leaves PATH, GOROOT and GOPATH alone on a machine without gvm" \
    "PATH=$SYSTEM_PATH GOROOT=$HOME_DIR/elsewhere GOPATH=unset" \
    "$(env -i HOME="$HOME_DIR" PATH="$SYSTEM_PATH" GOROOT="$HOME_DIR/elsewhere" "$ZSH_BIN" -f -c \
        "source '$SANDBOX/gvm.zsh'; print -r -- \"PATH=\$PATH GOROOT=\${GOROOT-unset} GOPATH=\${GOPATH-unset}\"")"

# given an interactive shell, where ~/.zshrc loads gvm after this block
new_home
make_gvm "$HOME_DIR" go1.26.0 go1.25.0 go1.26.0 go1.27.0
# when / then gvm's default is what it runs, and `gvm list` marks it
run_case "an interactive shell runs gvm's default and gvm list marks it" \
    "$(printf '%s\n%s' "go=go1.26.0 root=~/.gvm/gos/go1.26.0 gopath=~/.gvm/pkgsets/go1.26.0/global build=ok" "=> go1.26.0")" \
    "$(interactive "$HOME_DIR" "source '$SANDBOX/report.zsh'; gvm list | grep '=>'")"
# when / then `gvm use` switches it, and `gvm list` marks the new version
run_case "gvm use switches an interactive shell and gvm list marks the new version" \
    "$(printf '%s\n%s' "go=go1.25.0 root=~/.gvm/gos/go1.25.0 gopath=~/.gvm/pkgsets/go1.25.0/global build=ok" "=> go1.25.0")" \
    "$(interactive "$HOME_DIR" "gvm use go1.25.0; source '$SANDBOX/report.zsh'; gvm list | grep '=>'")"
# when / then a script that shell starts runs the version gvm use selected
run_case "a non-interactive zsh started after gvm use runs the version it selected" \
    "go=go1.25.0 root=~/.gvm/gos/go1.25.0 gopath=~/.gvm/pkgsets/go1.25.0/global build=ok" \
    "$(interactive "$HOME_DIR" "gvm use go1.25.0; '$ZSH_BIN' -f '$SANDBOX/child.zsh'")"
# when / then an interactive zsh started from it loads gvm's default again, as gvm always has
run_case "an interactive zsh started after gvm use returns to gvm's default" \
    "go=go1.26.0 root=~/.gvm/gos/go1.26.0 gopath=~/.gvm/pkgsets/go1.26.0/global build=ok" \
    "$(interactive "$HOME_DIR" "gvm use go1.25.0; '$ZSH_BIN' -f -i '$SANDBOX/child-interactive.zsh'")"

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-gvm-resolution] all cases passed" >&2
fi

exit $EXIT_CODE
