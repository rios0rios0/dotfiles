#!/bin/sh
# Mock 1Password CLI for CI testing
# Returns deterministic JSON fixtures based on the command and arguments
#
# POSIX `sh` (not `bash`): chezmoi fork/exec's this script during
# `make test ONLY=template-render`, so the kernel reads the shebang directly.
# Termux has `/bin/sh` (Android's mksh) and `/data/data/com.termux/files/usr/bin/bash`,
# but no `/bin/bash` or `/usr/bin/env`. CI's Linux runner has `/bin/sh -> dash`.
# Sticking to POSIX (`[ ]`, `=`, no arrays) keeps this fixture executable on both.

FIXTURES_DIR="$(cd "$(dirname "$0")" && pwd)"

# Debug: log all arguments received
echo "[mock-op] called with: $*" >&2

# Strip --session flag and its value (chezmoi passes this after signin)
while [ "${1:-}" = "--session" ]; do
    shift 2
done

# Parse the command
CMD="$1"
shift

case "$CMD" in
    item)
        SUBCMD="$1"
        shift
        case "$SUBCMD" in
            get)
                # Skip flags (--format, --vault, --account) to find the positional item name
                ITEM_NAME=""
                while [ $# -gt 0 ]; do
                    case "$1" in
                        --format|--vault|--account)
                            shift
                            [ $# -gt 0 ] && shift
                            ;;
                        *)
                            if [ -z "$ITEM_NAME" ]; then
                                ITEM_NAME="$1"
                            fi
                            shift
                            ;;
                    esac
                done
                # serve <fixture>: the item, under the title it was asked for, as op answers a lookup
                # by title, so a fixture can stand for an item of either shape ("Item names" in
                # AGENTS.md). A name sed would read as more than text keeps the fixture's own title.
                serve() {
                    case "$ITEM_NAME" in
                        *[\|\&\\\"]*) cat "$1" ;;
                        *) sed 's|^  "title": ".*"\(,\{0,1\}\)$|  "title": "'"$ITEM_NAME"'"\1|' "$1" ;;
                    esac
                }
                case "$ITEM_NAME" in
                    "Device: testdevice")
                        # A device whose items carry names with spaces, of the new shape: each line
                        # is its item's title, `ssh:Test SSH Key`, though none ends in a context and
                        # a target, and two GPG lines, which only the item-names warning reads
                        cat "$FIXTURES_DIR/device-testdevice.json"
                        ;;
                    "Device: plain-device")
                        # A device whose note lists no npm:, aws: or azure-sp: item
                        cat "$FIXTURES_DIR/device-plain-device.json"
                        ;;
                    "Device: standard-titles")
                        # A device whose items carry standard titles, `<type>:<context>@<target>`,
                        # one of each type and a GPG line, but a PEM host whose line is still of the
                        # old shape, `<context>@<key name>.PEM`, with the extension in capitals, and
                        # two Docker items with no `registry name`, so their titles name the
                        # registries, one `docker:<context>@<host>` and one a bare host
                        cat "$FIXTURES_DIR/device-standard-titles.json"
                        ;;
                    "Device: old-titles")
                        # The standard-titles device's items, every one named the old way,
                        # `<context>@<target>.<type>`, but the registry named by its bare host, and
                        # a line of a type no template reads, which ends in its type too
                        cat "$FIXTURES_DIR/device-old-titles.json"
                        ;;
                    "Device: quoted-title")
                        # A device whose one PEM host's title holds a single quote and a command
                        # substitution, which each writer must take as the file's name, never as code
                        cat "$FIXTURES_DIR/device-quoted-title.json"
                        ;;
                    "Device: unusable-pems")
                        # A device whose PEM hosts no writer can save: an item whose notes hold
                        # an empty code block, a title naming a subfolder, and a key holding the
                        # line that ends the Android writer's here-document
                        cat "$FIXTURES_DIR/device-unusable-pems.json"
                        ;;
                    "Device: unsafe-names")
                        # A device whose SSH key and two PEM hosts have titles that give file names
                        # holding a `:` or a `/`, which every key writer skips, beside an SSH key and a
                        # PEM host whose names are usable
                        cat "$FIXTURES_DIR/device-unsafe-names.json"
                        ;;
                    "Device: percent-title")
                        # A device whose SSH key and PEM host have titles holding a `%`, which OpenSSH
                        # expands in an IdentityFile unless it is written `%%`, and keys holding what
                        # PowerShell would expand in a double-quoted string or end a here-string at
                        cat "$FIXTURES_DIR/device-percent-title.json"
                        ;;
                    "Device: agent-keys")
                        # A device whose note lists two SSH Key items, the first of them twice, a
                        # Secure Note and an SSH Key item without an ID under `ssh:`, and a PEM and a
                        # GPG line: the 1Password agent's config lists the two keys alone, in order
                        cat "$FIXTURES_DIR/device-agent-keys.json"
                        ;;
                    "Device: agent-none")
                        # A device whose note lists no SSH Key item the agent could offer, so no
                        # agent config at all
                        cat "$FIXTURES_DIR/device-agent-none.json"
                        ;;
                    # The standard-titles and old-titles devices' items, which a test can tell apart
                    # from the test device's, under either name
                    "docker:mine@registry.example.test" | "mine@registry.example.test.docker")
                        serve "$FIXTURES_DIR/docker-item-standard.json"
                        ;;
                    "docker:registry.bare.test") serve "$FIXTURES_DIR/docker-item-bare.json" ;;
                    "npm:acme@frontend" | "acme@frontend.npm") serve "$FIXTURES_DIR/npm-item-scoped.json" ;;
                    "aws:acme@prod" | "acme@prod.aws") serve "$FIXTURES_DIR/aws-item-named.json" ;;
                    "azure-sp:acme@acmecorp" | "acme@acmecorp.azure-sp")
                        serve "$FIXTURES_DIR/azure-sp-item-first.json"
                        ;;
                    # The quoted-title and unusable-pems devices' PEM hosts
                    "pem:acme@it's \$(echo injected)") serve "$FIXTURES_DIR/pem-item-quoted.json" ;;
                    "pem:acme@empty") serve "$FIXTURES_DIR/pem-item-no-key.json" ;;
                    "pem:acme@sub/dir") serve "$FIXTURES_DIR/pem-item-slash.json" ;;
                    "pem:acme@end-line") serve "$FIXTURES_DIR/pem-item-end-line.json" ;;
                    # The unsafe-names device's PEM host whose name holds a `:`; its SSH key whose name
                    # holds one is the default below
                    "pem:acme@host:2222") serve "$FIXTURES_DIR/pem-item-standard.json" ;;
                    # The percent-title device's SSH key and PEM host
                    "ssh:laptop@50%off") serve "$FIXTURES_DIR/ssh-item-percent.json" ;;
                    "pem:acme@50%off") serve "$FIXTURES_DIR/pem-item-percent.json" ;;
                    # The agent-keys and agent-none devices' `ssh:` items: two SSH Key items, each
                    # with an ID of its own, an SSH Key item without an ID, and a Secure Note
                    "ssh:desktop@mine") serve "$FIXTURES_DIR/ssh-key-item-desktop-mine.json" ;;
                    "ssh:desktop@acme") serve "$FIXTURES_DIR/ssh-key-item-desktop-acme.json" ;;
                    "ssh:desktop@no-id") serve "$FIXTURES_DIR/ssh-key-item-no-id.json" ;;
                    "ssh:desktop@notes") serve "$FIXTURES_DIR/secure-note-item-desktop.json" ;;
                    # The items the test device's npm:, aws: and azure-sp: lines name, placeholders
                    # only: a registry with a scope and a token, the one that replaces npmjs, a
                    # second such that is skipped, a username and password login, the default and
                    # a named AWS profile, two service principals, and an incomplete item of each
                    # type, which the templates skip
                    "npm:Test npm Registry") serve "$FIXTURES_DIR/npm-item-scoped.json" ;;
                    "npm:Default npm Registry") serve "$FIXTURES_DIR/npm-item-default.json" ;;
                    "npm:Second Default npm Registry") serve "$FIXTURES_DIR/npm-item-second-default.json" ;;
                    "npm:Incomplete npm Registry") serve "$FIXTURES_DIR/npm-item-incomplete.json" ;;
                    "npm:Login npm Registry") serve "$FIXTURES_DIR/npm-item-login.json" ;;
                    "aws:Default AWS Profile") serve "$FIXTURES_DIR/aws-item-default.json" ;;
                    "aws:Named AWS Profile") serve "$FIXTURES_DIR/aws-item-named.json" ;;
                    "aws:Incomplete AWS Profile") serve "$FIXTURES_DIR/aws-item-incomplete.json" ;;
                    "azure-sp:Test Service Principal") serve "$FIXTURES_DIR/azure-sp-item-first.json" ;;
                    "azure-sp:Second Service Principal") serve "$FIXTURES_DIR/azure-sp-item-second.json" ;;
                    "azure-sp:Incomplete Service Principal") serve "$FIXTURES_DIR/azure-sp-item-incomplete.json" ;;
                    # The standard PEM hosts: `pem:acme@deploy`, or `acme@deploy.pem` the old way,
                    # whose key file is `acme@deploy.pem` either way, and `acme@bastion.PEM`, of the
                    # old shape with the extension in capitals, whose key file is its title: before
                    # the *PEM* glob, which those capitals would match
                    "pem:acme@deploy" | "acme@deploy.pem") serve "$FIXTURES_DIR/pem-item-standard.json" ;;
                    "acme@bastion.PEM") serve "$FIXTURES_DIR/pem-item-standard-upper.json" ;;
                    "pem:Second PEM Key")
                        # The device note's second PEM host, which differs from the first in
                        # every field, so a test can tell the two hosts apart
                        serve "$FIXTURES_DIR/pem-item-second.json"
                        ;;
                    *PEM*)
                        # PEM entries are Secure Notes: the key in notesPlain, plus
                        # the host fields dot_ssh/config.tmpl reads
                        serve "$FIXTURES_DIR/pem-item-sample.json"
                        ;;
                    *)
                        # Individual item lookup (e.g., "ssh:Test SSH Key"), the SSH keys and the
                        # Docker registries of the test device among them
                        serve "$FIXTURES_DIR/ssh-item-sample.json"
                        ;;
                esac
                ;;
            *)
                echo "{}"
                ;;
        esac
        ;;
    read)
        # chezmoi runs `read --no-newline <reference> [--account <uuid>]`: the reference is the one
        # argument that is no flag, and --no-newline drops the newline op prints after the value.
        URI=""
        NO_NEWLINE=""
        while [ $# -gt 0 ]; do
            case "$1" in
                --no-newline|-n) NO_NEWLINE=1 ;;
                --account|--out-file|-o|--file-mode) [ $# -gt 1 ] && shift ;;
                -*) ;;
                *) [ -z "$URI" ] && URI="$1" ;;
            esac
            shift
        done
        case "$URI" in
            *"Wakatime"*) VALUE="stub-wakatime-value" ;;
            *) VALUE="stub-value" ;;
        esac
        if [ -n "$NO_NEWLINE" ]; then
            printf '%s' "$VALUE"
        else
            printf '%s\n' "$VALUE"
        fi
        ;;
    whoami)
        echo '{"email":"test@example.com","account_uuid":"test-uuid"}'
        ;;
    signin)
        echo "mock-session-token"
        ;;
    account)
        echo '[{"shorthand":"my","url":"https://my.1password.com","email":"test@example.com","user_uuid":"test-user-uuid","account_uuid":"test-account-uuid"}]'
        ;;
    *)
        echo "{}"
        ;;
esac

exit 0
