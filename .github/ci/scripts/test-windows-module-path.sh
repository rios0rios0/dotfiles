#!/bin/bash
set -euo pipefail

# Checks that every PowerShell script chezmoi runs sets Windows PowerShell's own module path before
# anything else runs (see "Windows PowerShell's Module Path" in AGENTS.md). Windows PowerShell 5.1
# started by a program that PowerShell 7 started -- chezmoi run from a PowerShell 7 prompt, which
# runs scripts with Windows PowerShell unless PowerShell 7's installer put pwsh.exe on PATH --
# inherits PowerShell 7's PSModulePath, loads PowerShell 7's copies of its own modules, and
# Get-FileHash, Expand-Archive, Get-Acl and Get-AuthenticodeSignature fail: the OpenSSH install
# stopped an apply there. CI runs no Windows PowerShell, so this reads the scripts. Each holds the
# block below byte for byte, and nothing that runs comes before it: only blank lines, comments,
# chezmoi template actions that print nothing, each alone on its line, and a param() block whose
# defaults call no command, in any case, since PowerShell evaluates those before the script's first
# line (an alias there is left to PSScriptAnalyzer's PSAvoidUsingCmdletAliases, in make lint). The
# scripts are found by their names, run_*.ps1 and run_*.ps1.tmpl anywhere in the repository, so a
# new one cannot be missed, and finding none fails.
#
# The run_once_ scripts that predate the block are the exception, pinned below by digest: adding
# it would run each of them again on every Windows device. One that changes runs again anyway, so
# from then on it needs the block, and once it holds it, its entry here goes.

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
EXIT_CODE=0

pass() { echo "[test-windows-module-path] PASS: $1" >&2; }
fail() {
    echo "[test-windows-module-path] FAIL: $1" >&2
    EXIT_CODE=1
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The run_once_ scripts that predate the block, each with the SHA-256 of its source (carriage
# returns dropped, so a CRLF checkout reads the same): the dependency installer, the WSL setup that
# asks about moving WSL's disks, and the known-hosts scan.
declare -A PREDATES_BLOCK=(
    [run_once_after_windows-001-create-ssh-known-hosts.ps1]=540de7336e1a9318af375c0c6ffef9949938f4ba57ace42c4f4ec9bd5e507b2d
    [run_once_before_windows-001-install-dependencies.ps1.tmpl]=3e771d84242afd542d131d9a8f337c13f4c67c6775df0d8279c9013423351e8e
    [run_once_before_windows-002-configure-dependencies.ps1]=35ef0b45df4c817b6b483ceeb0495af5ae24f6670b0d0755d1dc62dd1017185a
)

# The block every script holds.
BLOCK="$TMP/block.ps1"
cat >"$BLOCK" <<'EOF'
# Windows PowerShell's own module path, before any other command: started by a program that
# PowerShell 7 started, such as chezmoi run from a PowerShell 7 prompt, it inherits PowerShell 7's,
# and Get-FileHash, Expand-Archive, Get-Acl and Get-AuthenticodeSignature fail. See "Windows
# PowerShell's Module Path" in AGENTS.md.
if ($PSVersionTable.PSEdition -eq "Desktop") {
    $env:PSModulePath = (@(
        [System.IO.Path]::Combine([Environment]::GetFolderPath("MyDocuments"), "WindowsPowerShell", "Modules")
        [Environment]::GetEnvironmentVariable("PSModulePath", "User")
        [System.IO.Path]::Combine($env:ProgramFiles, "WindowsPowerShell", "Modules")
        [Environment]::GetEnvironmentVariable("PSModulePath", "Machine")
        [System.IO.Path]::Combine($PSHOME, "Modules")
    ) | Where-Object { $_ }) -join ";"
}
EOF
BLOCK_LINES="$(wc -l <"$BLOCK")"
BLOCK_FIRST="$(head -n 1 "$BLOCK")"

# module_path_problem <script>: prints why the script does not set the module path before anything
# else runs, or nothing when it does.
module_path_problem() {
    local script="$1" start
    start="$(grep -n -x -F -- "$BLOCK_FIRST" "$script" | head -n 1 | cut -d: -f1)"
    if [[ -z "$start" ]]; then
        echo "holds no module-path block"
        return 0
    fi
    if ! tail -n +"$start" -- "$script" | head -n "$BLOCK_LINES" | cmp -s - "$BLOCK"; then
        echo "holds a module-path block that differs from the one every script holds"
        return 0
    fi
    head -n "$((start - 1))" -- "$script" | awk -v q="'" '
        # one action alone on its line: one {{ and one }}, which ends the line
        function alone(line) {
            return gsub(/\{\{/, "&", line) == 1 && gsub(/\}\}/, "&", line) == 1 && line ~ /\}\}[[:space:]]*$/
        }
        /^[[:space:]]*$/ || /^[[:space:]]*#/ { next }
        # template actions that print nothing, each alone on its line: a comment, an assignment, if,
        # else, end, range and warnf; any other, such as {{ $x }}, prints
        /^[[:space:]]*\{\{-?[[:space:]]*\/\*.*\*\/[[:space:]]*-?\}\}[[:space:]]*$/ { next }
        /^[[:space:]]*\{\{-?[[:space:]]*(\$[[:alnum:]_]+[[:space:]]*:?=|(if|range|warnf)[[:space:]]|else([[:space:]]|-?\}\})|end[[:space:]]*-?\}\})/ && alone($0) { next }
        !in_param && /^param[[:space:]]*\(/ { in_param = 1 }
        in_param {
            # a command in any case, outside the strings that expand nothing: single-quoted ones,
            # and double-quoted ones without a $
            code = $0
            gsub(q "[^" q "]*" q, q q, code)
            gsub(/"[^"$]*"/, "\"\"", code)
            sub(/#.*/, "", code)
            if (code ~ /[[:alpha:]]+-[[:alpha:]]+/) {
                print "calls a command in its param() block, before the module path is set: " $0
                exit
            }
            depth += gsub(/\(/, "(", code) - gsub(/\)/, ")", code)
            if (depth <= 0) in_param = 0
            next
        }
        { print "runs code before the module path is set: " $0; exit }
    '
}

# script_problem <script> [pinned digest]: prints why the script breaks the rule, or nothing. A
# script with a pinned digest predates the block: unchanged, it needs none.
script_problem() {
    local script="$1" pinned="${2:-}" problem
    problem="$(module_path_problem "$script")"
    if [[ -z "$pinned" ]]; then
        printf '%s' "$problem"
        return 0
    fi
    if [[ "$(tr -d '\r' <"$script" | sha256sum | cut -d' ' -f1)" == "$pinned" ]]; then
        return 0
    fi
    if [[ -z "$problem" ]]; then
        echo "holds the block now: take its entry out of PREDATES_BLOCK"
    else
        echo "changed since its digest was pinned, so it runs again on every device and needs the block, but $problem"
    fi
}

# expect_problem <description> <script> <expected problem, empty for none> [pinned digest]
expect_problem() {
    local problem
    problem="$(script_problem "$2" "${4:-}")"
    if [[ "$problem" == "$3"* && ( -n "$3" || -z "$problem" ) ]]; then
        pass "$1"
    else
        fail "$1 (expected '${3:-no problem}', got '${problem:-no problem}')"
    fi
}

fixtures="$TMP/fixtures"
mkdir -p "$fixtures"

# given a script whose block follows its param() block, whose defaults call no command and hold
# hyphens only in strings that expand nothing
# when script_problem reads it / then it has no problem
{
    cat <<'EOF'
# header

param(
    [string]$Prefix = 'pwsh-path', # a hyphen in a string runs nothing
    [string]$Label = "Win32-OpenSSH preview-build",
    [string]$Folder = $(if ($env:LOCALAPPDATA) { [System.IO.Path]::Combine($env:LOCALAPPDATA, "x") }) # Join-Path in a comment
)

EOF
    cat "$BLOCK"
    printf '\nGet-FileHash -LiteralPath $Folder\n'
} >"$fixtures/after-param.ps1"
expect_problem "a block after a param() block whose defaults call no command" "$fixtures/after-param.ps1" ""

# given a template whose block follows template actions that print nothing, each alone on its line,
# a comment and a raw string among them holding braces
# when script_problem reads it / then it has no problem
{
    cat <<'EOF'
{{- /* a comment holding }} and {{ */ -}}
{{- $keys := list -}}
{{- $singleQuotes := `['\x{2018}-\x{201B}]` -}}
{{- range .items -}}
{{-   if .ok -}}
{{-     warnf "skipped %s" .name -}}
{{-   else -}}
{{-     $keys = append $keys . -}}
{{-   end -}}
{{- end -}}
{{- if $keys -}}
EOF
    cat "$BLOCK"
    printf '\n{{ template "lib-key-writer.ps1" }}\n{{ end -}}\n'
} >"$fixtures/after-actions.ps1.tmpl"
expect_problem "a block after template actions that print nothing" "$fixtures/after-actions.ps1.tmpl" ""

# given a script that runs a line of code before its block
# when script_problem reads it / then that line is named
{
    printf '# header\n$prefix = "x"\n'
    cat "$BLOCK"
} >"$fixtures/code-first.ps1"
expect_problem "code before the block" "$fixtures/code-first.ps1" 'runs code before the module path is set: $prefix = "x"'

# given a script whose param() default calls a command, which runs before the script's first line
# when script_problem reads it / then the default is named
{
    printf 'param(\n    [string]$Folder = $(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA "x" })\n)\n\n'
    cat "$BLOCK"
} >"$fixtures/param-command.ps1"
expect_problem "a param() default that calls a command" "$fixtures/param-command.ps1" \
    'calls a command in its param() block, before the module path is set:'

# given param() defaults that call a command in lower case, and inside an expandable string
# when script_problem reads them / then each default is named
{
    printf 'param(\n    [string]$Folder = $(if ($env:LOCALAPPDATA) { join-path $env:LOCALAPPDATA "x" })\n)\n\n'
    cat "$BLOCK"
} >"$fixtures/param-lowercase.ps1"
expect_problem "a param() default that calls a command in lower case" "$fixtures/param-lowercase.ps1" \
    'calls a command in its param() block, before the module path is set:'
{
    printf 'param(\n    [string]$Folder = "$(Join-Path $env:LOCALAPPDATA x)"\n)\n\n'
    cat "$BLOCK"
} >"$fixtures/param-string.ps1"
expect_problem "a param() default that calls a command inside an expandable string" "$fixtures/param-string.ps1" \
    'calls a command in its param() block, before the module path is set:'

# given a template that prints an included template before its block
# when script_problem reads it / then the action is named
{
    printf '{{ template "lib-key-writer.ps1" }}\n'
    cat "$BLOCK"
} >"$fixtures/template-first.ps1.tmpl"
expect_problem "a template action that prints before the block" "$fixtures/template-first.ps1.tmpl" \
    'runs code before the module path is set: {{ template "lib-key-writer.ps1" }}'

# given templates that print a value, and text beside an action on its line, before the block
# when script_problem reads them / then each line is named
{
    printf '{{- $x := "y" -}}\n{{ $x }}\n'
    cat "$BLOCK"
} >"$fixtures/value-first.ps1.tmpl"
expect_problem "a template action that prints a value before the block" "$fixtures/value-first.ps1.tmpl" \
    'runs code before the module path is set: {{ $x }}'
{
    printf '{{- if .x }}text{{ end -}}\n'
    cat "$BLOCK"
} >"$fixtures/text-first.ps1.tmpl"
expect_problem "text beside a template action before the block" "$fixtures/text-first.ps1.tmpl" \
    'runs code before the module path is set: {{- if .x }}text{{ end -}}'

# given a script without the block, and one whose block was changed
# when script_problem reads them / then each is caught
printf 'Get-FileHash -LiteralPath x\n' >"$fixtures/no-block.ps1"
expect_problem "a script without the block" "$fixtures/no-block.ps1" "holds no module-path block"
sed 's/"Desktop"/"Core"/' "$BLOCK" >"$fixtures/changed-block.ps1"
expect_problem "a block that differs" "$fixtures/changed-block.ps1" \
    "holds a module-path block that differs from the one every script holds"

# given a run_once_ script that predates the block, unchanged, in an LF and a CRLF checkout
# when script_problem reads it with its pinned digest / then it needs no block
printf '# known hosts\nNew-Item x -Type File\n' >"$fixtures/run_once_pinned.ps1"
pinned="$(sha256sum <"$fixtures/run_once_pinned.ps1" | cut -d' ' -f1)"
sed 's/$/\r/' "$fixtures/run_once_pinned.ps1" >"$fixtures/run_once_pinned_crlf.ps1"
expect_problem "an unchanged script that predates the block" "$fixtures/run_once_pinned.ps1" "" "$pinned"
expect_problem "the same script from a CRLF checkout" "$fixtures/run_once_pinned_crlf.ps1" "" "$pinned"

# given that script changed without the block, and changed with it
# when script_problem reads each with the old digest / then the first needs the block, and the
# second's entry has to go
printf '# known hosts\nNew-Item y -Type File\n' >"$fixtures/run_once_changed.ps1"
expect_problem "a changed script that predates the block and still lacks it" "$fixtures/run_once_changed.ps1" \
    "changed since its digest was pinned, so it runs again on every device and needs the block, but holds no module-path block" \
    "$pinned"
{
    cat "$BLOCK"
    printf '\nNew-Item y -Type File\n'
} >"$fixtures/run_once_guarded.ps1"
expect_problem "a script that predates the block and holds it now" "$fixtures/run_once_guarded.ps1" \
    "holds the block now: take its entry out of PREDATES_BLOCK" "$pinned"

# given every PowerShell script in the repository
# when script_problem reads each / then each sets the module path before anything runs, or
# predates the block unchanged
found=0
pinned_found=0
while IFS= read -r -d '' script; do
    found=$((found + 1))
    name="${script#"$REPO_ROOT"/}"
    pinned="${PREDATES_BLOCK[$(basename "$script")]:-}"
    [[ -z "$pinned" ]] || pinned_found=$((pinned_found + 1))
    problem="$(script_problem "$script" "$pinned")"
    if [[ -n "$problem" ]]; then
        fail "$name $problem"
    elif [[ -n "$pinned" ]]; then
        pass "$name predates the block and is unchanged, so no device runs it again for it"
    else
        pass "$name sets Windows PowerShell's module path before anything runs"
    fi
done < <(find "$REPO_ROOT" -path "$REPO_ROOT/.git" -prune -o -type f \( -name 'run_*.ps1' -o -name 'run_*.ps1.tmpl' \) -print0 |
    sort -z)
if [[ "$found" -gt 0 ]]; then
    pass "found $found PowerShell scripts"
else
    fail "found no PowerShell script, so this checked nothing"
fi
if [[ "$pinned_found" -eq "${#PREDATES_BLOCK[@]}" ]]; then
    pass "every script PREDATES_BLOCK names exists"
else
    fail "PREDATES_BLOCK names ${#PREDATES_BLOCK[@]} scripts, of which $pinned_found exist: take out the entries of the ones that are gone"
fi

exit "$EXIT_CODE"
