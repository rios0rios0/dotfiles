#!/bin/bash
set -euo pipefail

# Tests post-quantum SSH on Windows and WSL. Covers the KexAlgorithms removal list dot_ssh/config.tmpl
# renders for Windows and Android -- in every GitHub, gist, GitLab and Bitbucket block, in no Azure
# DevOps block and no PEM host, and what OpenSSH makes of it: the post-quantum exchanges alone --
# the SSH client dot_gitconfig.tmpl names on each platform, which real git still runs from a user
# folder holding a space and an apostrophe, the line that runs windows-005-install-openssh again
# when ssh.exe appears or goes, and run_before_linux-006-link-openssh, which links
# ~/.local/bin/ssh.exe and ssh-add.exe to Win32-OpenSSH on WSL: rendered on WSL alone, a warning
# and no change while the install is missing, the links once it exists (on the next run, with
# nothing edited), silence once they are right, a stale link replaced, a file kept, the links ahead
# of Windows' own client on PATH and run by the ssh wrapper, and chezmoi neither managing nor
# removing them. The installer itself runs under pwsh, in test-install-openssh-windows.ps1.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MOCK_OP="$REPO_ROOT/.github/ci/fixtures/mock-op.sh"
SSH_CONFIG="$REPO_ROOT/dot_ssh/config.tmpl"
GITCONFIG="$REPO_ROOT/dot_gitconfig.tmpl"
INSTALLER="$REPO_ROOT/.chezmoiscripts/run_onchange_before_windows-005-install-openssh.ps1.tmpl"
LINKER="$REPO_ROOT/.chezmoiscripts/run_before_linux-006-link-openssh.sh.tmpl"
SSH_WRAPPER="$REPO_ROOT/dot_local/bin/executable_ssh"
EXIT_CODE=0
# The removal list: it drops every classical exchange and keeps what is left of OpenSSH's defaults.
PQ_ONLY='-*curve25519*,ecdh-*,diffie-hellman-*'

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=lib-system-path.sh
source "$(dirname "$0")/lib-system-path.sh"

echo "[test-openssh] testing post-quantum SSH on Windows and WSL..." >&2

pass() { echo "[test-openssh] PASS: $1" >&2; }
fail() { echo "[test-openssh] FAIL: $1" >&2; EXIT_CODE=1; }

if ! command -v chezmoi >/dev/null 2>&1; then
    echo "[test-openssh] FAIL: chezmoi is not on PATH, so nothing can be rendered" >&2
    exit 1
fi

# A config of its own, naming this checkout as the source and the mock 1Password, whose device note
# lists two SSH keys and two PEM hosts.
cat >"$TMP/chezmoi.yaml" <<EOF
sourceDir: "$REPO_ROOT"
onePassword:
  command: "$MOCK_OP"
data:
  deviceName: "testdevice"
EOF

# What each platform overrides in chezmoi's data. The kernel is a literal, so the host that runs
# this suite decides nothing.
declare -A DATA=(
    [wsl]='{"chezmoi":{"os":"linux","kernel":{"osrelease":"6.18.33.2-microsoft-standard-WSL2","ostype":"Linux","version":"#1 SMP"}}}'
    [metal]='{"chezmoi":{"os":"linux","kernel":{"osrelease":"6.11.0-generic","ostype":"Linux","version":"#1 SMP"}}}'
    [android]='{"chezmoi":{"os":"android","kernel":{"osrelease":"5.15.0-android13","ostype":"Linux","version":"#1 SMP"}}}'
    [windows]='{"chezmoi":{"os":"windows"}}'
)

# render <platform> <template>: the template rendered for the platform.
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "${DATA[$1]}" <"$2"
}

# --- The SSH config -----------------------------------------------------------------------------

# The KexAlgorithms each kind of Host block must carry: the removal list for the hosts that offer
# ML-KEM, none for Azure DevOps, which offers only classical exchanges.
declare -A WANT_KEX=(
    [github.com]="$PQ_ONLY"
    [gist.github.com]="$PQ_ONLY"
    [gitlab.com]="$PQ_ONLY"
    [bitbucket.org]="$PQ_ONLY"
    [dev.azure.com]="none"
    [visualstudio.com]="none"
)

for platform in windows android; do
    # given the device note's two SSH keys and two PEM hosts
    # when
    if ! render "$platform" "$SSH_CONFIG" >"$TMP/ssh-config-$platform" 2>"$TMP/render-err"; then
        fail "$platform: the SSH config does not render: $(cat "$TMP/render-err")"
        continue
    fi

    # then every Host block of the VCS section carries what its kind must, and every kind renders
    declare -A seen=()
    while read -r host kex; do
        kind="${host%%-*}"
        want="${WANT_KEX[$kind]:-unexpected}"
        seen[$kind]=1
        [[ "$kex" == "$want" ]] || fail "$platform: Host $host has KexAlgorithms '$kex', not '$want'"
    done < <(awk '
        /^###### PEM/ { exit }
        /^Host / { if (host != "") print host, kex; host = $2; kex = "none"; next }
        host != "" && $1 == "KexAlgorithms" { kex = $2 }
        END { if (host != "") print host, kex }
    ' "$TMP/ssh-config-$platform")
    for kind in "${!WANT_KEX[@]}"; do
        [[ -n "${seen[$kind]:-}" ]] || fail "$platform: no Host $kind-<alias> block rendered"
    done
    unset seen
    if grep -q 'KexAlgorithms' < <(sed -n '/^###### PEM/,$p' "$TMP/ssh-config-$platform"); then
        fail "$platform: a PEM host must keep OpenSSH's default key exchanges"
    fi
done
pass "Windows' and Android's SSH configs drop the classical exchanges for GitHub, gists, GitLab and Bitbucket, and not for Azure DevOps or the PEM hosts"

# What OpenSSH makes of the list, through `ssh -G`, which connects nowhere: the post-quantum hybrids
# among its defaults and nothing else, where a host without the line keeps every default. A list
# naming the algorithms instead would make an OpenSSH that lacks one of them (Windows' 9.5 lacks
# ML-KEM) reject the whole file. The system's ssh, never ~/.local/bin's wrapper of Windows' ssh.exe.
ssh_bin="$(PATH="$SYSTEM_PATH" command -v ssh || true)"
if [[ -z "$ssh_bin" ]]; then
    echo "[test-openssh] SKIP: no OpenSSH client on $SYSTEM_PATH, so the list is not evaluated" >&2
else
    # given
    printf 'Host pq\n  KexAlgorithms %s\nHost classical\n' "$PQ_ONLY" >"$TMP/kex-config"
    # when
    kex_of() { "$ssh_bin" -F "$TMP/kex-config" -G "$1" </dev/null 2>/dev/null | awk '$1 == "kexalgorithms" { print $2 }'; }
    defaults="$(kex_of classical)"
    left="$(kex_of pq)"
    hybrids="$(tr ',' '\n' <<<"$defaults" | grep -E '^(mlkem|sntrup)' | paste -sd, - || true)"
    # then
    if [[ -z "$hybrids" ]]; then
        echo "[test-openssh] SKIP: $("$ssh_bin" -V 2>&1) has no post-quantum exchange among its defaults ($defaults)" >&2
    elif [[ "$left" == "$hybrids" ]]; then
        pass "$("$ssh_bin" -V 2>&1) keeps only its post-quantum exchanges, $left"
    else
        fail "$("$ssh_bin" -V 2>&1) keeps '$left' of '$defaults', not just its post-quantum '$hybrids'"
    fi
fi

# --- The client git runs ------------------------------------------------------------------------

# ssh_command <platform> [LOCALAPPDATA]: core.sshCommand in the platform's gitconfig.
ssh_command() {
    local platform="$1" local_app_data="${2:-}" rendered
    rendered="$(LOCALAPPDATA="$local_app_data" render "$platform" "$GITCONFIG" 2>"$TMP/render-err")" || {
        echo "render failed: $(cat "$TMP/render-err")"
        return
    }
    sed -n 's/^    sshCommand = "\(.*\)"$/\1/p' <<<"$rendered"
}

# given Windows' %LOCALAPPDATA%, with its backslashes
# when / then
declare -A WANT_SSH_COMMAND=(
    [windows]="C:/Users/Test/AppData/Local/Programs/OpenSSH/ssh.exe"
    [wsl]="ssh.exe"
    [metal]="ssh"
    [android]="ssh"
)
for platform in "${!WANT_SSH_COMMAND[@]}"; do
    got="$(ssh_command "$platform" 'C:\Users\Test\AppData\Local')"
    [[ "$got" == "${WANT_SSH_COMMAND[$platform]}" ]] ||
        fail "$platform: git runs '$got', not '${WANT_SSH_COMMAND[$platform]}'"
done
pass "git runs Win32-OpenSSH's ssh.exe from %LOCALAPPDATA% on Windows, ssh.exe on WSL, and ssh elsewhere"

# given a user folder whose name holds a space and an apostrophe -- a Linux folder here, since the
# template only turns backslashes into slashes -- with a stand-in ssh.exe that records what it got
odd="$TMP/Jane O'Neil Doe/AppData/Local"
mkdir -p "$odd/Programs/OpenSSH" "$TMP/git-home" "$TMP/git-cwd"
cat >"$odd/Programs/OpenSSH/ssh.exe" <<EOF
#!$BASH
printf '%s\n' "\$@" >"$TMP/ssh-args"
exit 1
EOF
chmod +x "$odd/Programs/OpenSSH/ssh.exe"
# when git connects with the gitconfig rendered for Windows there, as git for Windows does: through
# a shell, which takes the command line apart
if LOCALAPPDATA="$odd" render windows "$GITCONFIG" >"$TMP/gitconfig-odd" 2>"$TMP/render-err"; then
    (cd "$TMP/git-cwd" && env -u GIT_SSH_COMMAND -u GIT_SSH HOME="$TMP/git-home" GIT_CONFIG_NOSYSTEM=1 \
        GIT_CONFIG_GLOBAL="$TMP/gitconfig-odd" PATH="$SYSTEM_PATH" git ls-remote 'git@github.com-test:owner/repo.git' \
        >/dev/null 2>&1) || true
    # then the stand-in ran, for the host git was asked for
    if [[ -f "$TMP/ssh-args" ]] && grep -qx 'git@github.com-test' "$TMP/ssh-args"; then
        pass "a user folder with a space and an apostrophe still runs its ssh.exe: the gitconfig quotes it for the shell"
    else
        fail "git did not run $odd/Programs/OpenSSH/ssh.exe: the gitconfig has $(grep 'sshCommand' "$TMP/gitconfig-odd")"
    fi
else
    fail "the gitconfig does not render for a user folder with a space and an apostrophe: $(cat "$TMP/render-err")"
fi

# --- The installer's state line -----------------------------------------------------------------

# given a %LOCALAPPDATA% without the install, and then with it
mkdir -p "$TMP/local-app-data"
# when
LOCALAPPDATA="$TMP/local-app-data" render windows "$INSTALLER" >"$TMP/installer-missing.ps1"
mkdir -p "$TMP/local-app-data/Programs/OpenSSH"
: >"$TMP/local-app-data/Programs/OpenSSH/ssh.exe"
LOCALAPPDATA="$TMP/local-app-data" render windows "$INSTALLER" >"$TMP/installer-present.ps1"
env -u LOCALAPPDATA chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "${DATA[windows]}" \
    <"$INSTALLER" >"$TMP/installer-unset.ps1"
# then the scripts differ in that line alone, so chezmoi runs the installer again exactly when the
# install appears or goes
changed="$(diff "$TMP/installer-missing.ps1" "$TMP/installer-present.ps1" | grep -E '^[<>]' || true)"
if [[ "$changed" == $'< #   installed: no\n> #   installed: yes' ]] &&
    grep -qx '#   installed: no' "$TMP/installer-unset.ps1" &&
    ! grep -qF -e '{{' -e '}}' "$TMP/installer-present.ps1"; then
    pass "the installer renders whether ssh.exe is installed, and nothing else changes with it"
else
    fail "the installer's state line does not follow the install: $changed"
fi

# --- The WSL links ------------------------------------------------------------------------------

for platform in metal android windows; do
    # given / when
    rendered="$(render "$platform" "$LINKER" 2>&1)" || fail "$platform: the linker does not render: $rendered"
    # then
    [[ -z "${rendered//[[:space:]]/}" ]] || fail "$platform: the linker must render to nothing, which chezmoi never runs"
done
if ! render wsl "$LINKER" >"$TMP/linker.sh" 2>"$TMP/render-err"; then
    fail "wsl: the linker does not render: $(cat "$TMP/render-err")"
elif [[ "$(head -n 1 "$TMP/linker.sh")" != "#!/bin/bash" ]]; then
    fail "wsl: the linker must start with its shebang: $(head -n 1 "$TMP/linker.sh")"
else
    pass "the linker renders on WSL alone, starting with its shebang"
fi

# Windows' side: cmd.exe answers %NAME% from FAKE_WIN_<NAME>, as Windows does, with CRLF; wslpath
# maps C:\ under $FAKE_C. Both shadow the real ones on a WSL machine. A fake client in Windows' own
# folder and one in the install print which they are.
mkdir -p "$TMP/stub"
cat >"$TMP/stub/cmd.exe" <<'STUB_CMD'
#!/bin/bash
for arg in "$@"; do
    if [[ "$arg" =~ ^echo\ %([A-Za-z]+)%$ ]]; then
        var="FAKE_WIN_${BASH_REMATCH[1]}"
        printf '%s\r\n' "${!var:-%${BASH_REMATCH[1]}%}"
        exit 0
    fi
done
exit 1
STUB_CMD
cat >"$TMP/stub/wslpath" <<'STUB_WSLPATH'
#!/bin/bash
path="${@: -1}"
path="${path//\\//}"
printf '%s\n' "${FAKE_C:?}/${path#C:/}"
STUB_WSLPATH
chmod +x "$TMP/stub/cmd.exe" "$TMP/stub/wslpath"

# fake_client <path> <name>: a program that prints its name and its arguments.
fake_client() {
    mkdir -p "$(dirname "$1")"
    printf '#!%s\necho "%s $*"\n' "$BASH" "$2" >"$1"
    chmod +x "$1"
}

# A case's own home and C: drive. install_openssh puts the fake release in its %LOCALAPPDATA%.
new_case() {
    CASE="$TMP/case-$1"
    mkdir -p "$CASE/home" "$CASE/c/Users/Test/AppData/Local"
    fake_client "$CASE/c/WINDOWS/System32/OpenSSH/ssh.exe" "inbox-ssh"
    INSTALL="$CASE/c/Users/Test/AppData/Local/Programs/OpenSSH"
}
install_openssh() {
    fake_client "$INSTALL/ssh.exe" "win32-openssh-ssh"
    fake_client "$INSTALL/ssh-add.exe" "win32-openssh-ssh-add"
}
run_linker() {
    local status=0
    HOME="$CASE/home" PATH="$TMP/stub:$SYSTEM_PATH" FAKE_C="$CASE/c" \
        FAKE_WIN_LOCALAPPDATA="${FAKE_WIN_LOCALAPPDATA-C:\\Users\\Test\\AppData\\Local}" \
        bash "$TMP/linker.sh" >"$CASE/out" 2>&1 || status=$?
    echo "$status" >"$CASE/rc"
}
rc() { cat "$CASE/rc"; }
out() { cat "$CASE/out"; }
link_of() { readlink "$CASE/home/.local/bin/$1" 2>/dev/null || true; }

# given no install on Windows yet
new_case missing
# when
run_linker
# then
if [[ "$(rc)" == 0 && ! -e "$CASE/home/.local/bin" ]] &&
    grep -qF '[openssh-link] WARN: Win32-OpenSSH is not installed in' "$CASE/out"; then
    pass "a missing install warns and changes nothing"
else
    fail "a missing install must warn, exit 0 and link nothing: rc $(rc), $(out)"
fi

# given the install a later Windows apply made
install_openssh
# when the next apply runs the same script, nothing edited
run_linker
# then
if [[ "$(rc)" == 0 && "$(link_of ssh.exe)" == "$INSTALL/ssh.exe" && "$(link_of ssh-add.exe)" == "$INSTALL/ssh-add.exe" ]] &&
    grep -qF "[openssh-link] linked $CASE/home/.local/bin/ssh.exe to $INSTALL/ssh.exe" "$CASE/out"; then
    pass "the next run after the install links ssh.exe and ssh-add.exe to it"
else
    fail "the install must be linked on the next run: rc $(rc), ssh.exe -> $(link_of ssh.exe), $(out)"
fi

# given the links in place
# when
run_linker
# then
if [[ "$(rc)" == 0 && ! -s "$CASE/out" && "$(link_of ssh.exe)" == "$INSTALL/ssh.exe" ]]; then
    pass "links already in place are left alone without a word"
else
    fail "links already in place must be left alone silently: rc $(rc), $(out)"
fi

# given the links, ahead of Windows' own folder on PATH
bin="$CASE/home/.local/bin"
inbox="$CASE/c/WINDOWS/System32/OpenSSH"
# when git's `ssh.exe` and the ssh wrapper resolve
resolved="$(PATH="$bin:$inbox:$SYSTEM_PATH" command -v ssh.exe)"
wrapped="$(PATH="$bin:$inbox:$SYSTEM_PATH" bash "$SSH_WRAPPER" -T git@github.com-test)"
# then
if [[ "$resolved" == "$bin/ssh.exe" && "$wrapped" == "win32-openssh-ssh -T git@github.com-test" ]]; then
    pass "ssh.exe and the ssh wrapper run Win32-OpenSSH, not Windows' own client"
else
    fail "ssh.exe must resolve to the link and the wrapper run it: $resolved, '$wrapped'"
fi

# given links to an install that is no longer there, as after a renamed Windows user
new_case stale
install_openssh
mkdir -p "$CASE/home/.local/bin"
ln -s "/mnt/c/Users/Old/AppData/Local/Programs/OpenSSH/ssh.exe" "$CASE/home/.local/bin/ssh.exe"
# when
run_linker
# then
if [[ "$(rc)" == 0 && "$(link_of ssh.exe)" == "$INSTALL/ssh.exe" && "$(link_of ssh-add.exe)" == "$INSTALL/ssh-add.exe" ]] &&
    [[ -z "$(find "$CASE/home/.local/bin" -name '.ssh*')" ]]; then
    pass "a stale link is replaced, and nothing is left beside it"
else
    fail "a stale link must be replaced: rc $(rc), ssh.exe -> $(link_of ssh.exe), $(out)"
fi

# given a file of the user's at ~/.local/bin/ssh.exe
new_case file
install_openssh
mkdir -p "$CASE/home/.local/bin"
printf '#!/bin/sh\n' >"$CASE/home/.local/bin/ssh.exe"
# when
run_linker
# then
if [[ "$(rc)" == 0 && ! -L "$CASE/home/.local/bin/ssh.exe" && "$(cat "$CASE/home/.local/bin/ssh.exe")" == '#!/bin/sh' &&
    "$(link_of ssh-add.exe)" == "$INSTALL/ssh-add.exe" ]] && grep -qF 'is not a link, so it is left as it is' "$CASE/out"; then
    pass "a file at ~/.local/bin/ssh.exe is kept, with a warning, and ssh-add.exe still linked"
else
    fail "a file at the link's place must be kept: rc $(rc), $(out)"
fi

# given an install, and %LOCALAPPDATA% that cmd.exe cannot expand
new_case unresolved
install_openssh
# when
FAKE_WIN_LOCALAPPDATA="" run_linker
# then
if [[ "$(rc)" == 0 && ! -e "$CASE/home/.local/bin" ]] && grep -qF "WARN: Windows' %LOCALAPPDATA% could not be read" "$CASE/out"; then
    pass "an unreadable %LOCALAPPDATA% warns and changes nothing"
else
    fail "an unreadable %LOCALAPPDATA% must warn, exit 0 and link nothing: rc $(rc), $(out)"
fi

# --- chezmoi leaves the links alone ---------------------------------------------------------------

# given the links in a destination
dest="$TMP/dest"
mkdir -p "$dest/.local/bin"
ln -s /nonexistent/ssh.exe "$dest/.local/bin/ssh.exe"
ln -s /nonexistent/ssh-add.exe "$dest/.local/bin/ssh-add.exe"
# when chezmoi lists what it manages and what .chezmoiremove deletes there, on WSL
printf 'sourceDir: "%s"\n' "$REPO_ROOT" >"$TMP/plain.yaml"
if ! entries="$(chezmoi --config "$TMP/plain.yaml" --destination "$dest" --persistent-state "$TMP/state.boltdb" \
    --override-data "${DATA[wsl]}" managed --path-style relative 2>&1)" ||
    ! removed="$(chezmoi --config "$TMP/plain.yaml" --destination "$dest" --persistent-state "$TMP/state.boltdb" \
        --override-data "${DATA[wsl]}" managed --include remove --path-style relative 2>&1)"; then
    fail "chezmoi could not resolve the source state: $(tail -n 1 <<<"${removed:-$entries}")"
# then neither link is one of them, and ~/.local/bin is no exact_ directory, which would delete them
elif grep -qE '^\.local/bin/ssh(-add)?\.exe$' <<<"$(printf '%s\n%s\n' "$entries" "$removed")" ||
    [[ -n "$(find "$REPO_ROOT" -path "$REPO_ROOT/.git" -prune -o -name 'exact_*' -print)" ]]; then
    fail "chezmoi manages or removes the links: $(printf '%s\n%s\n' "$entries" "$removed" | grep -E 'ssh(-add)?\.exe')"
else
    pass "chezmoi neither manages nor removes ~/.local/bin/ssh.exe and ssh-add.exe"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-openssh] all post-quantum SSH tests passed" >&2
fi
exit $EXIT_CODE
