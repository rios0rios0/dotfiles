#!/bin/bash
set -euo pipefail

# Tests the SSH config dot_ssh/config.tmpl renders for Windows and Android, the platforms that deploy
# it, from two of the mock 1Password's device notes: the test device's two SSH keys and two PEM
# hosts, each item's title holding a space, and the standard-titles device's two PEM hosts, titled
# `<context>@<key name>.pem` as "Item names" in AGENTS.md says, one with the extension in capitals.
# The PEM header and each PEM host's Host line are lines of their own, where a `-}}` once glued the
# first host onto the header, a comment, and the second onto the first host's `IdentitiesOnly yes`.
# And the system's OpenSSH reads the file, giving each PEM host its own hostname, user and key, and a
# key path with a space in it whole. A glued host, or an unquoted path with a space, made OpenSSH
# refuse the whole file, and with it every host in it.
#
# A PEM host's key is the file the Windows writer saves: the item's title, with `.pem` added only
# when the title lacks it (lib-pem-file-name.tmpl). The config once added `.pem` to every title and
# the writer to none, so a standard title's host named `<title>.pem.pem`, and every other host a
# file the writer never wrote. Run under pwsh in a sandbox home, the writer saves the files the
# config names and nothing else, and deletes the copy it used to save under a bare title when that
# holds the key just written, keeping one that differs, with a warning.
#
# Android's writer saves the same files under Termux's bash, run here under the bash running this in
# a sandbox home of its own: exactly the files OpenSSH resolves for each PEM host, each holding its
# key and one newline, at mode 600 in a 700 ~/.ssh. A second run writes nothing and says nothing, a
# key that changed is written again, a key or a folder opened to others is closed again, a folder
# standing where a key goes fails the run with nothing written into it or left behind, and no key
# reaches what it prints. A note that lists no PEM host, or only hosts no writer can save, renders
# no script at all, which chezmoi never runs. A third device's one PEM host has a title holding a
# single quote and a command substitution, which the config and both writers take as a name.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MOCK_OP="$REPO_ROOT/.github/ci/fixtures/mock-op.sh"
SSH_CONFIG="$REPO_ROOT/dot_ssh/config.tmpl"
PEM_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_windows-002-create-ssh-pems.ps1.tmpl"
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
# pem-item-sample.json and pem-item-second.json and the GitHub host of the test device's first SSH
# key, the PEM hosts of pem-item-standard.json and pem-item-standard-upper.json, and the one of
# pem-item-quoted.json.
DEVICES=(testdevice standard-titles quoted-title)
declare -A PEM_HOSTS=(
    [testdevice]='test-server second-server'
    [standard-titles]='deploy-server bastion-server'
    [quoted-title]='quoted-server'
)
declare -A OTHER_HOSTS=(
    [testdevice]='github.com-test'
    [standard-titles]=''
    [quoted-title]=''
)

# What OpenSSH must give each host, option by option, sorted: the PEM hosts, and the GitHub host of
# the first SSH key, whose key path holds a space too. Windows names that key's public half and
# Android its private one. The GitHub host sets no user, so its user is the account running this. A
# title that lacks the extension gets it, and one that ends in it, in any case, is the key file.
declare -A WANT=(
    [windows:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [windows:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [windows:github.com-test]='hostname ssh.github.com|identityfile ~/.ssh/Test SSH Key.pub'
    [windows:deploy-server]='hostname 192.0.2.10|identityfile ~/.ssh/acme@deploy.pem|user deploy'
    [windows:bastion-server]='hostname 192.0.2.11|identityfile ~/.ssh/acme@bastion.PEM|user admin'
    [windows:quoted-server]="hostname 192.0.2.12|identityfile ~/.ssh/acme@it's \$(echo injected).pem|user deploy"
    [android:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [android:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [android:github.com-test]='hostname github.com|identityfile ~/.ssh/Test SSH Key'
    [android:deploy-server]='hostname 192.0.2.10|identityfile ~/.ssh/acme@deploy.pem|user deploy'
    [android:bastion-server]='hostname 192.0.2.11|identityfile ~/.ssh/acme@bastion.PEM|user admin'
    [android:quoted-server]="hostname 192.0.2.12|identityfile ~/.ssh/acme@it's \$(echo injected).pem|user deploy"
)

# render <device> <platform> <template>: the template rendered for the device on the platform.
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" \
        --override-data "{\"deviceName\":\"$1\",${DATA[$2]:1}" <"$3"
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
        # and no key file has the extension twice
        if doubled="$(grep -iF '.pem.pem' "$config")"; then
            fail "$device on $platform: a key file has the extension twice: $(tr '\n' ' ' <<<"$doubled")"
        fi
    done
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "Windows' and Android's SSH configs put the PEM header and each PEM host's Host on lines of their own, and name no key with the extension twice"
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
                want="${WANT[$platform:$alias]}"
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
        pass "$ssh_version reads every config, gives each PEM host its own hostname, user and key, each key path whole, and a title that ends in .pem, in any case, as the key itself"
    fi
fi

# --- The Windows writer, under pwsh -------------------------------------------------------------

# The line every saved key holds: the device notes' placeholder, never anything shaped like a key.
KEY_LINE='fixture-pem-placeholder'

# named_keys <config>: the key files a rendered config's PEM hosts name, under ~/.ssh, sorted.
named_keys() {
    sed -n '/^###### PEM/,$p' "$1" | sed -n 's|^  IdentityFile "~/\.ssh/\(.*\)"$|\1|p' | sort
}

# run_writer <device> <home>: runs the device's rendered writer with <home> as the home folder, its
# output in $TMP/writer-out and $TMP/writer-err; fails when pwsh does or reports an error.
run_writer() {
    HOME="$2" pwsh -NoProfile -NonInteractive -File "$TMP/writer-$1.ps1" >"$TMP/writer-out" 2>"$TMP/writer-err" &&
        [[ ! -s "$TMP/writer-err" ]]
}

if ! command -v pwsh >/dev/null 2>&1; then
    # A skip on CI would pass a job that never ran the writer.
    if [[ -n "${CI:-}" ]]; then
        fail "pwsh is not installed, so the Windows writer is not run"
    else
        echo "[test-ssh-config] SKIP: pwsh is not installed, so the Windows writer is not run" >&2
    fi
else
    before=$FAILURES
    for device in "${DEVICES[@]}"; do
        # given the device's Windows config and writer, and an empty home
        [[ -f "$TMP/config-$device-windows" ]] || continue
        if ! render "$device" windows "$PEM_WRITER" >"$TMP/writer-$device.ps1" 2>"$TMP/render-err"; then
            fail "$device: the Windows writer does not render: $(cat "$TMP/render-err")"
            continue
        fi
        named_keys "$TMP/config-$device-windows" >"$TMP/named-$device"
        home="$TMP/home-$device"
        mkdir -p "$home"
        # when
        if ! run_writer "$device" "$home"; then
            fail "$device: the Windows writer fails: $(cat "$TMP/writer-err")"
            continue
        fi
        # then it saves each key file the config names, holding its key, and nothing else
        find "$home/.ssh" -mindepth 1 -printf '%P\n' | sort >"$TMP/written-$device"
        cmp -s "$TMP/named-$device" "$TMP/written-$device" ||
            fail "$device: the writer saved '$(paste -sd'|' "$TMP/written-$device")', the config names '$(paste -sd'|' "$TMP/named-$device")'"
        while IFS= read -r key; do
            grep -qxF "$KEY_LINE" "$home/.ssh/$key" 2>/dev/null || fail "$device: ~/.ssh/$key does not hold its key"
        done <"$TMP/named-$device"
    done
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Windows writer saves each PEM key under the name the config's IdentityFile gives it, and nothing else"
    fi

    # given the test device's home after a run, beside the copies an earlier revision saved under the
    # bare titles: one holding the key the writer saves, the other holding another
    home="$TMP/home-testdevice"
    if [[ -f "$home/.ssh/Test PEM Key.pem" ]]; then
        before=$FAILURES
        command cp "$home/.ssh/Test PEM Key.pem" "$home/.ssh/Test PEM Key"
        printf '%s\n' 'fixture-other-placeholder' >"$home/.ssh/Second PEM Key"
        # when
        if ! run_writer testdevice "$home"; then
            fail "testdevice: the Windows writer fails beside the old copies: $(cat "$TMP/writer-err")"
        else
            # then the copy holding the same key is deleted, the other is kept as it was, and both
            # keys stay
            [[ ! -e "$home/.ssh/Test PEM Key" ]] || fail "the old copy holding the key just saved must be deleted"
            grep -qE '^\[windows-pem-keys\] deleted ".*Test PEM Key"' "$TMP/writer-out" ||
                fail "the deletion must be reported: $(cat "$TMP/writer-out")"
            [[ "$(cat "$home/.ssh/Second PEM Key" 2>/dev/null)" == 'fixture-other-placeholder' ]] ||
                fail "the old copy holding another key must be kept as it was"
            grep -qE '^\[windows-pem-keys\] WARN: kept ".*Second PEM Key"' "$TMP/writer-out" ||
                fail "the kept copy must be warned about: $(cat "$TMP/writer-out")"
            for key in 'Test PEM Key.pem' 'Second PEM Key.pem'; do
                grep -qxF "$KEY_LINE" "$home/.ssh/$key" 2>/dev/null || fail "~/.ssh/$key must still hold its key"
            done
        fi
        if [[ "$FAILURES" -eq "$before" ]]; then
            pass "the Windows writer deletes an old copy under the bare title that holds the key just saved, and keeps one that differs, with a warning"
        fi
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

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-ssh-config] all SSH config tests passed" >&2
fi
exit $EXIT_CODE
