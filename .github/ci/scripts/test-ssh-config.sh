#!/bin/bash
set -euo pipefail

# Tests the SSH config dot_ssh/config.tmpl renders for Windows and Android, the platforms that deploy
# it, and the key writers that save the files it names, from seven of the mock 1Password's device
# notes: the test device's two SSH keys and two PEM hosts, each item's title holding a space; the
# standard-titles device's SSH key and two PEM hosts, titled `<type>:<context>@<target>` as "Item
# names" in AGENTS.md says, but one PEM host still of the old shape, `<context>@<key name>.PEM`, with
# the extension in capitals; the old-titles device, the same items every one titled the old way,
# `<context>@<target>.<type>`; the quoted-title device's one PEM host, whose title holds a single
# quote and a command substitution; the percent-title device's SSH key and PEM host, whose titles
# hold a `%` and whose keys hold what PowerShell would expand or end a here-string at; and the
# unsafe-names and unusable-pems devices, whose keys no writer saves beside one each saves. The PEM
# header and each PEM host's Host line are lines of their own, where a `-}}` once glued the first
# host onto the header, a comment, and the second onto the first host's `IdentitiesOnly yes`. And the
# system's OpenSSH reads the file, giving each PEM host its own hostname, user and key, and a key path
# with a space in it whole. A glued host, or an unquoted path with a space, made OpenSSH refuse the
# whole file, and with it every host in it.
#
# A key's file is named from its title without the title's `<type>:` (lib-key-file.tmpl), so
# renaming an item to the new shape moves no file: both shapes name the files main named, byte for
# byte, and no path holds a `:`, which Windows reads as a stream of the file before it. A PEM host's
# key is the file the Windows and Android writers save, `.pem` added only when the name lacks it. The
# config once added `.pem` to every title and the Windows writer to none, so a standard title's host
# named `<title>.pem.pem`, and every other host a file the writer never wrote. A key no writer saves
# -- a name holding a `:` or a `/`, an empty key, a key holding the line that ends the Android
# writer's here-document -- gets no host, and a warning, where the config once named a file nothing
# wrote. OpenSSH expands the `%` tokens of an IdentityFile, so a `%` of a name is written `%%`, and
# `ssh -G` prints a path before that expansion: the files OpenSSH opens are read from `ssh -v`,
# through a ProxyCommand that connects nowhere.
#
# Run under pwsh in a sandbox home, the two Windows writers save exactly the files OpenSSH opens,
# public keys and PEM keys, each its key and one LF newline, byte for byte, a key holding `$`, a
# backtick, a quote or a here-string's end included: a PEM key's code block once left its blank
# lines in the file, which OpenSSH refused. A second run writes nothing and says nothing, a key that
# changed is written again, and a folder standing where a key goes fails the run with nothing written
# into it or left behind. Android's two writers do the same under Termux's bash, run here under the
# bash running this in a sandbox home of its own: each private key and PEM key at 600 and each public
# key at 644, in a 700 ~/.ssh, a key or a folder opened to others closed again without a rewrite, and
# no key reaches what they print. A note that lists no PEM host, or only hosts no writer can save,
# renders no PEM writer at all, which chezmoi never runs. The quoted title is a name to the config
# and to every writer, never code. And every SSH and PEM key writer skips, with a warning, a key
# whose file name would hold a `:`, which Windows reads as a stream of another file, or a `/`, which
# names a folder.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
FIXTURES="$REPO_ROOT/.github/ci/fixtures"
MOCK_OP="$FIXTURES/mock-op.sh"
SSH_CONFIG="$REPO_ROOT/dot_ssh/config.tmpl"
PEM_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_windows-002-create-ssh-pems.ps1.tmpl"
PUB_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_windows-001-create-ssh-public-keys.ps1.tmpl"
ANDROID_SSH_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_android-001-create-ssh-keys.sh.tmpl"
ANDROID_PEM_WRITER="$REPO_ROOT/.chezmoiscripts/run_after_android-013-create-ssh-pems.sh.tmpl"
EXIT_CODE=0
FAILURES=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=lib-system-path.sh
source "$(dirname "$0")/lib-system-path.sh"

echo "[test-ssh-config] testing the SSH config Windows and Android render..." >&2

pass() { echo "[test-ssh-config] PASS: $1" >&2; }
fail() { echo "[test-ssh-config] FAIL: $1" >&2; EXIT_CODE=1; FAILURES=$((FAILURES + 1)); }

for tool in chezmoi jq; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "[test-ssh-config] FAIL: $tool is not on PATH" >&2
        exit 1
    fi
done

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
# pem-item-standard-upper.json, of pem-item-quoted.json and of pem-item-percent.json, and the GitHub
# host of the SSH keys of each device that lists one. Every PEM host the config gives a device is
# one of these: the unsafe-names device's other two and the unusable-pems device's three get none.
DEVICES=(testdevice standard-titles old-titles quoted-title percent-title unsafe-names unusable-pems)
declare -A PEM_HOSTS=(
    [testdevice]='test-server second-server'
    [standard-titles]='deploy-server bastion-server'
    [old-titles]='deploy-server bastion-server'
    [quoted-title]='quoted-server'
    [percent-title]='percent-server'
    [unsafe-names]='deploy-server'
    [unusable-pems]=''
)
declare -A OTHER_HOSTS=(
    [testdevice]='github.com-test'
    [standard-titles]='github.com-test'
    [old-titles]='github.com-test'
    [quoted-title]=''
    [percent-title]='github.com-test'
    [unsafe-names]='github.com-test'
    [unusable-pems]=''
)
# What the config leaves out of each device's, with a warning: the hosts of the keys no writer saves.
declare -A LEFT_OUT=(
    [unsafe-names]='hosts of "ssh:laptop@host:22"|host of "pem:acme@host:2222"|host of "pem:acme@sub/dir"'
    [unusable-pems]='host of "pem:acme@empty"|host of "pem:acme@sub/dir"|host of "pem:acme@end-line"'
)

# What OpenSSH must give each host, option by option, sorted: the PEM hosts, and the GitHub host,
# whose key paths hold a space on the test device. Its two SSH keys share the alias, so the host
# offers both. Windows names a key's public half and Android its private one, and the GitHub host
# sets no user, so its user is the account running this. A title gives its file without its
# `<type>:`, and a PEM name that lacks the extension gets it: one that ends in it, in any case, is the
# key file. The test device's titles have no old shape, so a name that is not `<context>@<target>`
# gains its type; the standard-titles and old-titles devices name the same files, the ones main
# named for the old titles. `ssh -G` prints a path as the config writes it, so a `%` is `%%` there;
# the unsafe-names device's GitHub host offers its one key a writer saves.
declare -A WANT=(
    [testdevice:windows:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [testdevice:windows:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [testdevice:windows:github.com-test]='hostname ssh.github.com|identityfile ~/.ssh/Second SSH Key.ssh.pub|identityfile ~/.ssh/Test SSH Key.ssh.pub'
    [testdevice:android:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [testdevice:android:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [testdevice:android:github.com-test]='hostname github.com|identityfile ~/.ssh/Second SSH Key.ssh|identityfile ~/.ssh/Test SSH Key.ssh'
    [quoted-title:windows:quoted-server]="hostname 192.0.2.12|identityfile ~/.ssh/acme@it's \$(echo injected).pem|user deploy"
    [quoted-title:android:quoted-server]="hostname 192.0.2.12|identityfile ~/.ssh/acme@it's \$(echo injected).pem|user deploy"
    [percent-title:windows:percent-server]='hostname 192.0.2.16|identityfile ~/.ssh/acme@50%%off.pem|user deploy'
    [percent-title:windows:github.com-test]='hostname ssh.github.com|identityfile ~/.ssh/laptop@50%%off.ssh.pub'
    [percent-title:android:percent-server]='hostname 192.0.2.16|identityfile ~/.ssh/acme@50%%off.pem|user deploy'
    [percent-title:android:github.com-test]='hostname github.com|identityfile ~/.ssh/laptop@50%%off.ssh'
)
for device in standard-titles old-titles unsafe-names; do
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

# What each key file holds, its key and one newline: the PEM hosts' key line, the SSH keys' halves
# of ssh-item-sample.json, and the percent-title device's own keys, which hold `$`, a backtick, a
# double quote and a line starting with each of PowerShell's here-string ends.
KEY_LINE='fixture-pem-placeholder'
PRIVATE_KEY="$(jq -r '.fields[] | select(.label == "private key") | .value' "$FIXTURES/ssh-item-sample.json")"
PUBLIC_KEY="$(jq -r '.fields[] | select(.label == "public key") | .value' "$FIXTURES/ssh-item-sample.json")"
PERCENT_PUBLIC_KEY="$(jq -r '.fields[] | select(.label == "public key") | .value' "$FIXTURES/ssh-item-percent.json")"
PERCENT_PEM_KEY="$(jq -r '.fields[] | select(.label == "notesPlain") | .value | ltrimstr("```\n") | rtrimstr("\n```")' "$FIXTURES/pem-item-percent.json")"

# want_content <file>: what the key file <file> in ~/.ssh must hold.
want_content() {
    case "$1" in
        'acme@50%off.pem') printf '%s\n' "$PERCENT_PEM_KEY" ;;
        'laptop@50%off.ssh.pub') printf '%s\n' "$PERCENT_PUBLIC_KEY" ;;
        *.pub) printf '%s\n' "$PUBLIC_KEY" ;;
        *.[pP][eE][mM]) printf '%s\n' "$KEY_LINE" ;;
        *) printf '%s\n' "$PRIVATE_KEY" ;;
    esac
}

# leaks <file>...: succeeds when any of the files holds a key's line, a PEM key's or a private key's.
leaks() {
    grep -qF -e "$KEY_LINE" -e "$PRIVATE_KEY" "$@" 2>/dev/null
}

# render <device> <platform> <template>: the template rendered for the device on the platform.
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" \
        --override-data "{\"deviceName\":\"$1\",${DATA[$2]:1}" <"$3"
}

# key_files <config>: every key file a rendered config names, as its IdentityFile lines give it.
key_files() {
    sed -n 's|^  IdentityFile "\(.*\)"$|\1|p' "$1"
}

# named_keys <config>: the files in ~/.ssh a rendered config names, sorted, each once, as it writes
# them: the public keys of its SSH keys on Windows, their private keys on Android, and the PEM
# hosts' keys. A file named anywhere else is left out, and then missing from what a test expects.
named_keys() {
    key_files "$1" | sed -n 's|^~/\.ssh/||p' | sort -u
}

# The system's ssh, never ~/.local/bin's wrapper of Windows' ssh.exe.
ssh_bin="$(PATH="$SYSTEM_PATH" command -v ssh || true)"

# resolved_files <config>: the files in ~/.ssh OpenSSH opens for the config's hosts, sorted, each
# once. `ssh -G` prints an IdentityFile before OpenSSH expands its `%` tokens, which it does only
# once it has connected, so each host connects through a ProxyCommand that exits at once, and
# `ssh -v` names each file it loads, on lines ending in CR LF, before the connection fails, which
# makes ssh exit 255. With -F it reads no other config, and creates no ~/.ssh. Without an OpenSSH client, the files the
# config's IdentityFile lines name, `%%` read as `%`.
resolved_files() {
    local config="$1" alias
    if [[ -z "$ssh_bin" ]]; then
        named_keys "$config" | sed 's/%%/%/g' | sort -u
        return 0
    fi
    sed -n 's/^Host \(.*\)$/\1/p' "$config" | sort -u | while IFS= read -r alias; do
        SHELL=/bin/sh "$ssh_bin" -v -F "$config" -o BatchMode=yes -o ProxyCommand=true \
            -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null "$alias" </dev/null 2>&1 | tr -d '\r' |
            sed -n 's|^debug1: identity file .*/\.ssh/\(.*\) type -\{0,1\}[0-9]\{1,\}$|\1|p' |
            awk 'previous != "" && $0 == previous "-cert" { next } { previous = $0; print }' || true
    done | sort -u
}

# --- Each Host on a line of its own -------------------------------------------------------------

HEADER_RE='^#+ PEM #+$'
before=$FAILURES
for device in "${DEVICES[@]}"; do
    for platform in windows android; do
        config="$TMP/config-$device-$platform"
        # given the device note's PEM hosts
        # when
        if ! render "$device" "$platform" "$SSH_CONFIG" >"$config" 2>"$TMP/render-err-$device-$platform"; then
            fail "$device on $platform: the SSH config does not render: $(cat "$TMP/render-err-$device-$platform")"
            command rm -f "$config"
            continue
        fi

        # then the PEM header ends its line, the PEM hosts' Host lines are lines of their own, one for
        # each PEM host a writer saves the key of and no other, and nothing from the header on runs
        # into a Host
        sed -n '/^###### PEM/,$p' "$config" >"$TMP/pem"
        header="$(head -n 1 "$TMP/pem")"
        [[ "$header" =~ $HEADER_RE ]] || fail "$device on $platform: the PEM header runs on: '$header'"
        got_hosts="$(sed -n 's/^Host //p' "$TMP/pem" | sort | paste -sd' ' -)"
        want_hosts="$(tr ' ' '\n' <<<"${PEM_HOSTS[$device]}" | sed '/^$/d' | sort | paste -sd' ' -)"
        [[ "$got_hosts" == "$want_hosts" ]] ||
            fail "$device on $platform: the PEM hosts are '$got_hosts', not '$want_hosts', each on a line of its own"
        if glued="$(grep -E '.Host ' "$TMP/pem")"; then
            fail "$device on $platform: a Host runs on from the line before it: $(tr '\n' ' ' <<<"$glued")"
        fi
        # and no key file has the extension twice, a `:` in its path, or a `%` not written `%%`
        if doubled="$(grep -iF '.pem.pem' "$config")"; then
            fail "$device on $platform: a key file has the extension twice: $(tr '\n' ' ' <<<"$doubled")"
        fi
        if colons="$(key_files "$config" | grep -F ':')"; then
            fail "$device on $platform: a key path holds a ':': $(tr '\n' ' ' <<<"$colons")"
        fi
        if percents="$(key_files "$config" | sed 's/%%//g' | grep -F '%')"; then
            fail "$device on $platform: a key path holds a '%' OpenSSH would expand: $(tr '\n' ' ' <<<"$percents")"
        fi
        # and a warning names each key it gives no host
        IFS='|' read -ra left_out <<<"${LEFT_OUT[$device]:-}"
        for host in "${left_out[@]}"; do
            grep -qF "[ssh-config] WARN: left out the $host: " "$TMP/render-err-$device-$platform" ||
                fail "$device on $platform: no warning says the config left out the $host"
        done
    done
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "Windows' and Android's SSH configs put the PEM header and each PEM host's Host on lines of their own, give no host to a key no writer saves, with a warning, and name no key with the extension twice, a ':' in its path, or a '%' OpenSSH would expand"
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
# config. A bad line makes it refuse the whole file.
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
    # refused <config>: OpenSSH's complaints about a config it refuses, on one line.
    refused() {
        sed -E 's/^[^:]*: //' "$TMP/ssh-err" | sort -u | awk 'NR > 1 { printf "; " } { printf "%s", $0 }'
    }

    before=$FAILURES
    for device in "${DEVICES[@]}"; do
        read -ra hosts <<<"${PEM_HOSTS[$device]} ${OTHER_HOSTS[$device]}"
        for platform in windows android; do
            # given the rendered config
            config="$TMP/config-$device-$platform"
            [[ -f "$config" ]] || continue
            # when / then OpenSSH reads it, a config with no host included
            if ! "$ssh_bin" -G -F "$config" parse-check </dev/null >/dev/null 2>"$TMP/ssh-err"; then
                fail "$device on $platform: $ssh_version refuses the whole config: $(refused)"
                continue
            fi
            for alias in "${hosts[@]}"; do
                want="${WANT[$device:$platform:$alias]}"
                # when
                if ! got="$(options "$config" "$alias" "$want")"; then
                    fail "$device on $platform: $ssh_version refuses the whole config: $(refused)"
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

    # given the percent-title device's configs, whose key paths hold `%%`
    before=$FAILURES
    for platform in windows android; do
        # when
        got="$(resolved_files "$TMP/config-percent-title-$platform" | paste -sd'|' -)"
        # then OpenSSH opens the files whose names hold one `%`
        want='acme@50%off.pem|laptop@50%off.ssh.pub'
        [[ "$platform" == android ]] && want='acme@50%off.pem|laptop@50%off.ssh'
        [[ "$got" == "$want" ]] || fail "percent-title on $platform: OpenSSH opens '$got', not '$want'"
    done
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "$ssh_version opens the key file whose name holds a '%', which the config writes '%%'"
    fi
fi

# --- The Windows writers, under pwsh ------------------------------------------------------------

# run_writer <script> <home>: runs a rendered writer with <home> as the home folder, its output in
# $TMP/writer-out and $TMP/writer-err; fails when pwsh does or reports an error.
run_writer() {
    HOME="$2" pwsh -NoProfile -NonInteractive -File "$1" >"$TMP/writer-out" 2>"$TMP/writer-err" &&
        [[ ! -s "$TMP/writer-err" ]]
}

# run_windows_writers <device> <home>: runs both Windows writers of the device, the public keys'
# first, as chezmoi does, their output in $TMP/windows-out; fails when either does.
run_windows_writers() {
    local name
    : >"$TMP/windows-out"
    for name in run_after_windows-001-create-ssh-public-keys run_after_windows-002-create-ssh-pems; do
        run_writer "$TMP/$name-$1.ps1" "$2" || {
            cat "$TMP/writer-out" "$TMP/writer-err" >>"$TMP/windows-out"
            return 1
        }
        cat "$TMP/writer-out" >>"$TMP/windows-out"
    done
}

# snapshot <home>: each entry of <home>/.ssh, the folder included, with its mode, size, inode and
# modification time, which anything written there changes; nothing when there is no ~/.ssh.
snapshot() {
    if [[ -d "$1/.ssh" ]]; then
        find "$1/.ssh" -printf '%P|%m|%s|%i|%T@\n'
    fi | sort
}

# saved_files <home>: the files and folders in <home>/.ssh, sorted.
saved_files() {
    if [[ -d "$1/.ssh" ]]; then
        find "$1/.ssh" -mindepth 1 -printf '%P\n'
    fi | sort
}

# Each writer names a file only in a single-quoted -Name literal, a quote inside it doubled as
# PowerShell reads one, never one that holds a `:`, which Windows reads as a stream of the file
# before it, and gives each key as base64 alone, which nothing in PowerShell expands. This needs no
# pwsh.
SAVE_RE="^Save-KeyFile -Prefix 'windows-(ssh|pem)-keys' -Name '([^':]|'')*' -Content '[A-Za-z0-9+/]*={0,2}'\$"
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
        # then every key it saves is a call with a literal name without a `:` and a base64 key, a
        # comment that names the call aside
        grep -v '^[[:space:]]*#' "$TMP/$name-$device.ps1" | grep 'Save-KeyFile -' >"$TMP/calls" || true
        calls="$(wc -l <"$TMP/calls")"
        literals="$(grep -cE "$SAVE_RE" "$TMP/calls" || true)"
        [[ "$calls" == "$literals" ]] ||
            fail "$device: $name saves $calls keys, $literals of them with a literal name without a ':' and a base64 key: $(tr '\n' ' ' <"$TMP/calls")"
        BUILT[$name]=$((${BUILT[$name]:-0} + literals))
    done
done
# and each writer saves a key for some device, so the check above looked at something
for writer in "$PUB_WRITER" "$PEM_WRITER"; do
    name="$(basename "$writer" .ps1.tmpl)"
    [[ "${BUILT[$name]:-0}" -gt 0 ]] || fail "$name saves no key for any device, so none was checked"
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Windows writers name each file in a literal, none with a ':', and give each key as base64"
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
        # given the device's Windows config and writers, the files OpenSSH opens for its hosts, and
        # an empty home
        config="$TMP/config-$device-windows"
        [[ -f "$config" && -f "$TMP/run_after_windows-002-create-ssh-pems-$device.ps1" ]] || continue
        resolved_files "$config" >"$TMP/resolved-$device-windows"
        home="$TMP/home-$device"
        mkdir -p "$home"
        # when both run
        if ! run_windows_writers "$device" "$home"; then
            fail "$device: the Windows writers fail: $(cat "$TMP/windows-out")"
            continue
        fi
        # then they save exactly the files OpenSSH opens: no file named after a title's `<type>:`,
        # which pwsh on Linux would write as it is, and none for a key the config gives no host
        saved_files "$home" >"$TMP/written-$device"
        cmp -s "$TMP/resolved-$device-windows" "$TMP/written-$device" ||
            fail "$device: the Windows writers saved '$(paste -sd'|' "$TMP/written-$device")', OpenSSH opens '$(paste -sd'|' "$TMP/resolved-$device-windows")'"
        # and each holds its key and one LF newline, byte for byte, no BOM, no blank line, nothing
        # expanded
        while IFS= read -r key; do
            [[ -f "$home/.ssh/$key" ]] || continue
            want_content "$key" | cmp -s - "$home/.ssh/$key" ||
                fail "$device: ~/.ssh/$key does not hold its key and one LF newline alone: $(od -c "$home/.ssh/$key" | head -n 3 | tr -s ' \n' ' ')"
        done <"$TMP/resolved-$device-windows"
        # and they say each file they wrote, and no key
        while IFS= read -r key; do
            prefix=windows-ssh-keys
            [[ "$key" == *.[pP][eE][mM] ]] && prefix=windows-pem-keys
            grep -qxF "[$prefix] wrote \"$home/.ssh/$key\"" "$TMP/windows-out" ||
                fail "$device: the Windows writers do not say they wrote ~/.ssh/$key: $(tr '\n' ' ' <"$TMP/windows-out")"
        done <"$TMP/resolved-$device-windows"
        if leaks "$TMP/windows-out"; then
            fail "$device: the Windows writers print a key"
        fi

        # when they run again
        snapshot "$home" >"$TMP/windows-snapshot"
        if ! run_windows_writers "$device" "$home"; then
            fail "$device: the Windows writers fail on their second run: $(cat "$TMP/windows-out")"
            continue
        fi
        # then nothing in ~/.ssh changes, and they say nothing
        snapshot "$home" | cmp -s "$TMP/windows-snapshot" - || fail "$device: a second run of the Windows writers changes ~/.ssh"
        [[ ! -s "$TMP/windows-out" ]] || fail "$device: a second run of the Windows writers says '$(tr '\n' ' ' <"$TMP/windows-out")'"
    done
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Windows writers save exactly the public keys and PEM keys OpenSSH opens, each its key and one LF newline byte for byte, say so, never print a key, and a second run writes and says nothing"
    fi

    # given the test device's home after those runs, the first PEM key replaced by another, and a
    # file a run cut short left behind
    home="$TMP/home-testdevice"
    if [[ -f "$home/.ssh/Test PEM Key.pem" ]]; then
        before=$FAILURES
        first="$home/.ssh/Test PEM Key.pem"
        printf '%s\n' 'fixture-other-placeholder' >"$first"
        : >"$home/.ssh/.key-writer.ab12cd34.ef5"
        # when
        if ! run_windows_writers testdevice "$home"; then
            fail "testdevice: the Windows writers fail on a changed ~/.ssh: $(cat "$TMP/windows-out")"
        else
            # then the changed key is written again, and said so, and nothing else, and the leftover
            # is gone
            want_content 'Test PEM Key.pem' | cmp -s - "$first" || fail "the Windows writers must write a changed key again"
            [[ "$(cat "$TMP/windows-out")" == "[windows-pem-keys] wrote \"$first\"" ]] ||
                fail "the Windows writers must say what they changed and nothing else, not '$(tr '\n' ' ' <"$TMP/windows-out")'"
            [[ ! -e "$home/.ssh/.key-writer.ab12cd34.ef5" ]] || fail "the Windows writers must delete what a run cut short left"
        fi
        if [[ "$FAILURES" -eq "$before" ]]; then
            pass "the Windows writers write a changed key again, say so, and delete what a run cut short left"
        fi
    fi

    # given a folder where the standard-titles device's first PEM key goes
    if [[ -f "$TMP/run_after_windows-002-create-ssh-pems-standard-titles.ps1" ]]; then
        before=$FAILURES
        home="$TMP/home-folder"
        mkdir -p "$home/.ssh/acme@deploy.pem"
        # when
        if run_windows_writers standard-titles "$home"; then
            fail "the Windows PEM writer must fail when a folder stands where a key goes"
        fi
        # then the folder receives nothing, nothing staged is left in ~/.ssh, and no key is printed
        if [[ -n "$(find "$home/.ssh/acme@deploy.pem" -mindepth 1)" ]]; then
            fail "the Windows PEM writer must not write a key into a folder that stands where the key goes"
        fi
        if [[ -n "$(find "$home/.ssh" -maxdepth 1 -name '.key-writer.*')" ]]; then
            fail "the Windows PEM writer must delete the key it could not move into place"
        fi
        if leaks "$TMP/windows-out"; then
            fail "the Windows PEM writer prints a key when it fails"
        fi
        if [[ "$FAILURES" -eq "$before" ]]; then
            pass "the Windows PEM writer fails when a folder stands where a key goes, writing nothing into it and leaving nothing staged behind"
        fi
    fi
fi

# --- The Android writers, under bash ------------------------------------------------------------

TERMUX_SHEBANG='#!/data/data/com.termux/files/usr/bin/bash'

# run_android_writers <device> <home>: runs the device's rendered Android writers, the SSH keys'
# first, as chezmoi does, each that renders a script, under the bash running this, with <home> as
# the home folder and nothing of the developer's on PATH; their output in $TMP/android-out and
# $TMP/android-err. Fails when either does.
run_android_writers() {
    local writer
    : >"$TMP/android-out"
    : >"$TMP/android-err"
    for writer in ssh pem; do
        grep -q '[^[:space:]]' "$TMP/android-$writer-writer-$1.sh" || continue
        HOME="$2" PATH="$SYSTEM_PATH" "$BASH" "$TMP/android-$writer-writer-$1.sh" >>"$TMP/android-out" 2>>"$TMP/android-err" ||
            return 1
    done
}

# android_files <resolved files>: the files the Android writers save, sorted: each file OpenSSH
# opens, and beside each SSH key's private key its public key.
android_files() {
    awk '{ print } tolower($0) ~ /\.ssh$/ { print $0 ".pub" }' "$1" | sort
}

# want_mode <file>: the mode a key file must have, 644 for a public key and 600 for any other.
want_mode() {
    if [[ "$1" == *.pub ]]; then echo 644; else echo 600; fi
}

before=$FAILURES
for device in "${DEVICES[@]}"; do
    # given the device's Android config and writers, the files OpenSSH opens for its hosts, and an
    # empty home
    config="$TMP/config-$device-android"
    [[ -f "$config" ]] || continue
    rendered=true
    for writer in ssh pem; do
        template="$ANDROID_SSH_WRITER"
        [[ "$writer" == pem ]] && template="$ANDROID_PEM_WRITER"
        script="$TMP/android-$writer-writer-$device.sh"
        if ! render "$device" android "$template" >"$script" 2>"$TMP/android-render-err"; then
            fail "$device: the Android $writer writer does not render: $(cat "$TMP/android-render-err")"
            rendered=false
            continue
        fi
        if leaks "$TMP/android-render-err"; then
            fail "$device: rendering the Android $writer writer prints a key"
        fi
        if grep -q '[^[:space:]]' "$script"; then
            first_line="$(head -n 1 "$script")"
            [[ "$first_line" == "$TERMUX_SHEBANG" ]] ||
                fail "$device: the Android $writer writer's first line is '$first_line', not Termux's bash"
        fi
    done
    [[ "$rendered" == true ]] || continue
    resolved_files "$config" >"$TMP/resolved-$device-android"
    android_files "$TMP/resolved-$device-android" >"$TMP/android-files-$device"
    home="$TMP/android-home-$device"
    mkdir -p "$home"

    # when
    if ! run_android_writers "$device" "$home"; then
        fail "$device: the Android writers fail: $(cat "$TMP/android-err")"
        continue
    fi

    # then the home holds ~/.ssh and the files OpenSSH opens, with each SSH key's public key, and
    # nothing else, and nothing at all when there is no key to save
    if [[ -s "$TMP/android-files-$device" ]]; then
        { printf '%s\n' '.ssh'; sed 's|^|.ssh/|' "$TMP/android-files-$device"; } | sort >"$TMP/android-want"
    else
        : >"$TMP/android-want"
    fi
    find "$home" -mindepth 1 -printf '%P\n' | sort >"$TMP/android-got"
    cmp -s "$TMP/android-want" "$TMP/android-got" ||
        fail "$device: the Android writers left '$(paste -sd'|' "$TMP/android-got")' in the home, not '$(paste -sd'|' "$TMP/android-want")'"
    # and ~/.ssh is its owner's alone, each private key and PEM key too, while each public key is
    # 644, and each holds its key and one newline
    if [[ -d "$home/.ssh" ]]; then
        ssh_mode="$(stat -c %a "$home/.ssh")"
        [[ "$ssh_mode" == 700 ]] || fail "$device: the Android writers leave ~/.ssh at $ssh_mode, not 700"
    fi
    : >"$TMP/android-err-want"
    while IFS= read -r key; do
        key_file="$home/.ssh/$key"
        [[ -f "$key_file" ]] || continue
        key_mode="$(stat -c %a "$key_file")"
        [[ "$key_mode" == "$(want_mode "$key")" ]] ||
            fail "$device: the Android writers leave ~/.ssh/$key at $key_mode, not $(want_mode "$key")"
        want_content "$key" | cmp -s - "$key_file" ||
            fail "$device: ~/.ssh/$key does not hold its key and one newline alone"
        prefix=android-ssh-keys
        [[ "$key" == *.[pP][eE][mM] ]] && prefix=android-pem-keys
        printf '[%s] wrote "%s"\n' "$prefix" "$key_file" >>"$TMP/android-err-want"
    done <"$TMP/android-files-$device"
    # and they say each file they wrote, on stderr, and nothing else, no key included
    sort -o "$TMP/android-err-want" "$TMP/android-err-want"
    sort "$TMP/android-err" | cmp -s "$TMP/android-err-want" - ||
        fail "$device: the Android writers say '$(paste -sd'|' "$TMP/android-err")', not one 'wrote' per file"
    [[ ! -s "$TMP/android-out" ]] || fail "$device: the Android writers print on stdout"
    if leaks "$TMP/android-out" "$TMP/android-err"; then
        fail "$device: the Android writers print a key"
    fi

    # when they run again
    snapshot "$home" >"$TMP/android-snapshot"
    if ! run_android_writers "$device" "$home"; then
        fail "$device: the Android writers fail on their second run: $(cat "$TMP/android-err")"
        continue
    fi
    # then nothing in ~/.ssh changes, the folder included, and they say nothing
    snapshot "$home" | cmp -s "$TMP/android-snapshot" - ||
        fail "$device: a second run of the Android writers changes ~/.ssh"
    if [[ -s "$TMP/android-out" || -s "$TMP/android-err" ]]; then
        fail "$device: a second run of the Android writers says '$(cat "$TMP/android-out" "$TMP/android-err")'"
    fi
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Android writers save exactly the key files OpenSSH opens for each host, the quoted title's included, with each SSH key's public key, private keys and PEM keys 600 and public keys 644 in a 700 ~/.ssh, each holding its key and one newline, say so once per file, never print a key, and a second run writes and says nothing"
fi

# given the test device's home after those runs, ~/.ssh opened to others, the first PEM key replaced
# by another, the second opened to others, the first SSH key's private key opened to others and its
# public key closed to them, and a file a run cut short left behind
home="$TMP/android-home-testdevice"
if [[ -f "$home/.ssh/Test PEM Key.pem" && -f "$home/.ssh/Second PEM Key.pem" && -f "$home/.ssh/Test SSH Key.ssh.pub" ]]; then
    before=$FAILURES
    first="$home/.ssh/Test PEM Key.pem"
    second="$home/.ssh/Second PEM Key.pem"
    private="$home/.ssh/Test SSH Key.ssh"
    public="$home/.ssh/Test SSH Key.ssh.pub"
    chmod 755 "$home/.ssh"
    printf '%s\n' 'fixture-other-placeholder' >"$first"
    chmod 644 "$second" "$private"
    chmod 600 "$public"
    inodes="$(stat -c %i "$second" "$private" "$public" | paste -sd' ' -)"
    : >"$home/.ssh/.key-writer.Ab12Cd"
    # when
    if ! run_android_writers testdevice "$home"; then
        fail "testdevice: the Android writers fail on a changed ~/.ssh: $(cat "$TMP/android-err")"
    else
        # then the folder is its owner's alone again, and the leftover is gone
        [[ "$(stat -c %a "$home/.ssh")" == 700 ]] || fail "the Android writers must make ~/.ssh 700 again"
        [[ ! -e "$home/.ssh/.key-writer.Ab12Cd" ]] || fail "the Android writers must delete what a run cut short left"
        # and the changed key is written again, 600, and said so
        want_content 'Test PEM Key.pem' | cmp -s - "$first" || fail "the Android writers must write a changed key again"
        [[ "$(stat -c %a "$first")" == 600 ]] || fail "a key written again must be 600"
        # and each key whose mode changed gets its own again, in place, and said so
        [[ "$(stat -c %a "$second")" == 600 && "$(stat -c %a "$private")" == 600 ]] ||
            fail "the Android writers must make a private key opened to others 600 again"
        [[ "$(stat -c %a "$public")" == 644 ]] || fail "the Android writers must make a public key 644 again"
        [[ "$(stat -c %i "$second" "$private" "$public" | paste -sd' ' -)" == "$inodes" ]] ||
            fail "the Android writers must not write a key whose file holds it already"
        printf '%s\n' "[android-ssh-keys] set the mode of \"$private\" to 600" \
            "[android-ssh-keys] set the mode of \"$public\" to 644" \
            "[android-pem-keys] wrote \"$first\"" \
            "[android-pem-keys] set the mode of \"$second\" to 600" >"$TMP/android-err-want"
        cmp -s "$TMP/android-err-want" "$TMP/android-err" ||
            fail "the Android writers must say what they changed and nothing else, not '$(paste -sd'|' "$TMP/android-err")'"
        if leaks "$TMP/android-out" "$TMP/android-err"; then
            fail "the Android writers print a key"
        fi
    fi
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Android writers write a changed key again, give a key or ~/.ssh opened or closed to others its mode again without rewriting the key, delete what a run cut short left, and say what they changed"
    fi
fi

# given a folder where the standard-titles device's first PEM key goes
if [[ -f "$TMP/android-pem-writer-standard-titles.sh" ]]; then
    before=$FAILURES
    home="$TMP/android-home-folder"
    mkdir -p "$home/.ssh/acme@deploy.pem"
    # when
    if run_android_writers standard-titles "$home"; then
        fail "the Android writers must fail when a folder stands where a key goes"
    fi
    # then the folder receives nothing, no half-written key is left in ~/.ssh, and no key is printed
    if [[ -n "$(find "$home/.ssh/acme@deploy.pem" -mindepth 1)" ]]; then
        fail "the Android writers must not write a key into a folder that stands where the key goes"
    fi
    if [[ -n "$(find "$home/.ssh" -maxdepth 1 -name '.key-writer.*')" ]]; then
        fail "the Android writers must delete the key they could not rename into place"
    fi
    if leaks "$TMP/android-out" "$TMP/android-err"; then
        fail "the Android writers print a key when they fail"
    fi
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "the Android writers fail when a folder stands where a key goes, writing nothing into it and leaving no half-written key behind"
    fi
fi

# given a device whose note lists no PEM host, and one whose PEM hosts no writer can save: an empty
# code block, a title naming a folder, a key holding the line that ends the Android writer's
# here-document
before=$FAILURES
for device in plain-device unusable-pems; do
    for spec in "android|$ANDROID_PEM_WRITER" "windows|$PEM_WRITER"; do
        IFS='|' read -r platform writer <<<"$spec"
        out="$TMP/pem-writer-$platform-$device"
        # when
        if ! render "$device" "$platform" "$writer" >"$out" 2>"$out.err"; then
            fail "$device: the $platform PEM writer does not render: $(cat "$out.err")"
            continue
        fi
        # then the writer renders nothing but whitespace, which chezmoi never runs
        if grep -q '[^[:space:]]' "$out"; then
            fail "$device: the $platform PEM writer renders a script though it has no key to save"
        fi
        if leaks "$out.err"; then
            fail "$device: rendering the $platform PEM writer prints a key"
        fi
    done
done
# and each writer names each key it cannot save in a warning, with the reason
for key in 'acme@empty.pem|notes hold no key' 'acme@sub/dir.pem|holds a / or a \' 'acme@end-line.pem|CHEZMOI_PEM_KEY_END'; do
    IFS='|' read -r file reason <<<"$key"
    for platform in android windows; do
        grep -F "[$platform-pem-keys] WARN: skipped \"$file\": " "$TMP/pem-writer-$platform-unusable-pems.err" 2>/dev/null |
            grep -qF "$reason" || fail "unusable-pems: no warning of the $platform PEM writer names $file, with why"
    done
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Windows and Android PEM writers render no script for a note that lists no PEM host, nor for PEM hosts they cannot save, an empty key among them, and name each of those in a warning"
fi

# --- Titles that name no key file ---------------------------------------------------------------

# given a device whose SSH key and two PEM hosts have titles giving file names that hold a `:` or a
# `/` (lib-unsafe-file-name.tmpl), beside an SSH key and a PEM host whose names are usable, and each
# key writer: the platform it renders for, its prefix, what starts the line naming a key's file, the
# names its warnings give the keys it skips, and the one file it names
UNSAFE_WRITERS=(
    "$PUB_WRITER|windows|windows-ssh-keys|Save-KeyFile -Prefix|ssh:laptop@host:22|laptop@acme.ssh.pub"
    "$PEM_WRITER|windows|windows-pem-keys|Save-KeyFile -Prefix|acme@host:2222.pem;acme@sub/dir.pem|acme@deploy.pem"
    "$ANDROID_SSH_WRITER|android|android-ssh-keys|sshFile=|ssh:laptop@host:22|laptop@acme.ssh"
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
    grep -F "$marker" "$TMP/unsafe-$name" | grep -vF '#' >"$TMP/unsafe-paths-$name" || true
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
