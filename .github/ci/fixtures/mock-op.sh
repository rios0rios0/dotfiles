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
                case "$ITEM_NAME" in
                    "Device: testdevice")
                        cat "$FIXTURES_DIR/device-testdevice.json"
                        ;;
                    "Device: plain-device")
                        # A device whose note lists no npm:, aws: or azure-sp: item
                        cat "$FIXTURES_DIR/device-plain-device.json"
                        ;;
                    "Device: standard-titles")
                        # A device whose items carry standard titles: two Docker items with no
                        # `registry name`, so their titles name the registries, one titled
                        # `<context>@<host>.docker` and one a bare host, and two PEM hosts titled
                        # `<context>@<key name>.pem`, one with the extension in capitals
                        cat "$FIXTURES_DIR/device-standard-titles.json"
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
                    "acme@it's \$(echo injected).pem") cat "$FIXTURES_DIR/pem-item-quoted.json" ;;
                    "acme@empty.pem") cat "$FIXTURES_DIR/pem-item-no-key.json" ;;
                    "acme@sub/dir.pem") cat "$FIXTURES_DIR/pem-item-slash.json" ;;
                    "acme@end-line.pem") cat "$FIXTURES_DIR/pem-item-end-line.json" ;;
                    "mine@registry.example.test.docker") cat "$FIXTURES_DIR/docker-item-standard.json" ;;
                    "registry.bare.test") cat "$FIXTURES_DIR/docker-item-bare.json" ;;
                    # The items the test device's npm:, aws: and azure-sp: lines name, placeholders
                    # only: a registry with a scope and a token, the one that replaces npmjs, a
                    # second such that is skipped, a username and password login, the default and
                    # a named AWS profile, two service principals, and an incomplete item of each
                    # type, which the templates skip
                    "Test npm Registry") cat "$FIXTURES_DIR/npm-item-scoped.json" ;;
                    "Default npm Registry") cat "$FIXTURES_DIR/npm-item-default.json" ;;
                    "Second Default npm Registry") cat "$FIXTURES_DIR/npm-item-second-default.json" ;;
                    "Incomplete npm Registry") cat "$FIXTURES_DIR/npm-item-incomplete.json" ;;
                    "Login npm Registry") cat "$FIXTURES_DIR/npm-item-login.json" ;;
                    "Default AWS Profile") cat "$FIXTURES_DIR/aws-item-default.json" ;;
                    "Named AWS Profile") cat "$FIXTURES_DIR/aws-item-named.json" ;;
                    "Incomplete AWS Profile") cat "$FIXTURES_DIR/aws-item-incomplete.json" ;;
                    "Test Service Principal") cat "$FIXTURES_DIR/azure-sp-item-first.json" ;;
                    "Second Service Principal") cat "$FIXTURES_DIR/azure-sp-item-second.json" ;;
                    "Incomplete Service Principal") cat "$FIXTURES_DIR/azure-sp-item-incomplete.json" ;;
                    # The standard-titles device's PEM hosts, whose titles already end in the
                    # extension, so the key file is the title as it is: before the *PEM* glob,
                    # which the capitals of the second would match
                    "acme@deploy.pem") cat "$FIXTURES_DIR/pem-item-standard.json" ;;
                    "acme@bastion.PEM") cat "$FIXTURES_DIR/pem-item-standard-upper.json" ;;
                    "Second PEM Key")
                        # The device note's second PEM host, which differs from the first in
                        # every field, so a test can tell the two hosts apart
                        cat "$FIXTURES_DIR/pem-item-second.json"
                        ;;
                    *PEM*)
                        # PEM entries are Secure Notes: the key in notesPlain, plus
                        # the host fields dot_ssh/config.tmpl reads
                        cat "$FIXTURES_DIR/pem-item-sample.json"
                        ;;
                    *)
                        # Individual item lookup (e.g., "Test SSH Key")
                        cat "$FIXTURES_DIR/ssh-item-sample.json"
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
