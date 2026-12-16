#!/bin/bash
set -euo pipefail

# Tests the SSH config dot_ssh/config.tmpl renders for Windows and Android, the platforms that deploy
# it, from the mock 1Password's device note: two SSH keys and two PEM hosts, each item's title
# holding a space. The PEM header and each PEM host's Host line are lines of their own, where a `-}}`
# once glued the first host onto the header, a comment, and the second onto the first host's
# `IdentitiesOnly yes`. And the system's OpenSSH reads the file, giving each PEM host its own
# hostname, user and key, and a key path with a space in it whole. A glued host, or an unquoted path
# with a space, made OpenSSH refuse the whole file, and with it every host in it.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MOCK_OP="$REPO_ROOT/.github/ci/fixtures/mock-op.sh"
SSH_CONFIG="$REPO_ROOT/dot_ssh/config.tmpl"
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

# The PEM hosts of pem-item-sample.json and pem-item-second.json.
PEM_HOSTS=(test-server second-server)

# What OpenSSH must give each host, option by option, sorted: the two PEM hosts, and the GitHub host
# of the first SSH key, whose key path holds a space too. Windows names that key's public half and
# Android its private one. The GitHub host sets no user, so its user is the account running this.
declare -A WANT=(
    [windows:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [windows:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [windows:github.com-test]='hostname ssh.github.com|identityfile ~/.ssh/Test SSH Key.pub'
    [android:test-server]='hostname 192.168.1.1|identityfile ~/.ssh/Test PEM Key.pem|user ubuntu'
    [android:second-server]='hostname 192.168.1.2|identityfile ~/.ssh/Second PEM Key.pem|user ec2-user'
    [android:github.com-test]='hostname github.com|identityfile ~/.ssh/Test SSH Key'
)

# render <platform>: the SSH config rendered for the platform.
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "${DATA[$1]}" <"$SSH_CONFIG"
}

# --- Each Host on a line of its own -------------------------------------------------------------

HEADER_RE='^#+ PEM #+$'
before=$FAILURES
for platform in windows android; do
    # given the device note's two SSH keys and two PEM hosts
    # when
    if ! render "$platform" >"$TMP/config-$platform" 2>"$TMP/render-err"; then
        fail "$platform: the SSH config does not render: $(cat "$TMP/render-err")"
        command rm -f "$TMP/config-$platform"
        continue
    fi

    # then the PEM header ends its line, each PEM host's Host line is one of its own, and nothing
    # from the header on runs into a Host
    sed -n '/^###### PEM/,$p' "$TMP/config-$platform" >"$TMP/pem-$platform"
    header="$(head -n 1 "$TMP/pem-$platform")"
    [[ "$header" =~ $HEADER_RE ]] || fail "$platform: the PEM header runs on: '$header'"
    for alias in "${PEM_HOSTS[@]}"; do
        lines="$(grep -cxF "Host $alias" "$TMP/pem-$platform" || true)"
        [[ "$lines" == 1 ]] || fail "$platform: 'Host $alias' is a line of its own $lines times, not once"
    done
    if glued="$(grep -E '.Host ' "$TMP/pem-$platform")"; then
        fail "$platform: a Host runs on from the line before it: $(tr '\n' ' ' <<<"$glued")"
    fi
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "Windows' and Android's SSH configs put the PEM header and each PEM host's Host on lines of their own"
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
    for platform in windows android; do
        # given the rendered config
        [[ -f "$TMP/config-$platform" ]] || continue
        for alias in "${PEM_HOSTS[@]}" github.com-test; do
            want="${WANT[$platform:$alias]}"
            # when
            if ! got="$(options "$TMP/config-$platform" "$alias" "$want")"; then
                complaints="$(sed -E 's/^[^:]*: //' "$TMP/ssh-err" | sort -u |
                    awk 'NR > 1 { printf "; " } { printf "%s", $0 }')"
                fail "$platform: $ssh_version refuses the whole config: $complaints"
                continue 2
            fi
            # then
            [[ "$got" == "$want" ]] || fail "$platform: OpenSSH gives $alias '$got', not '$want'"
        done
    done
    if [[ "$FAILURES" -eq "$before" ]]; then
        pass "$ssh_version reads both configs, gives each PEM host its own hostname, user and key, and each key path whole"
    fi
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-ssh-config] all SSH config tests passed" >&2
fi
exit $EXIT_CODE
