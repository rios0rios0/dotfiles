#!/bin/bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CI_DIR="$REPO_ROOT/.github/ci"
MOCK_OP="$CI_DIR/fixtures/mock-op.sh"
EXIT_CODE=0

echo "[test-template-render] testing template rendering with mock 1Password..." >&2

chmod +x "$MOCK_OP"

# Create a temporary chezmoi config that uses the mock op. It names this checkout as the source,
# so templates read its .chezmoidata and .chezmoitemplates rather than whatever the default source
# directory holds, or nothing at all on CI.
TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

cat > "$TMPDIR/chezmoi.yaml" <<EOF
sourceDir: "$REPO_ROOT"
onePassword:
  command: "$MOCK_OP"
data:
  deviceName: "testdevice"
EOF

export CHEZMOI_CONFIG="$TMPDIR/chezmoi.yaml"

# Templates to test with format-specific validation
declare -A TEMPLATE_CHECKS=(
    ["dot_gitconfig.tmpl"]="\\[user\\]"
    ["dot_ssh/config.tmpl"]="Host"
    ["dot_ssh/allowed_signers.tmpl"]=""
    ["dot_config/git/allowed_signers.tmpl"]=""
    ["dot_ssh/authorized_keys.tmpl"]=""
    ["dot_wakatime.cfg.tmpl"]="api_key"
)

for tmpl in "${!TEMPLATE_CHECKS[@]}"; do
    file="$REPO_ROOT/$tmpl"
    if [[ ! -f "$file" ]]; then
        echo "[test-template-render] SKIP: $tmpl (not found)" >&2
        continue
    fi

    err_file="$TMPDIR/err-$(echo "$tmpl" | tr '/' '-')"
    output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" < "$file" 2>"$err_file") || {
        echo "[test-template-render] FAIL: $tmpl (template execution failed)" >&2
        cat "$err_file" >&2 || true
        EXIT_CODE=1
        continue
    }

    # Format-specific validation
    check="${TEMPLATE_CHECKS[$tmpl]}"
    if [[ -n "$check" ]] && ! echo "$output" | grep -qE "$check"; then
        echo "[test-template-render] FAIL: $tmpl (expected pattern '$check' not found in output)" >&2
        EXIT_CODE=1
        continue
    fi

    echo "[test-template-render] PASS: $tmpl" >&2
done

# Extra regression checks for dot_ssh/config.tmpl — ensure gist aliases and the
# port-443 SSH endpoint targets stay in the rendered output (CI runs on Linux,
# so the github/gist/gitlab/bitbucket blocks render with ProxyCommand pointing
# at ssh.github.com:443 / altssh.gitlab.com:443 / altssh.bitbucket.org:443).
ssh_config_file="$REPO_ROOT/dot_ssh/config.tmpl"
if [[ -f "$ssh_config_file" ]]; then
    err_file="$TMPDIR/err-ssh-config-extra"
    if ssh_output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" < "$ssh_config_file" 2>"$err_file"); then
        for pattern in \
            "Host gist\.github\.com-" \
            "ssh\.github\.com 443" \
            "altssh\.gitlab\.com 443" \
            "altssh\.bitbucket\.org 443"
        do
            if ! echo "$ssh_output" | grep -qE "$pattern"; then
                echo "[test-template-render] FAIL: dot_ssh/config.tmpl (expected pattern '$pattern' not found)" >&2
                EXIT_CODE=1
            else
                echo "[test-template-render] PASS: dot_ssh/config.tmpl pattern '$pattern'" >&2
            fi
        done
    else
        echo "[test-template-render] FAIL: dot_ssh/config.tmpl (extra check execution failed)" >&2
        cat "$err_file" >&2 || true
        EXIT_CODE=1
    fi
fi

# Test docker config template (must be valid JSON)
docker_tmpl="$REPO_ROOT/dot_docker/config.json.tmpl"
if [[ -f "$docker_tmpl" ]]; then
    err_file="$TMPDIR/err-docker"
    if output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" < "$docker_tmpl" 2>"$err_file"); then
        if [[ -n "$output" ]] && ! echo "$output" | jq empty 2>/dev/null; then
            echo "[test-template-render] FAIL: dot_docker/config.json.tmpl (invalid JSON output)" >&2
            EXIT_CODE=1
        else
            echo "[test-template-render] PASS: dot_docker/config.json.tmpl" >&2
        fi
    else
        echo "[test-template-render] FAIL: dot_docker/config.json.tmpl (execution failed)" >&2
        cat "$err_file" >&2 || true
        EXIT_CODE=1
    fi

    # An item without `registry name` names its registry by its title ("Item names" in AGENTS.md):
    # what follows the `@` of `docker:<context>@<host>`, or the rest of a `docker:` title without
    # one, and of an old-shape title, the host in `<context>@<host>.docker`. The standard-titles
    # device lists `docker:mine@registry.example.test` and `docker:registry.bare.test`, and the
    # old-titles device the first of them the old way, `mine@registry.example.test.docker`.
    declare -A DOCKER_AUTHS=(
        [standard-titles]='registry.bare.test registry.example.test'
        [old-titles]='registry.example.test'
    )
    for device in standard-titles old-titles; do
        if output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" \
            --override-data "{\"deviceName\":\"$device\"}" <"$docker_tmpl" 2>"$err_file") &&
            [[ "$(jq -r '.auths | keys | join(" ")' <<<"$output" 2>/dev/null)" == "${DOCKER_AUTHS[$device]}" ]]; then
            echo "[test-template-render] PASS: dot_docker/config.json.tmpl names the registries of $device by their items' titles" >&2
        else
            echo "[test-template-render] FAIL: dot_docker/config.json.tmpl did not name the registries of $device '${DOCKER_AUTHS[$device]}' by their titles: ${output:-}" >&2
            cat "$err_file" >&2 || true
            EXIT_CODE=1
        fi
    done
fi

# Parse the complete shell template for both supported platforms.
for platform in linux android; do
    rendered="$TMPDIR/zshrc-$platform.zsh"
    if ! chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" \
        --override-data "{\"chezmoi\":{\"os\":\"$platform\"}}" \
        < "$REPO_ROOT/dot_zshrc.tmpl" > "$rendered" || ! zsh -n "$rendered"; then
        echo "[test-template-render] FAIL: $platform zshrc rendering/syntax" >&2
        EXIT_CODE=1
    else
        echo "[test-template-render] PASS: $platform zshrc rendering and syntax" >&2
    fi
done

# The Windows key scripts emit one `Save-KeyFile` line per ssh:/pem: entry on the device note,
# its key as base64, and the fixture has two of each, so the boundary between entries is
# exercised. A `-}}` that eats the newline there glues the next entry onto the line before it: a
# comment glued onto `Set-Content ... -Force` once made PowerShell read a parameter `Force#`, and
# only the last key was written.
for script in run_after_windows-001-create-ssh-public-keys.ps1.tmpl run_after_windows-002-create-ssh-pems.ps1.tmpl; do
    # given the device note with two entries of each type
    # when
    if ! output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" \
        --override-data '{"chezmoi": {"os": "windows"}}' \
        < "$REPO_ROOT/.chezmoiscripts/$script" 2>/dev/null); then
        echo "[test-template-render] FAIL: $script (execution failed)" >&2
        EXIT_CODE=1
        continue
    fi

    # then: one Save-KeyFile per entry, each ending its line with its key, no comment glued to code
    saves=$(grep -c '^Save-KeyFile ' <<<"$output" || true)
    unterminated=$(grep '^Save-KeyFile ' <<<"$output" | grep -cvE -- "-Content '[A-Za-z0-9+/]*={0,2}'\$" || true)
    glued=$(grep -cE '[^[:space:]]#' <<<"$output" || true)
    if [[ "$saves" = "2" ]] && [[ "$unterminated" = "0" ]] && [[ "$glued" = "0" ]]; then
        echo "[test-template-render] PASS: $script keeps each entry on a line of its own" >&2
    else
        echo "[test-template-render] FAIL: $script ($saves Save-KeyFile lines, $unterminated not ending in its key, $glued comments glued to code)" >&2
        EXIT_CODE=1
    fi
done

# The PEM writer saves each key under the name the SSH config's IdentityFile gives it: the title
# without its `pem:`, with `.pem` added only when the name lacks it, and builds no path but those
# of the writer it shares with the public keys' (lib-key-writer.ps1). The test device's titles lack
# it, the old-titles device's end in it, in any case, and the standard-titles device has one of
# each: `pem:acme@deploy`, and `acme@bastion.PEM`, still of the old shape.
# `make test ONLY=ssh-config` runs the writer itself, under pwsh.
pem_writer="$REPO_ROOT/.chezmoiscripts/run_after_windows-002-create-ssh-pems.ps1.tmpl"
shared_paths=$(grep -c 'Join-Path ' "$REPO_ROOT/.chezmoitemplates/lib-key-writer.ps1" || true)
declare -A PEM_SAVED=(
    [testdevice]='Second PEM Key.pem|Test PEM Key.pem'
    [standard-titles]='acme@bastion.PEM|acme@deploy.pem'
    [old-titles]='acme@bastion.PEM|acme@deploy.pem'
)
for device in testdevice standard-titles old-titles; do
    # given the device note's PEM entries
    # when
    if ! output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" \
        --override-data "{\"deviceName\": \"$device\", \"chezmoi\": {\"os\": \"windows\"}}" \
        < "$pem_writer" 2>/dev/null); then
        echo "[test-template-render] FAIL: the PEM writer for $device (execution failed)" >&2
        EXIT_CODE=1
        continue
    fi

    # then each key is saved under its file name, and the writer builds no other path
    saved=$(sed -n "s/^Save-KeyFile -Prefix 'windows-pem-keys' -Name '\(\([^']\|''\)*\)' -Content .*/\1/p" <<<"$output" | sort | paste -sd'|' -)
    paths=$(grep -c 'Join-Path ' <<<"$output" || true)
    doubled=$(grep -ciF '.pem.pem' <<<"$output" || true)
    if [[ "$saved" == "${PEM_SAVED[$device]}" ]] && [[ "$paths" == "$shared_paths" ]] && [[ "$doubled" == "0" ]]; then
        echo "[test-template-render] PASS: the PEM writer for $device saves '$saved' and builds no other path" >&2
    else
        echo "[test-template-render] FAIL: the PEM writer for $device saves '$saved', not '${PEM_SAVED[$device]}', builds $paths paths, not the shared writer's $shared_paths, and names $doubled files with the extension twice" >&2
        EXIT_CODE=1
    fi
done

# The Windows installer differs by one line between the device the UPS is cabled to and any
# other: only that device installs PowerPanel Business, and every device ends on Armoury Crate,
# whose service goes on installing after the script's other installers have finished.
installer="$REPO_ROOT/.chezmoiscripts/run_once_before_windows-001-install-dependencies.ps1.tmpl"
render_installer() {
    chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" \
        --override-data "{\"chezmoi\": {\"os\": \"windows\"}, \"deviceName\": \"$1\"}" < "$installer"
}

# given
ups_device="$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" '{{ .ups.device }}')"

# when
if ups_output="$(render_installer "$ups_device" 2>&1)" && other_output="$(render_installer "testdevice" 2>&1)"; then
    # then
    only_on_ups="$(diff <(printf '%s\n' "$other_output") <(printf '%s\n' "$ups_output") | grep -c '^[<>]' || true)"
    if [[ -z "$ups_device" ]]; then
        echo "[test-template-render] FAIL: .ups.device names no device" >&2
        EXIT_CODE=1
    elif [[ "$only_on_ups" = "1" ]] && grep -q '^Install-PowerPanelBusiness ' <<<"$ups_output" &&
        ! grep -q '^Install-PowerPanelBusiness' <<<"$other_output"; then
        echo "[test-template-render] PASS: only the UPS's device ($ups_device) installs PowerPanel Business" >&2
    else
        echo "[test-template-render] FAIL: the installer differs by $only_on_ups lines between $ups_device and another device" >&2
        EXIT_CODE=1
    fi
    if [[ "$(grep '^Install-' <<<"$ups_output" | tail -1)" = "Install-ArmouryCrate" ]] &&
        [[ "$(grep '^Install-' <<<"$other_output" | tail -1)" = "Install-ArmouryCrate" ]]; then
        echo "[test-template-render] PASS: every Windows device installs Armoury Crate, last" >&2
    else
        echo "[test-template-render] FAIL: Armoury Crate is not the last install on every Windows device" >&2
        EXIT_CODE=1
    fi
    if grep -q '{{' <<<"$ups_output$other_output"; then
        echo "[test-template-render] FAIL: the installer renders with template syntax left in it" >&2
        EXIT_CODE=1
    fi
else
    echo "[test-template-render] FAIL: the Windows installer does not render: $ups_output" >&2
    EXIT_CODE=1
fi

# The config guard must render to nothing for a current config -- chezmoi then
# never runs it -- and stop a config generated before a data key existed, pointing
# at `chezmoi init`.
guard="$REPO_ROOT/.chezmoiscripts/run_before_000-verify-chezmoi-config.tmpl"

# given the test config, which has every data key
# when
if output=$(chezmoi execute-template --config="$TMPDIR/chezmoi.yaml" < "$guard" 2>&1) &&
    # then
    [[ -z "${output//[[:space:]]/}" ]]; then
    echo "[test-template-render] PASS: config guard renders to nothing for a current config" >&2
else
    echo "[test-template-render] FAIL: config guard is not silent for a current config: $output" >&2
    EXIT_CODE=1
fi

# given a config generated before data.deviceName existed
printf 'onePassword:\n  command: "%s"\n' "$MOCK_OP" > "$TMPDIR/stale.yaml"
# when
if output=$(chezmoi execute-template --config="$TMPDIR/stale.yaml" < "$guard" 2>&1); then
    echo "[test-template-render] FAIL: config guard let a config without deviceName through" >&2
    EXIT_CODE=1
# then
elif grep -q 'run `chezmoi init`' <<<"$output"; then
    echo "[test-template-render] PASS: config guard stops a config without deviceName and names chezmoi init" >&2
else
    echo "[test-template-render] FAIL: config guard failed without pointing at chezmoi init: $output" >&2
    EXIT_CODE=1
fi

# On Windows the config must run op.exe itself, with OP_ACCOUNT naming the account the templates
# leave out. A config from before OP_ACCOUNT fails at its first 1Password template with "cannot
# connect to 1Password app", and one that runs the op-retry.cmd shim asks for an approval per item.
windows='{"chezmoi":{"os":"windows"}}'

# stale_windows_config <label> <onePassword.command line>: the guard must stop it and name chezmoi init.
stale_windows_config() {
    # given
    printf 'onePassword:\n  %s\ndata:\n  deviceName: "testdevice"\n' "$2" > "$TMPDIR/windows-stale.yaml"
    # when
    if output=$(chezmoi execute-template --config="$TMPDIR/windows-stale.yaml" --override-data "$windows" < "$guard" 2>&1); then
        echo "[test-template-render] FAIL: config guard let a Windows config $1 through" >&2
        EXIT_CODE=1
    # then
    elif grep -q 'OP_ACCOUNT' <<<"$output" && grep -q 'run `chezmoi init`' <<<"$output"; then
        echo "[test-template-render] PASS: config guard stops a Windows config $1 and names chezmoi init" >&2
    else
        echo "[test-template-render] FAIL: config guard failed a Windows config $1 without naming OP_ACCOUNT and chezmoi init: $output" >&2
        EXIT_CODE=1
    fi
}
stale_windows_config "from before OP_ACCOUNT" 'command: "op.exe"'
stale_windows_config "that runs the op-retry.cmd shim" "command: 'C:\\Users\\test\\.local\\bin\\op-retry.cmd'"

# given a current Windows config
cat > "$TMPDIR/windows-current.yaml" <<'EOF'
onePassword:
  command: "op.exe"
env:
  OP_ACCOUNT: "my"
data:
  deviceName: "testdevice"
EOF
# when
if output=$(chezmoi execute-template --config="$TMPDIR/windows-current.yaml" --override-data "$windows" < "$guard" 2>&1) &&
    # then
    [[ -z "${output//[[:space:]]/}" ]]; then
    echo "[test-template-render] PASS: config guard renders to nothing for a Windows config that runs op.exe with OP_ACCOUNT" >&2
else
    echo "[test-template-render] FAIL: config guard is not silent for a current Windows config: $output" >&2
    EXIT_CODE=1
fi

# Commit signing, per platform: the program git signs and verifies with, and the allowed-signers
# file it verifies against. WSL signs with Linux's ssh-keygen through the SSH agent bridge rather
# than a Windows path that depends on how 1Password was installed; Linux reads the copy in
# ~/.config/git, since .ssh is not deployed there; Windows takes the op-ssh-sign.exe on PATH (the
# Microsoft Store build's alias) before falling back to Program Files. Each render gets its own
# PATH -- the signer's directory, plus /usr/bin and /bin for the mock op -- so a WSL host, whose PATH
# reaches Windows' own WindowsApps through /mnt/c, decides nothing.
CHEZMOI="$(command -v chezmoi)"
home="$("$CHEZMOI" execute-template --config="$TMPDIR/chezmoi.yaml" '{{ .chezmoi.homeDir }}')"
mkdir -p "$TMPDIR/no-signer" "$TMPDIR/signer"
printf '#!/bin/sh\nexit 0\n' > "$TMPDIR/signer/op-ssh-sign.exe"
chmod +x "$TMPDIR/signer/op-ssh-sign.exe"
# signing <label> <PATH> <override data> <program> <allowed-signers file, as a glob>
signing() {
    local label="$1" path_dir="$2" override="$3" want_program="$4" want_allowed="$5"
    local rendered program allowed
    rendered="$(PATH="$path_dir:/usr/bin:/bin" "$CHEZMOI" execute-template --config="$TMPDIR/chezmoi.yaml" --override-data "$override" \
        < "$REPO_ROOT/dot_gitconfig.tmpl" 2>/dev/null)" || {
        echo "[test-template-render] FAIL: $label gitconfig does not render" >&2
        EXIT_CODE=1
        return
    }
    program="$(sed -n 's/^    program = "\(.*\)"$/\1/p' <<<"$rendered")"
    allowed="$(sed -n 's/^    allowedSignersFile = "\(.*\)"$/\1/p' <<<"$rendered")"
    # shellcheck disable=SC2053 # the expected file is a glob on purpose
    if [[ "$program" == "$want_program" && "$allowed" == $want_allowed ]]; then
        echo "[test-template-render] PASS: $label signs with $want_program and verifies against $allowed" >&2
    else
        echo "[test-template-render] FAIL: $label signs with '$program' and verifies against '$allowed'" >&2
        EXIT_CODE=1
    fi
}
wsl_kernel='"kernel":{"osrelease":"6.18.33.2-microsoft-standard-WSL2","ostype":"Linux","version":"#1 SMP"}'
metal_kernel='"kernel":{"osrelease":"6.11.0-generic","ostype":"Linux","version":"#1 SMP"}'
signing "WSL" "$TMPDIR/no-signer" "{\"chezmoi\":{\"os\":\"linux\",$wsl_kernel}}" \
    "ssh-keygen" "$home/.config/git/allowed_signers"
signing "bare-metal Linux" "$TMPDIR/no-signer" "{\"chezmoi\":{\"os\":\"linux\",$metal_kernel}}" \
    "op-ssh-sign" "$home/.config/git/allowed_signers"
signing "Android" "$TMPDIR/no-signer" '{"chezmoi":{"os":"android"}}' \
    "ssh-keygen" "$home/.ssh/allowed_signers"
signing "Windows with op-ssh-sign.exe on PATH" "$TMPDIR/signer" '{"chezmoi":{"os":"windows"}}' \
    "$TMPDIR/signer/op-ssh-sign.exe" 'C:/Users/*/.ssh/allowed_signers'
signing "Windows without it" "$TMPDIR/no-signer" '{"chezmoi":{"os":"windows"}}' \
    "C:/Program Files/1Password/app/8/op-ssh-sign.exe" 'C:/Users/*/.ssh/allowed_signers'

# The Linux allowed-signers file and the .ssh one render from the same fragment.
if cmp -s <("$CHEZMOI" execute-template --config="$TMPDIR/chezmoi.yaml" < "$REPO_ROOT/dot_ssh/allowed_signers.tmpl" 2>/dev/null) \
    <("$CHEZMOI" execute-template --config="$TMPDIR/chezmoi.yaml" < "$REPO_ROOT/dot_config/git/allowed_signers.tmpl" 2>/dev/null); then
    echo "[test-template-render] PASS: the Linux allowed-signers file matches the .ssh one" >&2
else
    echo "[test-template-render] FAIL: the Linux allowed-signers file differs from the .ssh one" >&2
    EXIT_CODE=1
fi

# The npm, AWS and Azure CLI files, rendered from the items the device note lists as `npm:`, `aws:`
# and `azure-sp:` lines (see "No Ciphertext in the Repository" in AGENTS.md). The test note lists two
# or more of each, and an incomplete one of each, which the templates skip with a warning. ~/.npmrc
# gets a registry with a scope (its URL lacking the final slash, its scope the @), one without a
# scope that replaces npmjs (a second such is skipped), and a username and password login, whose
# password npm reads base64-encoded; ~/.aws/credentials the default profile and a named one;
# ~/.azure/service_principal_entries.json two service principals, in the CLI's own layout, with no
# final newline. Windows deploys the AWS and Azure files, with no account named, and Linux ~/.npmrc,
# with one. A device that lists none gets npmjs alone and two empty files, which chezmoi removes.
# ~/.aws/config is a modify-template, with cases of its own below.
# render_exactly <label> <override data> <template> <expected bytes> [<warning it prints>...]
render_exactly() {
    local label="$1" override="$2" template="$3"
    shift 3
    # Rendered into a file: $(...) would drop a final newline, which is part of what is checked.
    if ! "$CHEZMOI" execute-template --config="$TMPDIR/chezmoi.yaml" --override-data "$override" \
        <"$REPO_ROOT/$template" >"$TMPDIR/rendered" 2>"$TMPDIR/rendered.err"; then
        echo "[test-template-render] FAIL: $template does not render for $label: $(tail -n 1 "$TMPDIR/rendered.err")" >&2
        EXIT_CODE=1
        return
    fi
    check_rendered "$label" "$template" "$@"
}
# modify_exactly <label> <override data> <modify-template> <the target's current bytes> <expected bytes>
#     [<warning it prints>...]: render_exactly for a modify-template, which reads the target from
#     .chezmoi.stdin. It may print the warnings given and no others: a modify-template says something
#     only when it changes the file.
modify_exactly() {
    local label="$1" override="$2" template="$3" current="$4" line warning extra=""
    shift 4
    if ! printf '%s' "$current" | "$CHEZMOI" execute-template --config="$TMPDIR/chezmoi.yaml" \
        --override-data "$override" --with-stdin --file "$REPO_ROOT/$template" \
        >"$TMPDIR/rendered" 2>"$TMPDIR/rendered.err"; then
        echo "[test-template-render] FAIL: $template does not render for $label: $(tail -n 1 "$TMPDIR/rendered.err")" >&2
        EXIT_CODE=1
        return
    fi
    while IFS= read -r line; do
        [[ "$line" == "[mock-op]"* ]] && continue
        for warning in "${@:2}"; do
            [[ "$line" == *"$warning"* ]] && continue 2
        done
        extra+=" [$line]"
    done <"$TMPDIR/rendered.err"
    if [[ -n "$extra" ]]; then
        echo "[test-template-render] FAIL: $template for $label also prints$extra" >&2
        EXIT_CODE=1
        return
    fi
    check_rendered "$label" "$template" "$@"
}
# check_rendered <label> <template> <expected bytes> [<warning it prints>...]: the last render's
# output against the bytes expected, and its stderr for each warning
check_rendered() {
    local label="$1" template="$2" expected="$3" warning missing=""
    shift 3
    for warning in "$@"; do
        grep -qF -- "$warning" "$TMPDIR/rendered.err" || missing+=" [$warning]"
    done
    if ! cmp -s "$TMPDIR/rendered" <(printf '%s' "$expected"); then
        echo "[test-template-render] FAIL: $template for $label renders [$(od -An -c "$TMPDIR/rendered" | tr -s ' \n' ' ')], not [$(printf '%s' "$expected" | od -An -c | tr -s ' \n' ' ')]" >&2
        EXIT_CODE=1
    elif [[ -n "$missing" ]]; then
        echo "[test-template-render] FAIL: $template for $label prints none of$missing" >&2
        EXIT_CODE=1
    else
        echo "[test-template-render] PASS: $template renders for $label byte for byte" >&2
    fi
}
login_password="$(printf '%s' 'fixture-npm-password-placeholder' | base64)"
npmrc="@example:registry=https://npm.example.invalid/feed/npm/registry/
//npm.example.invalid/feed/npm/registry/:_authToken=fixture-npm-token-placeholder
//mirror.example.invalid/npm/:_authToken=fixture-npm-mirror-token-placeholder
@login:registry=http://login.example.invalid:8081/repository/npm/
//login.example.invalid:8081/repository/npm/:username=fixture-npm-user-placeholder
//login.example.invalid:8081/repository/npm/:_password=$login_password
//login.example.invalid:8081/repository/npm/:email=fixture@example.invalid
registry=https://mirror.example.invalid/npm/
"
aws_credentials='[default]
aws_access_key_id = fixture-aws-key-id-default-placeholder
aws_secret_access_key = fixture-aws-secret-default-placeholder

[fixture-named-profile]
aws_access_key_id = fixture-aws-key-id-named-placeholder
aws_secret_access_key = fixture-aws-secret-named-placeholder
'
azure_principals='[
    {
        "tenant": "fixture-azure-tenant-1-placeholder",
        "client_id": "fixture-azure-client-id-1-placeholder",
        "client_secret": "fixture-azure-client-secret-1-placeholder"
    },
    {
        "tenant": "fixture-azure-tenant-2-placeholder",
        "client_id": "fixture-azure-client-id-2-placeholder",
        "client_secret": "fixture-azure-client-secret-2-placeholder"
    }
]'
render_exactly "the test device on Linux" '{"chezmoi":{"os":"linux"}}' "private_dot_npmrc.tmpl" "$npmrc" \
    '[npmrc] WARN: skipped the registry "npm:Second Default npm Registry": "npm:Default npm Registry" already replaces the default registry' \
    '[npmrc] WARN: skipped the registry "npm:Incomplete npm Registry": it needs a registry and a credential'
for platform in windows linux; do
    override="{\"chezmoi\":{\"os\":\"$platform\"}}"
    render_exactly "the test device on $platform" "$override" "dot_aws/private_credentials.tmpl" "$aws_credentials" \
        '[aws] WARN: skipped "aws:Incomplete AWS Profile"'
    render_exactly "the test device on $platform" "$override" "dot_azure/private_service_principal_entries.json.tmpl" \
        "$azure_principals" '[azure] WARN: skipped "azure-sp:Incomplete Service Principal"'
done
plain='"deviceName":"plain-device"'
render_exactly "a device that lists none" "{$plain,\"chezmoi\":{\"os\":\"linux\"}}" "private_dot_npmrc.tmpl" \
    $'registry=https://registry.npmjs.org/\n'
for template in dot_aws/private_credentials.tmpl dot_azure/private_service_principal_entries.json.tmpl; do
    render_exactly "a device that lists none" "{$plain,\"chezmoi\":{\"os\":\"windows\"}}" "$template" ""
done

# ~/.aws/config: the AWS CLI writes it too (`aws login`, `aws configure sso`), so the modify-template
# writes each item's section under a marker line and keeps every other section as it is. Each case
# hands it the file a Windows home holds: none; a profile of its own; the unmarked sections the
# template before it wrote, with the profile `aws login` added after them; the section an apply wrote
# for an item the note no longer lists, which takes along nothing but itself; the file an apply wrote;
# CRLF line endings, which it keeps; and the BOM Windows PowerShell 5.1 writes, which it keeps too,
# reading the section behind it. On a device that lists none it outputs nothing for a file holding
# only the sections an apply wrote, a BOM before them included, or for no file, and passes a file of
# its own through untouched, though it lacks a final newline.
marker="# written by chezmoi from an aws: item on this device's note; edit the item, not this section"
aws_config="[default]
$marker
region = eu-west-1

[profile fixture-named-profile]
$marker
output = json
"
own_profile='[profile acme-dev]
login_session = fixture-login-session-placeholder
region = us-east-1
'
merged="$own_profile"$'\n'"$aws_config"
legacy=$'[default]\nregion = eu-west-1\n\n[profile fixture-named-profile]\noutput = json\n\n'
gone="[profile acme-gone]"$'\n'"$marker"$'\nregion = us-west-2\n\n# acme, signed in with aws login\n'
windows='{"chezmoi":{"os":"windows"}}'
plain_windows="{$plain,\"chezmoi\":{\"os\":\"windows\"}}"
config=dot_aws/modify_config
modify_exactly "the test device with no file" "$windows" "$config" "" "$aws_config"
modify_exactly "the test device with a profile of its own" "$windows" "$config" "$own_profile" "$merged"
modify_exactly "the test device with the unmarked sections of the template before" "$windows" "$config" \
    "$legacy$own_profile" "$merged" \
    '[aws] replaced [default] in ~/.aws/config' '[aws] replaced [profile fixture-named-profile] in ~/.aws/config'
modify_exactly "the test device with the section of an item it no longer lists" "$windows" "$config" \
    "$gone$merged" $'# acme, signed in with aws login\n'"$merged" \
    '[aws] removed [profile acme-gone] from ~/.aws/config'
modify_exactly "the test device with the file an apply wrote" "$windows" "$config" "$merged" "$merged"
modify_exactly "the test device with CRLF line endings" "$windows" "$config" \
    "${own_profile//$'\n'/$'\r\n'}" "${merged//$'\n'/$'\r\n'}"
bom=$'\xef\xbb\xbf'
modify_exactly "the test device with a UTF-8 BOM before the sections an apply wrote" "$windows" "$config" \
    "$bom$aws_config" "$bom$aws_config"
modify_exactly "a device that lists none, with the sections an apply wrote" "$plain_windows" "$config" \
    "$aws_config" "" \
    '[aws] removed [default] from ~/.aws/config' '[aws] removed [profile fixture-named-profile] from ~/.aws/config'
modify_exactly "a device that lists none, with the sections an apply wrote behind a UTF-8 BOM" "$plain_windows" \
    "$config" "$bom$aws_config" "" \
    '[aws] removed [default] from ~/.aws/config' '[aws] removed [profile fixture-named-profile] from ~/.aws/config'
modify_exactly "a device that lists none, with no file" "$plain_windows" "$config" "" ""
modify_exactly "a device that lists none, with a profile of its own" "$plain_windows" "$config" \
    "${own_profile%$'\n'}" "${own_profile%$'\n'}"

# A device that lists none loses the three files on its next apply: chezmoi removes a target whose
# template renders empty, and the output of a modify-template counts the same, so ~/.aws/config goes
# when it holds only the sections an apply wrote. `chezmoi status` reports what an apply would do,
# with ` D` for a removal, here in a home of its own that still holds the files; the test device's
# home would only see them change.
# removals <device>: what chezmoi would remove of the three files from a Windows home that holds them
removals() {
    local home="$TMPDIR/home-$1" target
    rm -rf "${home:?}"
    mkdir -p "$home/.aws" "$home/.azure"
    for target in .aws/credentials .azure/service_principal_entries.json; do
        printf 'placeholder\n' >"$home/$target"
    done
    printf '%s' "$aws_config" >"$home/.aws/config"
    "$CHEZMOI" --config="$TMPDIR/chezmoi.yaml" --destination "$home" --persistent-state "$home.boltdb" \
        --override-data "{\"deviceName\":\"$1\",\"chezmoi\":{\"os\":\"windows\"}}" \
        status "$home/.aws/credentials" "$home/.aws/config" "$home/.azure/service_principal_entries.json" 2>/dev/null |
        sed -n 's/^ D //p' | sort | tr '\n' ' '
}
# given a Windows home that holds the three files
# when chezmoi works out an apply for each device
plain_removals="$(removals plain-device)"
test_removals="$(removals testdevice)"
# then
if [[ "$plain_removals" == ".aws/config .aws/credentials .azure/service_principal_entries.json " && -z "$test_removals" ]]; then
    echo "[test-template-render] PASS: an apply on a device that lists none removes the three files, and one on the test device keeps them" >&2
else
    echo "[test-template-render] FAIL: an apply would remove [$plain_removals] on a device that lists none and [$test_removals] on the test device" >&2
    EXIT_CODE=1
fi

# And an apply creates no ~/.aws/config where there was none on a device that lists none: an empty
# output leaves an absent target absent. On the test device it writes the items' sections.
# applied_config <device>: applies ~/.aws/config alone, and nothing else, to a Windows home that has
# none, which the caller then looks in
applied_config() {
    local home="$TMPDIR/home-applied-$1"
    rm -rf "${home:?}"
    mkdir -p "$home/.aws"
    "$CHEZMOI" --config="$TMPDIR/chezmoi.yaml" --destination "$home" --persistent-state "$home.boltdb" \
        --override-data "{\"deviceName\":\"$1\",\"chezmoi\":{\"os\":\"windows\"}}" \
        apply --force --include files "$home/.aws/config" 2>/dev/null
}
# given a Windows home with no ~/.aws/config for each device
# when chezmoi applies the file
plain_applied=0 test_applied=0
applied_config plain-device || plain_applied=$?
applied_config testdevice || test_applied=$?
# then
if [[ "$plain_applied$test_applied" == "00" && ! -e "$TMPDIR/home-applied-plain-device/.aws/config" ]] &&
    cmp -s "$TMPDIR/home-applied-testdevice/.aws/config" <(printf '%s' "$aws_config"); then
    echo "[test-template-render] PASS: an apply creates no ~/.aws/config on a device that lists none, and writes the items' sections on the test device" >&2
else
    echo "[test-template-render] FAIL: applying ~/.aws/config to a home without one: exit $plain_applied on a device that lists none, which $( [[ -e "$TMPDIR/home-applied-plain-device/.aws/config" ]] && echo now has one || echo has none), and exit $test_applied on the test device" >&2
    EXIT_CODE=1
fi

if [[ "$EXIT_CODE" -eq 0 ]]; then
    echo "[test-template-render] all template rendering tests passed" >&2
fi

exit $EXIT_CODE
