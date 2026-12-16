#!/bin/bash
set -euo pipefail

# Tests the SSH config dot_ssh/config.tmpl renders for Windows and Android, the platforms that deploy
# it, from four of the mock 1Password's device notes: the test device's two SSH keys and two PEM
# hosts, each item's title holding a space; the standard-titles device's SSH key and two PEM hosts,
# titled `<type>:<context>@<target>` as "Item names" in AGENTS.md says, but one PEM host still of the
# old shape, `<context>@<key name>.PEM`, with the extension in capitals; the old-titles device, the
# same items every one titled the old way, `<context>@<target>.<type>`; and the quoted-title device's
# one PEM host, whose title holds a single quote and a command substitution. The PEM header and each
# PEM host's Host line are lines of their own, where a `-}}` once glued the first host onto the
# header, a comment, and the second onto the first host's `IdentitiesOnly yes`. And the system's
# OpenSSH reads the file, giving each PEM host its own hostname, user and key, and a key path with a
# space in it whole. A glued host, or an unquoted path with a space, made OpenSSH refuse the whole
# file, and with it every host in it.
#
# A key's file is named from its title without the title's `<type>:` (lib-item-file-name.tmpl), so
# renaming an item to the new shape moves no file: both shapes name the files main named, byte for
# byte, and no path holds a `:`, which Windows reads as a stream of the file before it. A PEM host's
# key is the file the Windows and Android writers save, `.pem` added only when the name lacks it
# (lib-pem-file-name.tmpl). The config once added `.pem` to every title and the Windows writer to
# none, so a standard title's host named `<title>.pem.pem`, and every other host a file the writer
# never wrote. Run under pwsh in a sandbox home, the two Windows writers save the files the config
# names, public keys and PEM keys, and nothing else.
#
# Android's writer saves the same files under Termux's bash, run here under the bash running this in
# a sandbox home of its own: exactly the files OpenSSH resolves for each PEM host, each holding its
# key and one newline, at mode 600 in a 700 ~/.ssh. A second run writes nothing and says nothing, a
# key that changed is written again, a key or a folder opened to others is closed again, a folder
# standing where a key goes fails the run with nothing written into it or left behind, and no key
# reaches what it prints. A note that lists no PEM host, or only hosts no writer can save, renders
# no script at all, which chezmoi never runs. The quoted title is a name to the config and to every
# writer, never code. And every SSH and PEM key writer skips, with a warning, a key whose file name
# would hold a `:`, which Windows reads as a stream of another file, or a `/`, which names a folder.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MOCK_OP="$REPO_ROOT/.github/ci/fixtures/mock-op.sh"
SSH_CONFIG="$REPO_ROOT/dot_ssh/config.tmpl"
PEM_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_windows-002-create-ssh-pems.ps1.tmpl"
PUB_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_windows-001-create-ssh-public-keys.ps1.tmpl"
EXIT_CODE=0
FAILURES=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=lib-system-path.sh
source "$(dirname "$0")/lib-system-path.sh"

echo "[test-ssh-config] testing the SSH config Windows and Android render..." >&2

pass() { echo "[test-ssh-config] PASS: $1" >&2; }
fail() { echo "[test-ssh-config] FAIL: $1" >&2; EXIT_CODE=1; FAILURES=$((FAILURES + 1)); }

if ! command -v chezmoi >/dev/null 2>&1; then
    echo "[test-ssh-config] FAIL: chezmoi is not on PATH, so nothing can be rendered" >&2
    exit 1
fi

# A config of its own, naming this checkout as the source and the mock 1Password.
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
    [windows]='{"chezmoi":{"os":"windows"}}'
    [android]='{"chezmoi":{"os":"android","kernel":{"osrelease":"5.15.0-android13","ostype":"Linux","version":"#1 SMP"}}}'
)

# The device notes, and the hosts OpenSSH is asked about on each: the PEM hosts of
# pem-item-sample.json and pem-item-second.json, of pem-item-standard.json and
# pem-item-standard-upper.json, and of pem-item-quoted.json, and the GitHub host of the SSH keys of
# each device that lists one.
DEVICES=(testdevice standard-titles old-titles quoted-title)
declare -A PEM_HOSTS=(
    [testdevice]='test-server second-server'
    [standard-titles]='deploy-server bastion-server'
    [old-titles]='deploy-server bastion-server'
    [quoted-title]='quoted-server'
)
declare -A OTHER_HOSTS=(
    [testdevice]='github.com-test'
    [standard-titles]='github.com-test'
    [old-titles]='github.com-test'
    [quoted-title]=''
)

# What OpenSSH must give each host, option by option, sorted: the PEM hosts, and the GitHub host,
# whose key paths hold a space on the test device. Its two SSH keys share the alias, so the host
# offers both. Windows names a key's public half and Android its private one, and the GitHub host
# sets no user, so its user is the account running this. A title gives its file without its
# `<type>:`, and a PEM name that lacks the extension gets it: one that ends in it, in any case, is the
# key file. The test device's titles have no old shape, so a name that is not `<context>@<target>`
# gains its type; the standard-titles and old-titles devices name the same files, the ones main
# named for the old titles.
declare -A WANT=(
    [testdevice:windows:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [testdevice:windows:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [testdevice:windows:github.com-test]='hostname ssh.github.com|identityfile ~/.ssh/Second SSH Key.ssh.pub|identityfile ~/.ssh/Test SSH Key.ssh.pub'
    [testdevice:android:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [testdevice:android:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [testdevice:android:github.com-test]='hostname github.com|identityfile ~/.ssh/Second SSH Key.ssh|identityfile ~/.ssh/Test SSH Key.ssh'
    [quoted-title:windows:quoted-server]="hostname 192.0.2.12|identityfile ~/.ssh/acme@it's \$(echo injected).pem|user deploy"
    [quoted-title:android:quoted-server]="hostname 192.0.2.12|identityfile ~/.ssh/acme@it's \$(echo injected).pem|user deploy"
)
for device in standard-titles old-titles; do
    WANT[$device:windows:deploy-server]='hostname 192.0.2.10|identityfile ~/.ssh/acme@deploy.pem|user deploy'
    WANT[$device:windows:bastion-server]='hostname 192.0.2.11|identityfile ~/.ssh/acme@bastion.PEM|user admin'
    WANT[$device:windows:github.com-test]='hostname ssh.github.com|identityfile ~/.ssh/laptop@acme.ssh.pub'
    WANT[$device:android:deploy-server]='hostname 192.0.2.10|identityfile ~/.ssh/acme@deploy.pem|user deploy'
    WANT[$device:android:bastion-server]='hostname 192.0.2.11|identityfile ~/.ssh/acme@bastion.PEM|user admin'
    WANT[$device:android:github.com-test]='hostname github.com|identityfile ~/.ssh/laptop@acme.ssh'
done

# Every key file the config names in ~/.ssh, on each platform, for the items both standard-titles
# and old-titles list, as main named them for the old titles: renaming an item to the new shape
# moves none of them.
declare -A MAIN_KEYS=(
    [windows]='acme@bastion.PEM|acme@deploy.pem|laptop@acme.ssh.pub'
    [android]='acme@bastion.PEM|acme@deploy.pem|laptop@acme.ssh'
)

# render <device> <platform> <template>: the template rendered for the device on the platform.
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" \
        --override-data "{\"deviceName\":\"$1\",${DATA[$2]:1}" <"$3"
}

# key_files <config>: every key file a rendered config names, as its IdentityFile lines give it.
key_files() {
    sed -n 's|^  IdentityFile "\(.*\)"$|\1|p' "$1"
}

# named_keys <config>: the files in ~/.ssh a rendered config names, sorted, each once: the public
# keys of its SSH keys on Windows, their private keys on Android, and the PEM hosts' keys. A file
# named anywhere else is left out, and then missing from what a test expects.
named_keys() {
    key_files "$1" | sed -n 's|^~/\.ssh/||p' | sort -u
}

# --- Each Host on a line of its own -------------------------------------------------------------

HEADER_RE='^#+ PEM #+$'
before=$FAILURES
for device in "${DEVICES[@]}"; do
    read -ra pem_hosts <<<"${PEM_HOSTS[$device]}"
    for platform in windows android; do
        config="$TMP/config-$device-$platform"
        # given the device note's PEM hosts
        # when
        if ! render "$device" "$platform" "$SSH_CONFIG" >"$config" 2>"$TMP/render-err"; then
            fail "$device on $platform: the SSH config does not render: $(cat "$TMP/render-err")"
            command rm -f "$config"
            continue
        fi

        # then the PEM header ends its line, each PEM host's Host line is one of its own, and nothing
        # from the header on runs into a Host
        sed -n '/^###### PEM/,$p' "$config" >"$TMP/pem"
        header="$(head -n 1 "$TMP/pem")"
        [[ "$header" =~ $HEADER_RE ]] || fail "$device on $platform: the PEM header runs on: '$header'"
        for alias in "${pem_hosts[@]}"; do
            lines="$(grep -cxF "Host $alias" "$TMP/pem" || true)"
            [[ "$lines" == 1 ]] || fail "$device on $platform: 'Host $alias' is a line of its own $lines times, not once"
        done
        if glued="$(grep -E '.Host ' "$TMP/pem")"; then
            fail "$device on $platform: a Host runs on from the line before it: $(tr '\n' ' ' <<<"$glued")"
        fi
        # and no key file has the extension twice, or a `:` in its path
        if doubled="$(grep -iF '.pem.pem' "$config")"; then
            fail "$device on $platform: a key file has the extension twice: $(tr '\n' ' ' <<<"$doubled")"
        fi
        if colons="$(key_files "$config" | grep -F ':')"; then
            fail "$device on $platform: a key path holds a ':': $(tr '\n' ' ' <<<"$colons")"
        fi
    done
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "Windows' and Android's SSH configs put the PEM header and each PEM host's Host on lines of their own, and name no key with the extension twice or with a ':' in its path"
fi

# --- Both shapes name main's files --------------------------------------------------------------

before=$FAILURES
for platform in windows android; do
    # given the configs of the same items titled the new way and the old way
    # when
    old="$(named_keys "$TMP/config-old-titles-$platform" 2>/dev/null | paste -sd'|' -)"
    new="$(named_keys "$TMP/config-standard-titles-$platform" 2>/dev/null | paste -sd'|' -)"
    # then both name the files main named, byte for byte
    [[ "$old" == "${MAIN_KEYS[$platform]}" ]] ||
        fail "$platform: the old titles name '$old', where main named '${MAIN_KEYS[$platform]}'"
    [[ "$new" == "${MAIN_KEYS[$platform]}" ]] ||
        fail "$platform: the new titles name '$new', where main named '${MAIN_KEYS[$platform]}' for the old ones"
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the new titles and the old ones name the key files main named, on Windows and on Android"
fi

# --- What OpenSSH reads -------------------------------------------------------------------------

# `ssh -G` prints every option a host gets and connects nowhere, and with -F it reads no other
# config. A bad line makes it refuse the whole file. The system's ssh, never ~/.local/bin's wrapper
# of Windows' ssh.exe.
ssh_bin="$(PATH="$SYSTEM_PATH" command -v ssh || true)"
if [[ -z "$ssh_bin" ]]; then
    echo "[test-ssh-config] SKIP: no OpenSSH client on $SYSTEM_PATH, so no rendered config is read" >&2
else
    ssh_version="$("$ssh_bin" -V 2>&1)"

    # options <config> <alias> <want>: the options of <want> that OpenSSH gives the alias, in the
    # same form; fails, with OpenSSH's complaint in $TMP/ssh-err, when it refuses the file.
    options() {
        local names
        names="$(sed -E 's/ [^|]*//g' <<<"$3")"
        "$ssh_bin" -G -F "$1" "$2" </dev/null >"$TMP/ssh-out" 2>"$TMP/ssh-err" || return 1
        grep -E "^($names) " "$TMP/ssh-out" | sort | paste -sd'|' -
    }

    before=$FAILURES
    for device in "${DEVICES[@]}"; do
        read -ra hosts <<<"${PEM_HOSTS[$device]} ${OTHER_HOSTS[$device]}"
        for platform in windows android; do
            # given the rendered config
            config="$TMP/config-$device-$platform"
            [[ -f "$config" ]] || continue
            for alias in "${hosts[@]}"; do
                want="${WANT[$device:$platform:$alias]}"
                # when
                if ! got="$(options "$config" "$alias" "$want")"; then
                    complaints="$(sed -E 's/^[^:]*: //' "$TMP/ssh-err" | sort -u |
                        awk 'NR > 1 { printf "; " } { printf "%s", $0 }')"
                    fail "$device on $platform: $ssh_version refuses the whole config: $complaints"
                    continue 2
                fi
                # then
                [[ "$got" == "$want" ]] || fail "$device on $platform: OpenSSH gives $alias '$got', not '$want'"
            done
        done
    done
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "$ssh_version reads every config, gives each PEM host its own hostname, user and key, each key path whole, and a PEM name that ends in .pem, in any case, as the key itself"
    fi
fi

# --- The Windows writers, under pwsh ------------------------------------------------------------

# The line every saved key holds: the device notes' placeholders, never anything shaped like a key.
KEY_LINE='fixture-pem-placeholder'

# named_pems <config>: the key files a rendered config's PEM hosts name, under ~/.ssh, sorted.
named_pems() {
    sed -n '/^###### PEM/,$p' "$1" | sed -n 's|^  IdentityFile "~/\.ssh/\(.*\)"$|\1|p' | sort
}

# run_writer <script> <home>: runs a rendered writer with <home> as the home folder, its output in
# $TMP/writer-out and $TMP/writer-err; fails when pwsh does or reports an error.
run_writer() {
    HOME="$2" pwsh -NoProfile -NonInteractive -File "$1" >"$TMP/writer-out" 2>"$TMP/writer-err" &&
        [[ ! -s "$TMP/writer-err" ]]
}

# Each writer names a file only in a single-quoted -ChildPath literal, a quote inside it doubled as
# PowerShell reads one, never one that holds a `:`, which Windows reads as a stream of the file
# before it. This needs no pwsh.
before=$FAILURES
declare -A BUILT=()
for device in "${DEVICES[@]}"; do
    for writer in "$PUB_WRITER" "$PEM_WRITER"; do
        name="$(basename "$writer" .ps1.tmpl)"
        # given the device's writer, rendered for Windows
        # when
        if ! render "$device" windows "$writer" >"$TMP/$name-$device.ps1" 2>"$TMP/render-err"; then
            fail "$device: $name does not render: $(cat "$TMP/render-err")"
            continue
        fi
        # then every path it builds is a -ChildPath literal without a `:`
        paths="$(grep -c 'FilePath = ' "$TMP/$name-$device.ps1" || true)"
        literals="$(grep -cE "FilePath = Join-Path -Path \\\$sshFolderPath -ChildPath '([^':]|'')*'\$" "$TMP/$name-$device.ps1" || true)"
        [[ "$paths" == "$literals" ]] ||
            fail "$device: $name builds $paths paths, $literals of them literals without a ':': $(grep 'FilePath = ' "$TMP/$name-$device.ps1" | tr '\n' ' ')"
        BUILT[$name]=$((${BUILT[$name]:-0} + paths))
    done
done
# and each writer builds a path for some device, so the check above looked at something: the
# quoted-title device lists no SSH key, so its public key writer builds none
for writer in "$PUB_WRITER" "$PEM_WRITER"; do
    name="$(basename "$writer" .ps1.tmpl)"
    [[ "${BUILT[$name]:-0}" -gt 0 ]] || fail "$name builds no path for any device, so none was checked"
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Windows writers name each file in a literal, and none with a ':'"
fi

if ! command -v pwsh >/dev/null 2>&1; then
    # A skip on CI would pass a job that never ran the writers.
    if [[ -n "${CI:-}" ]]; then
        fail "pwsh is not installed, so the Windows writers are not run"
    else
        echo "[test-ssh-config] SKIP: pwsh is not installed, so the Windows writers are not run" >&2
    fi
else
    before=$FAILURES
    for device in "${DEVICES[@]}"; do
        # given the device's Windows config and writers, and an empty home
        [[ -f "$TMP/config-$device-windows" && -f "$TMP/run_after_windows-002-create-ssh-pems-$device.ps1" ]] || continue
        named_keys "$TMP/config-$device-windows" >"$TMP/named-$device"
        home="$TMP/home-$device"
        mkdir -p "$home"
        # when both run
        for name in run_after_windows-001-create-ssh-public-keys run_after_windows-002-create-ssh-pems; do
            run_writer "$TMP/$name-$device.ps1" "$home" || fail "$device: $name fails: $(cat "$TMP/writer-err")"
        done
        # then they save each key file the config names, and nothing else: no file named after a
        # title's `<type>:`, which pwsh on Linux would write as it is
        find "$home/.ssh" -mindepth 1 -printf '%P\n' | sort >"$TMP/written-$device"
        cmp -s "$TMP/named-$device" "$TMP/written-$device" ||
            fail "$device: the writers saved '$(paste -sd'|' "$TMP/written-$device")', the config names '$(paste -sd'|' "$TMP/named-$device")'"
        # and each PEM key file holds its key
        while IFS= read -r key; do
            grep -qxF "$KEY_LINE" "$home/.ssh/$key" 2>/dev/null || fail "$device: ~/.ssh/$key does not hold its key"
        done < <(named_pems "$TMP/config-$device-windows")
    done
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Windows writers save each public key and PEM key under the name the config's IdentityFile gives it, and nothing else"
    fi
fi

# --- The Android writer, under bash -------------------------------------------------------------

ANDROID_PEM_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_android-013-create-ssh-pems.sh.tmpl"
TERMUX_SHEBANG='#!/data/data/com.termux/files/usr/bin/bash'
# What every saved key file holds: the key, and one newline after it.
printf '%s\n' "$KEY_LINE" >"$TMP/key-want"

# run_android_writer <device> <home>: runs the device's rendered Android writer under the bash
# running this, with <home> as the home folder and nothing of the developer's on PATH, its output
# in $TMP/android-out and $TMP/android-err.
run_android_writer() {
    HOME="$2" PATH="$SYSTEM_PATH" "$BASH" "$TMP/android-writer-$1.sh" >"$TMP/android-out" 2>"$TMP/android-err"
}

# resolved_keys <config> <alias>...: the key file OpenSSH resolves for each alias, under ~/.ssh,
# sorted; the files the config's IdentityFile lines name when there is no OpenSSH client to ask.
resolved_keys() {
    local config="$1" alias
    shift
    if [[ -z "$ssh_bin" ]]; then
        named_keys "$config"
        return 0
    fi
    for alias in "$@"; do
        { "$ssh_bin" -G -F "$config" "$alias" </dev/null 2>/dev/null || true; } |
            sed -n 's|^identityfile ~/\.ssh/||p'
    done | sort
}

# snapshot <home>: each entry of <home>/.ssh, the folder included, with its mode, size, inode and
# modification time, which anything written there changes.
snapshot() {
    find "$1/.ssh" -printf '%P|%m|%s|%i|%T@\n' | sort
}

# leaks <file>...: succeeds when any of the files holds a key's line.
leaks() {
    grep -qF "$KEY_LINE" "$@" 2>/dev/null
}

before=$FAILURES
for device in "${DEVICES[@]}"; do
    # given the device's Android config and writer, the key files OpenSSH resolves for its PEM hosts,
    # and an empty home
    config="$TMP/config-$device-android"
    [[ -f "$config" ]] || continue
    writer="$TMP/android-writer-$device.sh"
    if ! render "$device" android "$ANDROID_PEM_WRITER" >"$writer" 2>"$TMP/android-render-err"; then
        fail "$device: the Android writer does not render: $(cat "$TMP/android-render-err")"
        continue
    fi
    if leaks "$TMP/android-render-err"; then
        fail "$device: rendering the Android writer prints a key"
    fi
    first_line="$(head -n 1 "$writer")"
    [[ "$first_line" == "$TERMUX_SHEBANG" ]] ||
        fail "$device: the Android writer's first line is '$first_line', not Termux's bash"
    read -ra pem_hosts <<<"${PEM_HOSTS[$device]}"
    resolved_keys "$config" "${pem_hosts[@]}" >"$TMP/resolved-$device"
    home="$TMP/android-home-$device"
    mkdir -p "$home"

    # when
    if ! run_android_writer "$device" "$home"; then
        fail "$device: the Android writer fails: $(cat "$TMP/android-err")"
        continue
    fi

    # then the home holds ~/.ssh and the key files OpenSSH resolves, and nothing else
    { printf '%s\n' '.ssh'; sed 's|^|.ssh/|' "$TMP/resolved-$device"; } | sort >"$TMP/android-want"
    find "$home" -mindepth 1 -printf '%P\n' | sort >"$TMP/android-got"
    cmp -s "$TMP/android-want" "$TMP/android-got" ||
        fail "$device: the Android writer left '$(paste -sd'|' "$TMP/android-got")' in the home, OpenSSH looks for '$(paste -sd'|' "$TMP/android-want")'"
    # and ~/.ssh is its owner's alone, as is each key file, which holds the key and one newline
    ssh_mode="$(stat -c %a "$home/.ssh")"
    [[ "$ssh_mode" == 700 ]] || fail "$device: the Android writer leaves ~/.ssh at $ssh_mode, not 700"
    : >"$TMP/android-err-want"
    while IFS= read -r key; do
        key_file="$home/.ssh/$key"
        [[ -f "$key_file" ]] || continue
        key_mode="$(stat -c %a "$key_file")"
        [[ "$key_mode" == 600 ]] || fail "$device: the Android writer leaves ~/.ssh/$key at $key_mode, not 600"
        cmp -s "$TMP/key-want" "$key_file" ||
            fail "$device: ~/.ssh/$key does not hold the key and one newline alone"
        printf '[android-pem-keys] wrote "%s"\n' "$key_file" >>"$TMP/android-err-want"
    done <"$TMP/resolved-$device"
    # and it says it wrote each key, on stderr, and nothing else, no key included
    sort -o "$TMP/android-err-want" "$TMP/android-err-want"
    sort "$TMP/android-err" | cmp -s "$TMP/android-err-want" - ||
        fail "$device: the Android writer says '$(paste -sd'|' "$TMP/android-err")', not one 'wrote' per key"
    [[ ! -s "$TMP/android-out" ]] || fail "$device: the Android writer prints on stdout"
    if leaks "$TMP/android-out" "$TMP/android-err"; then
        fail "$device: the Android writer prints a key"
    fi

    # when it runs again
    snapshot "$home" >"$TMP/android-snapshot"
    if ! run_android_writer "$device" "$home"; then
        fail "$device: the Android writer fails on its second run: $(cat "$TMP/android-err")"
        continue
    fi
    # then nothing in ~/.ssh changes, the folder included, and it says nothing
    snapshot "$home" | cmp -s "$TMP/android-snapshot" - ||
        fail "$device: a second run of the Android writer changes ~/.ssh"
    if [[ -s "$TMP/android-out" || -s "$TMP/android-err" ]]; then
        fail "$device: a second run of the Android writer says '$(cat "$TMP/android-out" "$TMP/android-err")'"
    fi
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Android writer saves exactly the key files OpenSSH resolves for each PEM host, the quoted title's included, 600 in a 700 ~/.ssh, each holding the key and one newline, says so once per key, never prints a key, and a second run writes and says nothing"
fi

# given the test device's home after those runs, ~/.ssh opened to others, the first key replaced by
# another, the second opened to others, and a file a run cut short left behind
home="$TMP/android-home-testdevice"
if [[ -f "$home/.ssh/Test PEM Key.pem" && -f "$home/.ssh/Second PEM Key.pem" ]]; then
    before=$FAILURES
    first="$home/.ssh/Test PEM Key.pem"
    second="$home/.ssh/Second PEM Key.pem"
    chmod 755 "$home/.ssh"
    printf '%s\n' 'fixture-other-placeholder' >"$first"
    chmod 644 "$second"
    second_inode="$(stat -c %i "$second")"
    : >"$home/.ssh/.pem-writer.Ab12Cd"
    # when
    if ! run_android_writer testdevice "$home"; then
        fail "testdevice: the Android writer fails on a changed ~/.ssh: $(cat "$TMP/android-err")"
    else
        # then the folder is its owner's alone again, and the leftover is gone
        [[ "$(stat -c %a "$home/.ssh")" == 700 ]] || fail "the Android writer must make ~/.ssh 700 again"
        [[ ! -e "$home/.ssh/.pem-writer.Ab12Cd" ]] || fail "the Android writer must delete what a run cut short left"
        # and the changed key is written again, 600, and said so
        cmp -s "$TMP/key-want" "$first" || fail "the Android writer must write a changed key again"
        [[ "$(stat -c %a "$first")" == 600 ]] || fail "a key written again must be 600"
        # and the key opened to others is made its owner's alone, in place, and said so
        [[ "$(stat -c %a "$second")" == 600 ]] || fail "the Android writer must make a key opened to others 600 again"
        [[ "$(stat -c %i "$second")" == "$second_inode" ]] ||
            fail "the Android writer must not write a key whose file holds it already"
        printf '%s\n' "[android-pem-keys] wrote \"$first\"" \
            "[android-pem-keys] made \"$second\" readable by its owner alone" >"$TMP/android-err-want"
        cmp -s "$TMP/android-err-want" "$TMP/android-err" ||
            fail "the Android writer must say what it changed and nothing else, not '$(paste -sd'|' "$TMP/android-err")'"
        if leaks "$TMP/android-out" "$TMP/android-err"; then
            fail "the Android writer prints a key"
        fi
    fi
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Android writer writes a changed key again, closes a key or ~/.ssh opened to others without rewriting the key, deletes what a run cut short left, and says what it changed"
    fi
fi

# given a folder where the standard-titles device's first key goes
if [[ -f "$TMP/android-writer-standard-titles.sh" ]]; then
    before=$FAILURES
    home="$TMP/android-home-folder"
    mkdir -p "$home/.ssh/acme@deploy.pem"
    # when
    if run_android_writer standard-titles "$home"; then
        fail "the Android writer must fail when a folder stands where a key goes"
    fi
    # then the folder receives nothing, no half-written key is left in ~/.ssh, and no key is printed
    if [[ -n "$(find "$home/.ssh/acme@deploy.pem" -mindepth 1)" ]]; then
        fail "the Android writer must not write a key into a folder that stands where the key goes"
    fi
    if [[ -n "$(find "$home/.ssh" -maxdepth 1 -name '.pem-writer.*')" ]]; then
        fail "the Android writer must delete the key it could not rename into place"
    fi
    if leaks "$TMP/android-out" "$TMP/android-err"; then
        fail "the Android writer prints a key when it fails"
    fi
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Android writer fails when a folder stands where a key goes, writing nothing into it and leaving no half-written key behind"
    fi
fi

# given a device whose note lists no PEM host, and one whose PEM hosts no writer can save: an empty
# code block, a title naming a folder, a key holding the line that ends its here-document
before=$FAILURES
for device in plain-device unusable-pems; do
    # when
    if ! render "$device" android "$ANDROID_PEM_WRITER" >"$TMP/android-writer-$device.sh" 2>"$TMP/android-render-err-$device"; then
        fail "$device: the Android writer does not render: $(cat "$TMP/android-render-err-$device")"
        continue
    fi
    # then the writer renders nothing but whitespace, which chezmoi never runs
    if grep -q '[^[:space:]]' "$TMP/android-writer-$device.sh"; then
        fail "$device: the Android writer renders a script though it has no key to save"
    fi
    if leaks "$TMP/android-render-err-$device"; then
        fail "$device: rendering the Android writer prints a key"
    fi
done
# and each key it cannot save is named in a warning
for key in 'acme@empty.pem' 'acme@sub/dir.pem' 'acme@end-line.pem'; do
    grep -qF "[android-pem-keys] WARN: skipped \"$key\"" "$TMP/android-render-err-unusable-pems" 2>/dev/null ||
        fail "unusable-pems: no warning names $key"
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Android writer renders no script for a note that lists no PEM host, nor for PEM hosts it cannot save, and names each of those in a warning"
fi

# --- Titles that name no key file ---------------------------------------------------------------

# given a device whose SSH key and two PEM hosts have titles giving file names that hold a `:` or a
# `/` (lib-unsafe-file-name.tmpl), beside an SSH key and a PEM host whose names are usable, and each
# key writer: the platform it renders for, its prefix, what starts the line naming a key's file, the
# names its warnings give the keys it skips, and the one file it names
ANDROID_SSH_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_android-001-create-ssh-keys.sh.tmpl"
UNSAFE_WRITERS=(
    "$PUB_WRITER|windows|windows-ssh-keys|\$publicKeyFilePath = |ssh:laptop@host:22|laptop@acme.ssh.pub"
    "$PEM_WRITER|windows|windows-pem-keys|\$privateKeyFilePath = |acme@host:2222.pem;acme@sub/dir.pem|acme@deploy.pem"
    "$ANDROID_SSH_WRITER|android|android-ssh-keys|sshKeyPath=|ssh:laptop@host:22|laptop@acme.ssh"
    "$ANDROID_PEM_WRITER|android|android-pem-keys|pemFile=|acme@host:2222.pem;acme@sub/dir.pem|acme@deploy.pem"
)
before=$FAILURES
for spec in "${UNSAFE_WRITERS[@]}"; do
    IFS='|' read -r writer platform prefix marker skipped named <<<"$spec"
    name="$(basename "$writer" .tmpl)"
    # when
    if ! render unsafe-names "$platform" "$writer" >"$TMP/unsafe-$name" 2>"$TMP/unsafe-err-$name"; then
        fail "unsafe-names: $name does not render: $(cat "$TMP/unsafe-err-$name")"
        continue
    fi
    # then a warning names each key it skips, with the reason
    IFS=';' read -ra skipped_names <<<"$skipped"
    for skipped_name in "${skipped_names[@]}"; do
        grep -qF "[$prefix] WARN: skipped \"$skipped_name\": its file name holds a " "$TMP/unsafe-err-$name" ||
            fail "unsafe-names: no warning of $name names '$skipped_name': $(tr '\n' ' ' <"$TMP/unsafe-err-$name")"
    done
    # and the one file it names is the usable key's: no path holding a `:` or the folder `sub`
    grep -F "$marker" "$TMP/unsafe-$name" >"$TMP/unsafe-paths-$name" || true
    if [[ "$(wc -l <"$TMP/unsafe-paths-$name")" -ne 1 ]] || ! grep -qF "$named" "$TMP/unsafe-paths-$name"; then
        fail "unsafe-names: $name names '$(tr '\n' ' ' <"$TMP/unsafe-paths-$name")', not '$named' alone"
    fi
    if grep -qE 'host:|sub/' "$TMP/unsafe-paths-$name"; then
        fail "unsafe-names: $name builds a path for a key it skips: $(tr '\n' ' ' <"$TMP/unsafe-paths-$name")"
    fi
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "every SSH and PEM key writer skips, with a warning, a key whose file name would hold a ':' or a '/', and writes the others"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-ssh-config] all SSH config tests passed" >&2
fi
exit $EXIT_CODE
