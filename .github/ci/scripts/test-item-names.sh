#!/bin/bash
set -euo pipefail

# Tests how a device note's lines name their 1Password items ("Item names" in AGENTS.md): a line is
# its item's title, `<type>:<context>@<target>`, and a line of the old shape,
# `<type>:<context>@<target>.<type>`, still names the item `<context>@<target>.<type>` until the item
# and the line are renamed together. Covers the parser every template reads a line through
# (lib-note-line.tmpl); the file a title gives (lib-item-file-name.tmpl and lib-pem-file-name.tmpl),
# never with the title's `<type>:`, which Windows reads as a stream of the file before it, and the
# same for both shapes; the names no key file may have (lib-unsafe-file-name.tmpl); the warnings
# (run_after_zz-warn-old-item-names.tmpl), once a line, from that script alone: about each line of
# the old shape, naming a title that keeps the item's files where they are, and about each `gpg:`
# line, whose key the dotfiles no longer import; every template that reads the note rendering the
# same files for the same items titled either way: the mock 1Password's standard-titles device,
# which lists them the new way, and its old-titles device, which lists them the old way; and no
# template asking 1Password for the item a `gpg:` line names.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
MOCK_OP="$REPO_ROOT/.github/ci/fixtures/mock-op.sh"
WARNER="$REPO_ROOT/.chezmoiscripts/run_after_zz-warn-old-item-names.tmpl"
EXIT_CODE=0
FAILURES=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "[test-item-names] testing how a device note names its items..." >&2

pass() { echo "[test-item-names] PASS: $1" >&2; }
fail() { echo "[test-item-names] FAIL: $1" >&2; EXIT_CODE=1; FAILURES=$((FAILURES + 1)); }

for tool in chezmoi jq; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "[test-item-names] FAIL: $tool is not on PATH" >&2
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
declare -A PLATFORM=(
    [linux]='"chezmoi":{"os":"linux","kernel":{"osrelease":"6.6.87.2-microsoft-standard-WSL2","ostype":"Linux","version":"#1 SMP"}}'
    [windows]='"chezmoi":{"os":"windows"}'
    [android]='"chezmoi":{"os":"android","kernel":{"osrelease":"5.15.0-android13","ostype":"Linux","version":"#1 SMP"}}'
)

# render <device> <platform> <template> [<execute-template option>...]: the template rendered for the
# device on the platform, its warnings in $TMP/render-err.
render() {
    local device="$1" platform="$2" template="$3"
    shift 3
    chezmoi execute-template --config "$TMP/chezmoi.yaml" "$@" \
        --override-data "{\"deviceName\":\"$device\",${PLATFORM[$platform]}}" <"$REPO_ROOT/$template" 2>"$TMP/render-err"
}

# each <template text> <cases as a JSON array>: the template text rendered once for each case, given
# as `.`, one output a line. No 1Password call is made.
each() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "$(jq -cn --argjson c "$2" '{cases: $c}')" \
        "{{ range .cases }}$1{{ \"\\n\" }}{{ end }}"
}

# --- The parser ---------------------------------------------------------------------------------

# Each line, and what lib-note-line.tmpl makes of it: the type before the first `:`, and the title,
# which is the line itself unless the line is of the old shape, its name ending in its own type
# again, in any case. Then the title is the name, trimmed as the templates before it trimmed it.
lines=(
    'ssh:laptop@acme'
    'ssh:laptop@acme.ssh'
    'pem:acme@bastion.PEM'
    'azure-sp:acme@acmecorp'
    'azure-sp:acme@acmecorp.azure-sp'
    '  docker:mine@registry.example.test:5000  '
    'docker:mine@registry.example.test:5000.docker'
    'ssh: laptop@acme.ssh'
    'aws:acme@prod.AWS'
    'npm:acme@frontend.npmrc'
    'ssh:Test SSH Key'
    'a line with no type'
    ''
)
want=(
    '{"oldShape":false,"title":"ssh:laptop@acme","type":"ssh"}'
    '{"oldShape":true,"title":"laptop@acme.ssh","type":"ssh"}'
    '{"oldShape":true,"title":"acme@bastion.PEM","type":"pem"}'
    '{"oldShape":false,"title":"azure-sp:acme@acmecorp","type":"azure-sp"}'
    '{"oldShape":true,"title":"acme@acmecorp.azure-sp","type":"azure-sp"}'
    '{"oldShape":false,"title":"docker:mine@registry.example.test:5000","type":"docker"}'
    '{"oldShape":true,"title":"mine@registry.example.test:5000.docker","type":"docker"}'
    '{"oldShape":true,"title":"laptop@acme.ssh","type":"ssh"}'
    '{"oldShape":true,"title":"acme@prod.AWS","type":"aws"}'
    '{"oldShape":false,"title":"npm:acme@frontend.npmrc","type":"npm"}'
    '{"oldShape":false,"title":"ssh:Test SSH Key","type":"ssh"}'
    '{"oldShape":false,"title":"a line with no type","type":""}'
    '{"oldShape":false,"title":"","type":""}'
)
before=$FAILURES
# given the lines
cases="$(printf '%s\n' "${lines[@]}" | jq -R . | jq -cs .)"
# when
if ! got="$(each '{{ includeTemplate "lib-note-line.tmpl" . }}' "$cases" 2>"$TMP/render-err")"; then
    fail "lib-note-line.tmpl does not render: $(cat "$TMP/render-err")"
else
    # then
    mapfile -t got_lines < <(jq -cS . <<<"$got")
    for i in "${!lines[@]}"; do
        [[ "${got_lines[$i]:-}" == "${want[$i]}" ]] ||
            fail "lib-note-line.tmpl reads '${lines[$i]}' as ${got_lines[$i]:-nothing}, not ${want[$i]}"
    done
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "a line is its item's title, and one of the old shape, its name ending in its own type in any case, names the item by the name"
fi

# --- The file a title gives ---------------------------------------------------------------------

# Each item's type and title, and the file it is saved to: the title without its `<type>:`, the type
# added to the name; a title of the old shape as it is; and for a PEM key, `.pem` added only when the
# name lacks it, in any case. A title of neither shape, which only an old note could name, keeps
# the name main gave it.
files=(
    'ssh|ssh:laptop@acme|laptop@acme.ssh'
    'ssh|laptop@acme.ssh|laptop@acme.ssh'
    'ssh|SSH:laptop@acme|laptop@acme.ssh'
    'ssh|ssh:Test SSH Key|Test SSH Key.ssh'
    'ssh|Test SSH Key|Test SSH Key'
    'azure-sp|azure-sp:acme@acmecorp|acme@acmecorp.azure-sp'
    'pem|pem:acme@deploy|acme@deploy.pem'
    'pem|acme@deploy.pem|acme@deploy.pem'
    'pem|acme@bastion.PEM|acme@bastion.PEM'
    'pem|pem:acme@bastion|acme@bastion.pem'
    'pem|pem:Test PEM Key|Test PEM Key.pem'
    'pem|Test PEM Key|Test PEM Key.pem'
)
before=$FAILURES
# given the titles
cases="$(printf '%s\n' "${files[@]}" | jq -R 'split("|") | {type: .[0], title: .[1]}' | jq -cs .)"
# when
if ! got="$(each '{{ if eq .type "pem" }}{{ includeTemplate "lib-pem-file-name.tmpl" .title | trim }}{{ else }}{{ includeTemplate "lib-item-file-name.tmpl" . | trim }}{{ end }}' \
    "$cases" 2>"$TMP/render-err")"; then
    fail "lib-item-file-name.tmpl or lib-pem-file-name.tmpl does not render: $(cat "$TMP/render-err")"
else
    # then
    mapfile -t got_lines <<<"$got"
    for i in "${!files[@]}"; do
        IFS='|' read -r type title file <<<"${files[$i]}"
        [[ "${got_lines[$i]:-}" == "$file" ]] ||
            fail "the $type item '$title' gives the file '${got_lines[$i]:-}', not '$file'"
        [[ "${got_lines[$i]:-}" != *:* ]] || fail "the $type item '$title' gives a file name with a ':': '${got_lines[$i]}'"
    done
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "a title gives its file without its '<type>:', a new title the file its old one gave, and a PEM name '.pem' only when it lacks it"
fi

# --- The names no key file may have -------------------------------------------------------------

# A name that still holds a `:` once the title's type is gone, a `/` or a `\`, a character no
# Windows file name may hold, or a `${`, which OpenSSH reads in the SSH config as an environment
# variable, names no key file: lib-unsafe-file-name.tmpl gives the reason, and nothing for any other
# name, a quote, a command substitution, a `%`, which the config writes `%%`, and a `$` before a
# name among them. Each row is the name, a tab, and what the reason names, or nothing.
names=(
    $'laptop@acme.ssh\t'
    $'Test SSH Key.ssh\t'
    $'acme@deploy.pem\t'
    $'acme@it\'s $(echo injected).pem\t'
    $'acme@50%off.pem\t'
    $'acme@$HOME.pem\t'
    $'laptop@host:22.ssh\t:'
    $'acme@sub/dir.pem\t/'
    $'acme@sub\\dir.pem\t\\'
    $'acme@a"b.pem\t"'
    $'acme@a*b.pem\t*'
    $'acme@a?b.pem\t?'
    $'acme@a<b.pem\t<'
    $'acme@a>b.pem\t>'
    $'acme@a|b.pem\t|'
    $'acme@a\001b.pem\tcontrol character'
    $'acme@${HOME}.pem\t${'
)
before=$FAILURES
# given the names
cases="$(printf '%s\n' "${names[@]}" | jq -R 'split("\t") | {name: .[0]}' | jq -cs .)"
# when
if ! got="$(each '[{{ includeTemplate "lib-unsafe-file-name.tmpl" .name | trim }}]' "$cases" 2>"$TMP/render-err")"; then
    fail "lib-unsafe-file-name.tmpl does not render: $(cat "$TMP/render-err")"
else
    # then
    mapfile -t got_lines <<<"$got"
    for i in "${!names[@]}"; do
        IFS=$'\t' read -r name char <<<"${names[$i]}"
        reason="${got_lines[$i]:-}"
        if [[ -z "$char" ]]; then
            [[ "$reason" == '[]' ]] || fail "the name '$name' is refused: $reason"
        else
            [[ "$reason" == "[its file name holds a "*"$char"* ]] ||
                fail "the name '$name' is not refused for its '$char': '$reason'"
        fi
    done
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "a key file name holding a ':', a '/', a '\\', a character no Windows file name may hold or a '\${' is refused, with the reason, and no other name is, a '%' and a '\$' among them"
fi

# --- The warnings: the old shape, and GPG keys --------------------------------------------------

# The lines of each device's note that are of the old shape, sorted: every item's line on the
# old-titles device, though not its line of a type no template reads, which ends in its type too,
# nor its GPG line, the PEM host the standard-titles device has not renamed, and none of the others.
declare -A OLD_LINES=(
    [old-titles]='aws:acme@prod.aws|azure-sp:acme@acmecorp.azure-sp|docker:mine@registry.example.test.docker|npm:acme@frontend.npm|pem:acme@bastion.PEM|pem:acme@deploy.pem|ssh:laptop@acme.ssh'
    [standard-titles]='pem:acme@bastion.PEM'
    [testdevice]=''
    [plain-device]=''
)
# The GPG lines of each device's note, sorted, of either shape: the dotfiles import no GPG key, so
# each is a line to remove, never one to rename.
declare -A GPG_LINES=(
    [old-titles]='gpg:me@example.com.gpg'
    [standard-titles]='gpg:me@example.com'
    [testdevice]='gpg:Second GPG Key|gpg:Test GPG Key'
    [plain-device]=''
)
# count <lines joined by |>: how many lines.
count() { if [[ -z "$1" ]]; then echo 0; else tr '|' '\n' <<<"$1" | grep -c .; fi; }
before=$FAILURES
: >"$TMP/advice"
for device in old-titles standard-titles testdevice plain-device; do
    # given the device's note
    # when
    if ! output="$(render "$device" linux .chezmoiscripts/run_after_zz-warn-old-item-names.tmpl)"; then
        fail "$device: the warning does not render: $(cat "$TMP/render-err")"
        continue
    fi
    # then it renders to nothing, so chezmoi never runs it, and warns once about each line of the
    # old shape and once about each GPG line, and about nothing else
    [[ -z "${output//[[:space:]]/}" ]] || fail "$device: the warning renders '$output', which chezmoi would run"
    grep -F '[item-names]' "$TMP/render-err" >"$TMP/warnings-$device" || true
    warned="$(sed -n 's/.* lists "\([^"]*\)", an item name of the old shape.*/\1/p' "$TMP/warnings-$device" | sort | paste -sd'|' -)"
    [[ "$warned" == "${OLD_LINES[$device]}" ]] ||
        fail "$device: the warning names the lines '$warned', not '${OLD_LINES[$device]}'"
    gpg_warned="$(sed -n 's/.* lists "\([^"]*\)", a GPG key, which the dotfiles no longer import: remove the line .*/\1/p' \
        "$TMP/warnings-$device" | sort | paste -sd'|' -)"
    [[ "$gpg_warned" == "${GPG_LINES[$device]}" ]] ||
        fail "$device: the warning names the GPG lines '$gpg_warned', not '${GPG_LINES[$device]}'"
    expected_count=$(( $(count "${OLD_LINES[$device]}") + $(count "${GPG_LINES[$device]}") ))
    [[ "$(grep -c . "$TMP/warnings-$device")" == "$expected_count" ]] ||
        fail "$device: $(grep -c . "$TMP/warnings-$device") warnings for $expected_count lines of the old shape or GPG lines: $(cat "$TMP/warnings-$device")"
    # and each about the old shape names the title to rename the item and the line to
    sed -n 's/.* lists "\([^:"]*\):[^"]*", an item name of the old shape: rename the 1Password item "\([^"]*\)" to "\([^"]*\)", and the line to "\([^"]*\)".*/\1|\2|\3|\4/p' \
        "$TMP/warnings-$device" >>"$TMP/advice"
done
expected='[item-names] WARN: "Device: old-titles" lists "ssh:laptop@acme.ssh", an item name of the old shape: rename the 1Password item "laptop@acme.ssh" to "ssh:laptop@acme", and the line to "ssh:laptop@acme" ("Item names" in the dotfiles'"'"' AGENTS.md)'
grep -qxF "chezmoi: warning: $expected" "$TMP/warnings-old-titles" 2>/dev/null ||
    fail "the warning about 'ssh:laptop@acme.ssh' must read: $expected"
expected='[item-names] WARN: "Device: standard-titles" lists "gpg:me@example.com", a GPG key, which the dotfiles no longer import: remove the line ("Item names" in the dotfiles'"'"' AGENTS.md)'
grep -qxF "chezmoi: warning: $expected" "$TMP/warnings-standard-titles" 2>/dev/null ||
    fail "the warning about 'gpg:me@example.com' must read: $expected"
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the warning renders to nothing, names each line of the old shape once, the item's old title and its new one, and each GPG line once, as a line to remove"
fi

# Following the advice moves no file: the new title, read as a line, names the item by itself, and
# gives the file the old title gave. A PEM name whose extension was in capitals gets it in lower
# case, which Windows, where the PEM keys are written, reads as the same file.
before=$FAILURES
# given each warning's type, old title, new title and new line
cases="$(jq -R 'split("|") | {type: .[0], old: .[1], new: .[2], line: .[3]}' "$TMP/advice" | jq -cs .)"
[[ "$(jq length <<<"$cases")" == 8 ]] || fail "expected 8 warnings to follow, not $(jq length <<<"$cases")"
# when
if ! got="$(each '{{ $line := includeTemplate "lib-note-line.tmpl" .line | fromJson }}{{ if eq .type "pem" }}{{ includeTemplate "lib-pem-file-name.tmpl" .old | trim }}|{{ includeTemplate "lib-pem-file-name.tmpl" .new | trim }}{{ else }}{{ includeTemplate "lib-item-file-name.tmpl" (dict "type" .type "title" .old) | trim }}|{{ includeTemplate "lib-item-file-name.tmpl" (dict "type" .type "title" .new) | trim }}{{ end }}|{{ $line.type }}|{{ $line.title }}|{{ $line.oldShape }}' \
    "$cases" 2>"$TMP/render-err")"; then
    fail "the advice cannot be followed through the templates: $(cat "$TMP/render-err")"
else
    # then
    i=0
    while IFS='|' read -r old_file new_file line_type line_title old_shape; do
        IFS='|' read -r type old new line < <(sed -n "$((i + 1))p" "$TMP/advice")
        i=$((i + 1))
        [[ "$line" == "$new" ]] || fail "the warning about '$old' names the line '$line' and the title '$new', which must be one"
        [[ "$line_type" == "$type" && "$line_title" == "$new" && "$old_shape" == false ]] ||
            fail "the new line '$line' reads as the $line_type item '$line_title' (old shape: $old_shape), not the $type item '$new'"
        if [[ "$old_file" != "$new_file" ]]; then
            [[ "$type" == pem && "${old_file,,}" == "${new_file,,}" ]] ||
                fail "renaming '$old' to '$new' moves its file from '$old_file' to '$new_file'"
        fi
    done <<<"$got"
fi
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "following each warning keeps the item's file, a PEM extension's case aside, and the new line names the renamed item"
fi

# The warning comes from that one script: no other template says `[item-names]`, and the parser,
# which every template that reads the note runs, warns about nothing.
before=$FAILURES
mapfile -t emitters < <(cd "$REPO_ROOT" && grep -rlF --include='*.tmpl' --include='modify_*' '[item-names]' . | sort)
[[ "${emitters[*]:-}" == "./.chezmoiscripts/run_after_zz-warn-old-item-names.tmpl" ]] ||
    fail "the templates that warn about item names are '${emitters[*]:-none}', not the one script"
! grep -qE 'warnf|fail ' "$REPO_ROOT/.chezmoitemplates/lib-note-line.tmpl" ||
    fail "lib-note-line.tmpl warns or fails, so every template that reads the note would"
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the warning about item names comes from its script alone"
fi

# A real apply, in a sandbox: a source of the warning, the helpers and two other templates that read
# the same note, a home of its own, and a state file of its own. chezmoi renders the script once a
# run, and the others say nothing about item names, so each line of the old shape, and the GPG line,
# is warned about once, whatever else reads it.
before=$FAILURES
sandbox="$TMP/apply"
mkdir -p "$sandbox/source/.chezmoitemplates" "$sandbox/source/.chezmoiscripts" "$sandbox/source/dot_ssh" \
    "$sandbox/source/dot_docker" "$sandbox/home"
for lib in lib-note-line lib-onepassword lib-item-file-name lib-pem-file-name; do
    command cp "$REPO_ROOT/.chezmoitemplates/$lib.tmpl" "$sandbox/source/.chezmoitemplates/"
done
command cp "$WARNER" "$sandbox/source/.chezmoiscripts/"
command cp "$REPO_ROOT/dot_ssh/authorized_keys.tmpl" "$sandbox/source/dot_ssh/"
command cp "$REPO_ROOT/dot_docker/config.json.tmpl" "$sandbox/source/dot_docker/"
printf 'sourceDir: "%s"\ndestDir: "%s"\nonePassword:\n  command: "%s"\ndata:\n  deviceName: "old-titles"\n' \
    "$sandbox/source" "$sandbox/home" "$MOCK_OP" >"$sandbox/chezmoi.yaml"
for command in apply diff; do
    # given the old-titles device, whose note lists seven items by names of the old shape and a GPG
    # key
    # when
    if ! HOME="$sandbox/home" chezmoi "$command" --config "$sandbox/chezmoi.yaml" \
        --persistent-state "$sandbox/state.boltdb" --no-tty </dev/null >/dev/null 2>"$sandbox/$command.err"; then
        fail "chezmoi $command fails in the sandbox: $(tail -n 1 "$sandbox/$command.err")"
        continue
    fi
    # then
    warnings="$(grep -cF '[item-names]' "$sandbox/$command.err" || true)"
    distinct="$(grep -F '[item-names]' "$sandbox/$command.err" | sort -u | grep -c . || true)"
    gpg_warnings="$(grep -cF ', a GPG key, which the dotfiles no longer import' "$sandbox/$command.err" || true)"
    [[ "$warnings" == 8 && "$distinct" == 8 && "$gpg_warnings" == 1 ]] ||
        fail "chezmoi $command warns $warnings times about $distinct lines, $gpg_warnings of them about the GPG line, not once about each of the 7 lines of the old shape and the GPG line"
done
[[ -f "$sandbox/home/.ssh/authorized_keys" ]] || fail "the sandbox apply wrote no ~/.ssh/authorized_keys"
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "a real apply, and a diff, warn once about each line of the old shape and the GPG line, though other templates read the same note"
fi

# --- Both shapes render the same files ----------------------------------------------------------

# Every template that reads the note, for the platforms that deploy it: the same items, titled the
# new way and the old way, give the same bytes. The Docker config lists a second registry on the
# standard-titles device, and the git identity writers name each item's title in a comment, so
# those two compare below, on their own.
same=(
    'dot_ssh/config.tmpl windows' 'dot_ssh/config.tmpl android'
    'dot_ssh/authorized_keys.tmpl linux' 'dot_ssh/authorized_keys.tmpl android'
    'dot_ssh/allowed_signers.tmpl windows' 'dot_ssh/allowed_signers.tmpl android'
    'dot_config/git/allowed_signers.tmpl linux'
    'dot_gitconfig.tmpl linux' 'dot_gitconfig.tmpl windows' 'dot_gitconfig.tmpl android'
    'private_dot_npmrc.tmpl linux'
    'dot_aws/private_credentials.tmpl windows'
    'dot_azure/private_service_principal_entries.json.tmpl windows'
    '.chezmoiscripts/run_after_windows-001-create-ssh-public-keys.ps1.tmpl windows'
    '.chezmoiscripts/run_after_windows-002-create-ssh-pems.ps1.tmpl windows'
    '.chezmoiscripts/run_after_android-001-create-ssh-keys.sh.tmpl android'
    'AppData/Local/1Password/config/ssh/agent.toml.tmpl windows'
)
before=$FAILURES
for case in "${same[@]}"; do
    read -r template platform <<<"$case"
    # given the same items, titled both ways
    # when
    for device in old-titles standard-titles; do
        render "$device" "$platform" "$template" >"$TMP/out-$device" ||
            fail "$template does not render for $device on $platform: $(tail -n 1 "$TMP/render-err")"
    done
    # then
    cmp -s "$TMP/out-old-titles" "$TMP/out-standard-titles" ||
        fail "$template on $platform differs between the titles: $(diff "$TMP/out-old-titles" "$TMP/out-standard-titles" | grep '^[<>]' | head -n 4 | tr '\n' ' ')"
done
# and ~/.aws/config's modify-template, given no file
for device in old-titles standard-titles; do
    chezmoi execute-template --config "$TMP/chezmoi.yaml" --with-stdin --file "$REPO_ROOT/dot_aws/modify_config" \
        --override-data "{\"deviceName\":\"$device\",${PLATFORM[windows]}}" </dev/null >"$TMP/out-$device" 2>"$TMP/render-err" ||
        fail "dot_aws/modify_config does not render for $device: $(tail -n 1 "$TMP/render-err")"
done
cmp -s "$TMP/out-old-titles" "$TMP/out-standard-titles" || fail "dot_aws/modify_config differs between the titles"
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "every template that reads the note renders the same bytes for the same items titled the new way and the old way"
fi

before=$FAILURES
for case in '.chezmoiscripts/run_after_linux-003-write-git-identities.sh.tmpl linux' \
    '.chezmoiscripts/run_after_android-002-write-git-identities.sh.tmpl android'; do
    read -r template platform <<<"$case"
    # given the same SSH key, titled both ways
    # when
    for device in old-titles standard-titles; do
        render "$device" "$platform" "$template" >"$TMP/out-$device" ||
            fail "$template does not render for $device on $platform: $(tail -n 1 "$TMP/render-err")"
    done
    # then each names the item by its own title, and nothing else differs
    grep -qF 'from the 1Password item "laptop@acme.ssh"' "$TMP/out-old-titles" ||
        fail "$template does not name the item 'laptop@acme.ssh' for the old titles"
    sed 's/from the 1Password item "laptop@acme\.ssh"/from the 1Password item "ssh:laptop@acme"/' "$TMP/out-old-titles" |
        cmp -s - "$TMP/out-standard-titles" ||
        fail "$template on $platform differs between the titles beyond the item's title"
done
# and the Docker config gives the registry both devices list the same entry
for device in old-titles standard-titles; do
    render "$device" linux dot_docker/config.json.tmpl | jq -cS '.auths["registry.example.test"]' >"$TMP/docker-$device" ||
        fail "dot_docker/config.json.tmpl does not render for $device"
done
[[ -s "$TMP/docker-old-titles" && "$(cat "$TMP/docker-old-titles")" != null ]] &&
    cmp -s "$TMP/docker-old-titles" "$TMP/docker-standard-titles" ||
    fail "dot_docker/config.json.tmpl gives registry.example.test another entry for each title"
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the git identity writers name each item by its own title, and the Docker config gives its registry the same entry, for both titles"
fi

# --- No template reads a GPG key -----------------------------------------------------------------

# The dotfiles import no GPG key any more, since no device signs with one: every template that reads
# the note, on each platform that deploys it, asks 1Password for no item a `gpg:` line names, of
# either shape, and says nothing about such a line, which only the warning above names. The mock
# 1Password logs each call it is given, among the template's warnings.
before=$FAILURES
for device in testdevice standard-titles old-titles; do
    for case in "${same[@]}" 'dot_docker/config.json.tmpl linux' \
        '.chezmoiscripts/run_after_linux-003-write-git-identities.sh.tmpl linux' \
        '.chezmoiscripts/run_after_android-002-write-git-identities.sh.tmpl android'; do
        read -r template platform <<<"$case"
        # given the device's note, which lists a GPG key
        # when
        if ! render "$device" "$platform" "$template" >/dev/null; then
            fail "$template does not render for $device on $platform: $(tail -n 1 "$TMP/render-err")"
            continue
        fi
        # then
        if grep -E '^\[mock-op\] called with: .*(gpg:|\.gpg( |$))' "$TMP/render-err" >"$TMP/gpg-calls"; then
            fail "$template on $platform asks 1Password for the $device device's GPG key: $(head -n 1 "$TMP/gpg-calls")"
        fi
        if grep -v '^\[mock-op\]' "$TMP/render-err" | grep -iE 'gpg' >"$TMP/gpg-words"; then
            fail "$template on $platform says something about the $device device's GPG line: $(head -n 1 "$TMP/gpg-words")"
        fi
    done
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "no template that reads the note asks 1Password for a GPG key or says anything about a GPG line"
fi

# --- No path holds a title's type ---------------------------------------------------------------

# The Android SSH writer names its files from the title too. Windows' writers and the SSH config are
# checked in `make test ONLY=ssh-config`, under pwsh where it is installed.
declare -A SSH_FILES=(
    [testdevice]='Second SSH Key.ssh|Test SSH Key.ssh'
    [standard-titles]='laptop@acme.ssh'
    [old-titles]='laptop@acme.ssh'
)
before=$FAILURES
for device in testdevice standard-titles old-titles; do
    # given the device's note
    # when
    ssh_files="$(render "$device" android .chezmoiscripts/run_after_android-001-create-ssh-keys.sh.tmpl |
        sed -n "s|^sshFile='\(.*\)'\$|\1|p" | sort | paste -sd'|' -)"
    # then
    [[ "$ssh_files" == "${SSH_FILES[$device]}" ]] || fail "$device: the Android writer saves '$ssh_files', not '${SSH_FILES[$device]}'"
done
if [[ "$FAILURES" -eq "$before" ]]; then
    pass "the Android SSH writer names each file without the title's type"
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-item-names] all item name tests passed" >&2
fi
exit $EXIT_CODE
