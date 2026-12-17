# Removes dependencies that this repository used to install on Windows but no
# longer declares in run_once_before_windows-001-install-dependencies.ps1.tmpl.
#
# Deleting a package from the installer only stops NEW machines from getting the
# tool -- machines that already ran it keep the tool forever. chezmoi has no
# concept of packages (it only knows about scripts), so uninstallation has to be
# explicit. See `.docs/dependency-lifecycle.md`.
#
# This is a `run_onchange_` script: chezmoi re-runs it whenever the tombstone list
# below changes, and every handler is idempotent, so it is a silent no-op once a
# machine is clean.

# Windows PowerShell's own module path, before any other command: started by a program that
# PowerShell 7 started (chezmoi before 2.69.4 run from a PowerShell 7 prompt), it inherits
# PowerShell 7's, and Get-FileHash, Expand-Archive, Get-Acl and Get-AuthenticodeSignature fail. See
# "Windows PowerShell's Module Path" in AGENTS.md.
if ($PSVersionTable.PSEdition -eq "Desktop") {
    $env:PSModulePath = (@(
        [System.IO.Path]::Combine([Environment]::GetFolderPath("MyDocuments"), "WindowsPowerShell", "Modules")
        [Environment]::GetEnvironmentVariable("PSModulePath", "User")
        [System.IO.Path]::Combine($env:ProgramFiles, "WindowsPowerShell", "Modules")
        [Environment]::GetEnvironmentVariable("PSModulePath", "Machine")
        [System.IO.Path]::Combine($PSHOME, "Modules")
    ) | Where-Object { $_ }) -join ";"
}

$prefix = "remove-deps"
$script:removed = 0

# =========================================================================================================
# Removal strategies. Each handler takes the target as its only argument, returns
# without acting when the target is already absent, and logs only when it actually
# removes something.
#
# A removal counts only if the target is gone afterwards. When it is still there,
# the handler throws, so `Invoke-TombstoneList` reports the failure instead of
# counting it as removed. The tool's exit code is not the judge: an uninstaller
# can exit 0 without removing anything.

# True when winget lists the package as installed.
function Test-WingetPackage {
    param([string]$Target)

    $listed = winget list --id $Target --exact --accept-source-agreements 2>$null | Out-String
    return $listed -match [regex]::Escape($Target)
}

# Uninstall a winget package by its exact package ID.
function Remove-WingetPackage {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Target)

    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { return }
    if (-not (Test-WingetPackage $Target)) { return }

    if ($PSCmdlet.ShouldProcess($Target, "Uninstall winget package")) {
        Write-Host "[$prefix] removing winget package: $Target"
        # --silent and --disable-interactivity keep an unattended `chezmoi apply`
        # from stalling on a prompt. Note that --accept-package-agreements is an
        # install-only flag; winget rejects it here with "Argument name was not
        # recognized for the current command".
        winget uninstall --id $Target --exact `
            --accept-source-agreements --silent --disable-interactivity | Out-Null
        $exitCode = $LASTEXITCODE
        if (Test-WingetPackage $Target) {
            throw "still installed after winget uninstall (exit code $exitCode)"
        }
        $script:removed++
    }
}

# True when npm lists the package among its global installs.
function Test-NpmGlobalPackage {
    param([string]$Target)

    npm ls -g --depth=0 $Target 2>$null | Out-Null
    return $LASTEXITCODE -eq 0
}

# Uninstall a globally installed npm package.
function Remove-NpmGlobalPackage {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Target)

    if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { return }
    if (-not (Test-NpmGlobalPackage $Target)) { return }

    if ($PSCmdlet.ShouldProcess($Target, "Uninstall npm global package")) {
        Write-Host "[$prefix] removing npm global package: $Target"
        npm uninstall -g $Target | Out-Null
        $exitCode = $LASTEXITCODE
        if (Test-NpmGlobalPackage $Target) {
            throw "still installed after npm uninstall (exit code $exitCode)"
        }
        $script:removed++
    }
}

# Delete a file or directory left behind by an installer.
function Remove-TargetPath {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Target)

    if (-not (Test-Path -LiteralPath $Target)) { return }

    # Safety rail: this runs unattended on every tombstone change, so it must
    # never delete outside the user profile directory.
    $userHome = [System.IO.Path]::GetFullPath($HOME)
    $resolved = [System.IO.Path]::GetFullPath($Target)
    if (-not $resolved.StartsWith($userHome + [System.IO.Path]::DirectorySeparatorChar)) {
        Write-Host "[$prefix] WARN: refusing to remove '$Target' (outside `$HOME)"
        return
    }

    if ($PSCmdlet.ShouldProcess($Target, "Remove path")) {
        Write-Host "[$prefix] removing path: $Target"
        # -Confirm:$false so the outer ShouldProcess is the only decision point.
        # A locked file is reported by Remove-Item and left in place, which the
        # check below turns into a failure.
        Remove-Item -LiteralPath $Target -Recurse -Force -Confirm:$false
        if (Test-Path -LiteralPath $Target) {
            throw "still present after Remove-Item"
        }
        $script:removed++
    }
}

# Strategy name -> handler function.
$removalHandlers = @{
    "npm_global" = "Remove-NpmGlobalPackage"
    "path"       = "Remove-TargetPath"
    "winget"     = "Remove-WingetPackage"
}

# Run every "<strategy>:<target>" tombstone passed in.
function Invoke-TombstoneList {
    param([string[]]$Tombstones)

    foreach ($tombstone in $Tombstones) {
        $strategy, $target = $tombstone -split ":", 2

        if (-not $removalHandlers.ContainsKey($strategy)) {
            Write-Host "[$prefix] WARN: unknown removal strategy '$strategy' for '$target', skipping"
            continue
        }

        # A single failed removal must never abort `chezmoi apply`.
        try {
            & $removalHandlers[$strategy] $target
        }
        catch {
            Write-Host "[$prefix] WARN: failed to remove '$target' via '$strategy': $_"
        }
    }

    if ($script:removed -gt 0) {
        Write-Host "[$prefix] removed $($script:removed) leftover dependency entries"
    }
}

# =========================================================================================================
# Tombstone list, format "<strategy>:<target>". Add one group per removal, newest
# first, and reference the pull request that dropped the installer so the entry
# can be retired once every machine has converged (a commit hash from the feature
# branch changes when the branch is rebased before merge).
$tombstones = @(
    # Grammarly -- removed on 2026-11-05
    "winget:Grammarly.Grammarly",

    # Adobe Acrobat Reader and CCleaner -- replaced by SumatraPDF and BleachBit on 2026-10-27
    "winget:Adobe.Acrobat.Reader.64-bit",
    "winget:Piriform.CCleaner",

    # Apps and CLIs no longer used on Windows -- removed on 2026-10-27. jq, bat and
    # shellcheck still come from apt inside WSL, and yq from its GitHub release (`install_yq`).
    # NVM for Windows served only `nvm install --lts` in run_once_before_windows-002; nothing
    # on Windows runs Node any more. The tools' own directories (~\.claude, ~\.claude.json,
    # ~\.codex, ~\.copilot, ~\go, the VirtualBox VMs) are left in place: they hold logins,
    # history and data, not installs.
    "winget:Anthropic.ClaudeCode",
    "winget:CoreyButler.NVMforWindows",
    "winget:GitHub.Copilot",
    "winget:OpenAI.Codex",
    "winget:GitHub.cli",
    "winget:GoLang.Go",
    "winget:JetBrains.Toolbox",
    "winget:Microsoft.VisualStudio.2022.Community",
    "winget:Postman.Postman",
    "winget:koalaman.shellcheck",
    "winget:MikeFarah.yq",
    "winget:jqlang.jq",
    "winget:sharkdp.bat",
    "winget:SlackTechnologies.Slack",
    "winget:Discord.Discord",
    "winget:Oracle.VirtualBox",
    # The JetBrains themes staged for run_after_windows-004-install-jetbrains-themes.ps1,
    # which went with the Toolbox
    "path:$HOME\.local\share\jetbrains-themes",

    # Chrome Remote Desktop Host -- replaced by RustDesk on 2026-09-29
    "winget:Google.ChromeRemoteDesktopHost",

    # Cursor and Gemini CLI -- removed on 2026-07-21, no longer needed
    "winget:Anysphere.Cursor",
    "npm_global:@google/gemini-cli"
)

# Dot-sourcing the script, as `make test-remove-dependencies-windows` does, only
# defines the handlers; running it applies the list.
if ($MyInvocation.InvocationName -ne ".") {
    Invoke-TombstoneList $tombstones
}
