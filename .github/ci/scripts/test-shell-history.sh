#!/bin/bash
set -euo pipefail

# Tests what keeps a credential out of the shell history: the patterns in
# .chezmoidata/shell-history.yaml, rendered into Atuin's `history_filter` and into the zshaddhistory
# hook of .zshrc, and zsh's HIST_IGNORE_SPACE. Commands that carry a credential and commands that
# must stay are run through both engines that read the patterns: zsh's `=~`, through the hook
# itself in a bare zsh and through an interactive zsh whose history file is then read, and Atuin's
# own, through `atuin history start` in a sandbox home, which prints an ID for a command it records
# and nothing for one it refuses. Atuin runs twice: with the rendered settings, and with
# secrets_filter off, so each command is shown refused by the patterns and not by Atuin's own list.
# CI installs the release the Linux installer pins; a workstation without atuin skips that part.
#
# No command holds a real credential, nor anything shaped like one: while the suite runs, each @V@
# becomes a plain word, each @U@ a user name and that word joined by a colon, and each @L@ a run of
# one letter. The interactive zsh prefixes every command with `true`, which runs nothing.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
# shellcheck source=.github/ci/scripts/lib-system-path.sh
source "$REPO_ROOT/.github/ci/scripts/lib-system-path.sh"
DATA="$REPO_ROOT/.chezmoidata/shell-history.yaml"
CONFIG_TEMPLATE="$REPO_ROOT/dot_config/atuin/config.toml.tmpl"
ZSHRC_TEMPLATE="$REPO_ROOT/dot_zshrc.tmpl"
LINUX_INSTALLER="$REPO_ROOT/.chezmoiscripts/run_once_before_linux-002-install-dependencies.sh.tmpl"
EXIT_CODE=0

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "[test-shell-history] testing what keeps credentials out of the shell history..." >&2

pass() { echo "[test-shell-history] PASS: $1" >&2; }
fail() { echo "[test-shell-history] FAIL: $1" >&2; EXIT_CODE=1; }

for tool in chezmoi zsh jq; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        fail "$tool is not installed"
        exit 1
    fi
done
ZSH_BIN="$(type -P zsh)"

# The values that stand in for a credential: a plain word, the same after a user name, and a user
# name long enough to read as a token in a URL.
VALUE="fix""ture"
USER_VALUE="someone:$VALUE"
LONG="$(printf '%24s' '' | tr ' ' a)"

# Commands each pattern must keep out, then commands that carry no credential on the line and must
# stay: a reference (`$VAR`, `$(...)`, `<placeholder>`), a file or stdin, or no credential at all.
cat >"$TMP/kept-out.txt" <<'EOF'
tool --password @V@
tool --password=@V@
tool --password '@V@'
tool "--password=@V@"
tool --db-password @V@
tool --client-secret @V@
tool --app-secret=@V@
tool --token @V@
tool --access-token=@V@
tool --api-key @V@
tool --apikey @V@
gpg --batch --passphrase @V@ --decrypt file
az storage blob list --account-name acct --account-key @V@
az storage container list --connection-string "DefaultEndpointsProtocol=https;AccountKey=@V@"
curl --oauth2-bearer @V@ https://api.example.com
kubectl create secret docker-registry reg --docker-password=@V@
tool --aws-secret-access-key @V@
docker login -u someone -p @V@ registry.example.com
sudo docker login -p @V@ registry.example.com
podman login -p@V@ registry.example.com
az login --service-principal -u app -p @V@ --tenant tenant
helm registry login registry.example.com -u someone -p @V@
curl -H 'Authorization: Bearer @V@' https://api.example.com
curl -H "Authorization: Basic @V@" https://api.example.com
curl --header 'authorization: token @V@' https://api.example.com
curl -H 'Authorization: @V@' https://api.example.com
wget --header='Authorization: Bearer @V@' https://example.com/file
curl -H 'PRIVATE-TOKEN: @V@' https://git.example.com/api/v4/projects
curl -H 'X-API-Key: @V@' https://api.example.com
curl -H 'Ocp-Apim-Subscription-Key: @V@' https://api.example.com
export GITHUB_TOKEN=@V@
NPM_TOKEN=@V@ npm publish
export DB_PASSWORD='@V@'
PGPASSWORD=@V@ psql -h db -U app
export OPENAI_API_KEY="@V@"
export AZURE_DEVOPS_EXT_PAT=@V@
terraform apply -var client_secret=@V@
helm install app chart --set auth.password=@V@
kubectl create secret generic app --from-literal=token=@V@
curl 'https://api.example.com/items?token=@V@'
npm config set //registry.example.com/:_authToken=@V@
git clone https://someone:@V@@git.example.com/org/repo.git
psql postgres://app:@V@@db.example.com/app
redis-cli -u redis://:@V@@cache.example.com:6379
git clone https://@L@@dev.example.com/org/project/_git/repo
curl -u @U@ https://example.com
curl --user @U@ https://example.com
/usr/bin/curl -s -U @U@ https://example.com
openssl enc -aes-256-cbc -pass pass:@V@ -in plain -out sealed
openssl pkcs12 -in cert.p12 -passin pass:@V@ -nokeys
EOF
cat >"$TMP/kept.txt" <<'EOF'
git status
ls -la ~/Development
echo "$PW" | docker login -u someone --password-stdin registry.example.com
docker login -u someone registry.example.com
docker login -u someone -p "$PASSWORD" registry.example.com
gh auth login -p ssh -h github.com
export GH_TOKEN="$(gh auth token -u someone)"
export TOKEN=$(op read op://Private/item/credential)
curl -H "Authorization: Bearer $TOKEN" https://api.example.com
curl -H 'Content-Type: application/json' https://api.example.com
curl -H "X-Api-Key: $API_KEY" https://api.example.com
curl -H 'X-Idempotency-Key: 1234' https://api.example.com
curl -u someone https://example.com
curl -u "$USER:$PASS" https://example.com
curl --user-agent tool/1.0 https://example.com
git clone https://github.com/org/repo.git
git clone git@github.com:org/repo.git
ssh -p 2222 someone@host.example.com
docker run -u 1000:1000 image
docker build --secret id=npmrc,src=/home/someone/.npmrc .
gpg --batch --passphrase-fd 3 --import key.asc
tool --password-file /run/secrets/pw
tool --token-file /run/secrets/token
az storage blob list --account-name acct --auth-mode login
kubectl create token build-bot
kubectl get secret app -o jsonpath='{.data.token}'
openssl enc -d -aes-256-cbc -pass env:PASSPHRASE -in sealed
x264 --pass 1 -o out.264 input.y4m
ffmpeg -i in.mp4 -pass 1 -f null /dev/null
ansible-playbook --private-key ~/.ssh/deploy site.yml
export GOOGLE_APPLICATION_CREDENTIALS=/home/someone/key.json
wget https://example.com:8443/file
PATH=$PATH:/opt/bin tool
tool --max-tokens=100
TOKEN_FILE=/run/secrets/token app
export SSH_AUTH_SOCK=/tmp/agent.sock
ssh-keygen -t ed25519 -C someone@example.com
git commit -m "fixed the token refresh"
grep -rn "password=" src
tool --password "$PW"
tool --token $(cat /run/secrets/token)
tool --password=<password>
export DB_PASSWORD=
make test TEST_TOKENS=all
EOF
for list in kept-out kept; do
    sed -e "s/@V@/$VALUE/g" -e "s/@U@/$USER_VALUE/g" -e "s/@L@/$LONG/g" "$TMP/$list.txt" >"$TMP/$list.cmds"
done

# =================================================================================================
# The list, as both consumers render it
cat >"$TMP/chezmoi.yaml" <<EOF
sourceDir: "$REPO_ROOT"
data:
  deviceName: "testdevice"
EOF
render() {
    chezmoi execute-template --config "$TMP/chezmoi.yaml" --override-data "{\"chezmoi\":{\"os\":\"$1\"}}" <"$2"
}
chezmoi execute-template --config "$TMP/chezmoi.yaml" \
    '{{ range .shellHistory.secretFilters }}{{ .pattern }}{{ "\n" }}{{ end }}' >"$TMP/patterns"
count="$(chezmoi execute-template --config "$TMP/chezmoi.yaml" '{{ len .shellHistory.secretFilters }}')"
complete="$(chezmoi execute-template --config "$TMP/chezmoi.yaml" \
    '{{ $n := 0 }}{{ range .shellHistory.secretFilters }}{{ if and .name .pattern }}{{ $n = add $n 1 }}{{ end }}{{ end }}{{ $n }}')"
if [[ "$count" -gt 0 && "$complete" == "$count" && "$(grep -c . "$TMP/patterns")" == "$count" ]]; then
    pass "$DATA lists $count patterns, each with a name"
else
    fail "$DATA lists no patterns, or one without a name or a pattern"
    exit 1
fi
# Atuin's template adds the case flag itself, and a backslash would be read differently by the two
# engines and by the three quotings it passes through.
if grep -q -e '\\' -e '(?' "$TMP/patterns"; then
    fail "a pattern holds a backslash or an inline flag: $(grep -e '\\' -e '(?' "$TMP/patterns" | head -1)"
else
    pass "no pattern holds a backslash or an inline flag"
fi

for os in linux android; do
    render "$os" "$CONFIG_TEMPLATE" >"$TMP/config-$os.toml"
    # Each element is one line `  "(?i)<pattern>",`, a TOML basic string, which jq reads as JSON.
    { sed -n '/^history_filter = \[$/,/^\]$/p' "$TMP/config-$os.toml" | grep '^  "' |
        sed 's/,$//' | jq -r '.'; } >"$TMP/toml-$os" || true
    if [[ "$(sed 's/^(?i)//' "$TMP/toml-$os")" == "$(cat "$TMP/patterns")" ]] &&
        [[ "$(grep -c '^(?i)' "$TMP/toml-$os")" == "$count" ]]; then
        pass "$os: Atuin's history_filter is the list, each pattern ignoring case"
    else
        fail "$os: Atuin's history_filter is not the list: $(diff <(sed 's/^(?i)//' "$TMP/toml-$os") "$TMP/patterns" | head -3)"
    fi
    if grep -qx 'secrets_filter = true' "$TMP/config-$os.toml"; then
        pass "$os: Atuin's secrets_filter stays on"
    else
        fail "$os: Atuin's secrets_filter is not on"
    fi

    render "$os" "$ZSHRC_TEMPLATE" >"$TMP/zshrc-$os"
    # The section, from its header to the next one's, sourced alone in a bare zsh.
    awk '/^###### Shell History: Kept Free of Credentials /{on=1; next} /^###### /{on=0} on' \
        "$TMP/zshrc-$os" >"$TMP/block-$os.zsh"
    if ! grep -q 'add-zsh-hook zshaddhistory _dotfiles_history_secret_filter' "$TMP/block-$os.zsh"; then
        fail "$os: the rendered .zshrc has no history section, or it adds no zshaddhistory hook"
        continue
    fi
    setopt_line="$(grep -n -x 'setopt HIST_IGNORE_SPACE' "$TMP/zshrc-$os" | cut -d: -f1 | head -1 || true)"
    omz_line="$(grep -n -F 'source $ZSH/oh-my-zsh.sh' "$TMP/zshrc-$os" | cut -d: -f1 | head -1 || true)"
    if [[ -n "$setopt_line" && -n "$omz_line" && "$setopt_line" -gt "$omz_line" ]]; then
        pass "$os: HIST_IGNORE_SPACE is set after Oh My Zsh, so nothing it loads turns it off"
    else
        fail "$os: HIST_IGNORE_SPACE is not set after Oh My Zsh (set at ${setopt_line:-none}, Oh My Zsh at ${omz_line:-none})"
    fi
    # shellcheck disable=SC2016 # expanded by zsh
    if "$ZSH_BIN" -f -c 'source "$1"
        [[ -o histignorespace ]] || exit 1
        (( ${zshaddhistory_functions[(I)_dotfiles_history_secret_filter]} )) || exit 2
        print -rl -- "${_dotfiles_history_secret_patterns[@]}" >"$2"' _ "$TMP/block-$os.zsh" "$TMP/zsh-$os"; then
        if [[ "$(cat "$TMP/zsh-$os")" == "$(cat "$TMP/patterns")" ]]; then
            pass "$os: the section sets HIST_IGNORE_SPACE and adds the zshaddhistory hook, with the list"
        else
            fail "$os: the hook's patterns are not the list: $(diff "$TMP/zsh-$os" "$TMP/patterns" | head -3)"
        fi
    else
        fail "$os: the section, sourced alone, sets no HIST_IGNORE_SPACE or adds no zshaddhistory hook"
    fi
done

# =================================================================================================
# zsh: the hook on every command, then an interactive zsh and the history file it writes. Both
# platforms render the same section, which the checks above compared with the list.
# The hook gets the line as zsh hands it over, with its newline.
cat >"$TMP/hook-check.zsh" <<'EOF'
source "$1"
while IFS= read -r command; do
    _dotfiles_history_secret_filter "$command"$'\n' && print -r -- "MISSED $command"
done <"$2"
while IFS= read -r command; do
    _dotfiles_history_secret_filter "$command"$'\n' || print -r -- "REFUSED $command"
done <"$3"
[[ -z "${MATCH-}" && -z "${match[*]-}" ]] || print -r -- "LEFT the match variables set"
EOF
"$ZSH_BIN" -f "$TMP/hook-check.zsh" "$TMP/block-linux.zsh" "$TMP/kept-out.cmds" "$TMP/kept.cmds" \
    >"$TMP/zsh-hook" 2>&1 || true
if [[ ! -s "$TMP/zsh-hook" ]]; then
    pass "zsh's hook refuses all $(wc -l <"$TMP/kept-out.cmds") commands that carry a credential and keeps all $(wc -l <"$TMP/kept.cmds") others, leaving no match variable set"
else
    fail "zsh's hook: $(head -5 "$TMP/zsh-hook")"
fi

# An interactive zsh, with only the section and a history file of its own (no global rc file,
# nor the host's), reading commands that each start with `true` and so run nothing. (Not `:`,
# which zsh writes to the file as `\:`, so that no line reads as an extended-history header.)
mkdir -p "$TMP/zdot"
{
    printf 'HISTFILE=%q\nSAVEHIST=1000\nHISTSIZE=1000\nPS1=\n' "$TMP/zdot/history"
    cat "$TMP/block-linux.zsh"
} >"$TMP/zdot/.zshrc"
{
    printf 'true %s\n' 'ordinary --flag value'
    printf ' true %s\n' 'typed with a leading space'
    printf 'true %s\n' "tool --password $VALUE" "export GITHUB_TOKEN=$VALUE" \
        "curl -H 'Authorization: Bearer $VALUE' https://api.example.com" \
        "git clone https://someone:$VALUE@git.example.com/org/repo.git"
    printf 'true %s\n' 'tool --password "$PW"' 'last ordinary'
    printf 'exit\n'
} | env -i PATH="$PATH" HOME="$TMP/zdot" ZDOTDIR="$TMP/zdot" "$ZSH_BIN" -d -i >/dev/null 2>&1 || true
expected="$(printf 'true %s\n' 'ordinary --flag value' 'tool --password "$PW"' 'last ordinary'; printf 'exit')"
if [[ -f "$TMP/zdot/history" && "$(cat "$TMP/zdot/history")" == "$expected" ]]; then
    pass "an interactive zsh writes to its history file the ordinary commands alone: no line with a leading space, none with a credential"
else
    fail "the interactive zsh's history file holds: $(cat "$TMP/zdot/history" 2>/dev/null || echo '<no file>')"
fi

# =================================================================================================
# Atuin: `atuin history start` with the rendered settings, in a sandbox home
VERSION="$(sed -n '/^install_atuin() {$/,/^}$/p' "$LINUX_INSTALLER" | sed -n 's/^    local version="\(.*\)"$/\1/p')"
if ! command -v atuin >/dev/null 2>&1; then
    # A skip on CI would pass a job that never ran the patterns through Atuin's engine.
    if [[ -n "${CI:-}" ]]; then
        fail "atuin is not installed, so the patterns were not run through Atuin's engine"
    else
        echo "[test-shell-history] SKIP: atuin is not installed, so the patterns were not run through Atuin's engine" >&2
    fi
    exit "$EXIT_CODE"
fi
ATUIN_BIN="$(type -P atuin)"
installed="$("$ATUIN_BIN" -V 2>/dev/null || true)"
if [[ -n "${CI:-}" && "$installed" != "atuin $VERSION" ]]; then
    fail "CI's atuin is '$installed', not the pinned $VERSION"
fi

# atuin_saves <home> <command>: whether Atuin, in that sandbox home, records the command. Under
# `env -i`, so that no ATUIN_* variable of the developer's points it at their own settings or data.
atuin_saves() {
    local out
    out="$(env -i PATH="$SYSTEM_PATH" HOME="$1" XDG_CONFIG_HOME="$1/.config" \
        ATUIN_SESSION=0190f2f1c0a37c3b8b6c2e8f2d0f1a2b "$ATUIN_BIN" history start -- "$2" 2>"$TMP/atuin-err")" || {
        echo "ERROR $(head -c 300 "$TMP/atuin-err")"
        return 2
    }
    [[ -n "$out" ]]
}
for settings in rendered patterns-alone; do
    home="$TMP/atuin-$settings"
    mkdir -p "$home/.config/atuin"
    if [[ "$settings" == rendered ]]; then
        cp "$TMP/config-linux.toml" "$home/.config/atuin/config.toml"
    else
        sed 's/^secrets_filter = true$/secrets_filter = false/' "$TMP/config-linux.toml" >"$home/.config/atuin/config.toml"
    fi
    : >"$TMP/atuin-$settings.out"
    while IFS= read -r command; do
        rc=0
        atuin_saves "$home" "$command" >>"$TMP/atuin-$settings.out" || rc=$?
        [[ "$rc" -ne 0 ]] || echo "RECORDED $command" >>"$TMP/atuin-$settings.out"
    done <"$TMP/kept-out.cmds"
    if [[ "$settings" == rendered ]]; then
        while IFS= read -r command; do
            rc=0
            atuin_saves "$home" "$command" >>"$TMP/atuin-$settings.out" || rc=$?
            [[ "$rc" -eq 0 ]] || echo "REFUSED $command" >>"$TMP/atuin-$settings.out"
        done <"$TMP/kept.cmds"
        rc=0
        atuin_saves "$home" ' echo typed with a leading space' >>"$TMP/atuin-$settings.out" || rc=$?
        [[ "$rc" -ne 0 ]] || echo "RECORDED a command typed with a leading space" >>"$TMP/atuin-$settings.out"
    fi
done
if [[ ! -s "$TMP/atuin-rendered.out" ]]; then
    pass "Atuin ($installed), with the rendered settings, refuses all $(wc -l <"$TMP/kept-out.cmds") commands that carry a credential and one with a leading space, and records the $(wc -l <"$TMP/kept.cmds") others"
else
    fail "Atuin with the rendered settings: $(head -5 "$TMP/atuin-rendered.out")"
fi
if [[ ! -s "$TMP/atuin-patterns-alone.out" ]]; then
    pass "Atuin refuses them through history_filter alone, with secrets_filter off"
else
    fail "Atuin with secrets_filter off: $(head -5 "$TMP/atuin-patterns-alone.out")"
fi

exit "$EXIT_CODE"
