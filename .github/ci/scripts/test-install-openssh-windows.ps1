# Exercises .chezmoiscripts/run_onchange_before_windows-005-install-openssh.ps1.tmpl, which installs
# Win32-OpenSSH from its pinned ZIP in %LOCALAPPDATA%\Programs\OpenSSH before chezmoi writes a file.
# An install whose ssh.exe has the pinned digest is left alone, however it got there; a missing or
# older one is replaced whole. A ZIP that is not the pinned one, a stale ssh.exe pin, a client that
# Microsoft did not validly sign, a failed download, an archive without the client and an unset
# LOCALAPPDATA each fail with the folder as it was and nothing left beside it. An upgrade that
# Windows refuses because a program in the folder is running leaves the old install whole, a
# release that cannot move in puts the old one back, nothing in the ZIP is ever run, and a run that
# cannot install exits 1, which stops the apply.
#
# Save-Download, Get-AuthenticodeSigner and Move-Folder are replaced after the script is
# dot-sourced, so this runs under pwsh on any OS, downloads nothing, and refuses a rename the way
# Windows does while a program in the folder runs. The template's one action sits in a comment,
# and test-openssh.sh covers it, so the script runs here unrendered.

$template = Join-Path $PSScriptRoot "../../../.chezmoiscripts/run_onchange_before_windows-005-install-openssh.ps1.tmpl"
$pwsh = (Get-Process -Id $PID).Path
$script:failures = 0

Write-Host "[test-install-openssh-windows] testing the Win32-OpenSSH install..."

$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) "openssh-test-$([guid]::NewGuid())"
$programs = Join-Path $testRoot "Programs"
$installFolder = Join-Path $programs "OpenSSH"
$archives = Join-Path $testRoot "archives"
# What the ZIP's install-sshd.ps1 writes if anything runs it.
$sshdMark = Join-Path $testRoot "install-sshd-ran"

# Dot-sourcing needs the .ps1 extension. It defines the functions and must do nothing else: given no
# folder, a run that went on past them would fail at once, before downloading anything, and print.
$scriptUnderTest = Join-Path $testRoot "install-openssh.ps1"
New-Item -ItemType Directory -Path $testRoot | Out-Null
Copy-Item -LiteralPath $template -Destination $scriptUnderTest
$script:loadOutput = (. $scriptUnderTest -Folder "" 6>&1 2>&1 | ForEach-Object { "$_" }) -join "`n"

# A release shaped like Win32-OpenSSH's ZIP: the OpenSSH-Win64 folder with both clients, a library,
# and an install-sshd.ps1 that leaves a mark if anything runs it. -Flat leaves the folder out.
function Build-Release {
    param([string]$Name, [string]$Client, [switch]$Flat)

    $release = Join-Path $archives "content-$Name/OpenSSH-Win64"
    New-Item -ItemType Directory -Path $release -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $release "ssh.exe") -Value $Client
    Set-Content -LiteralPath (Join-Path $release "ssh-add.exe") -Value "ssh-add of $Client"
    Set-Content -LiteralPath (Join-Path $release "libcrypto.dll") -Value "libcrypto"
    Set-Content -LiteralPath (Join-Path $release "install-sshd.ps1") -Value "Set-Content -LiteralPath '$sshdMark' -Value ran"
    $zip = Join-Path $archives "$Name.zip"
    $source = if ($Flat) { Join-Path $release "*" } else { $release }
    Compress-Archive -Path $source -DestinationPath $zip
    return @{
        Zip       = $zip
        ZipSha256 = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
        SshSha256 = (Get-FileHash -LiteralPath (Join-Path $release "ssh.exe") -Algorithm SHA256).Hash
    }
}
$v1 = Build-Release -Name "v1" -Client "ssh 1"
$v2 = Build-Release -Name "v2" -Client "ssh 2"
$flat = Build-Release -Name "flat" -Client "ssh 2" -Flat

# Defined after the dot-source, these replace the script's own functions of the same names. Their
# state is reset before every case.
function Save-Download {
    param([string]$Uri, [string]$Path)

    $script:downloads += , $Uri
    if ($script:downloadError) { throw $script:downloadError }
    Copy-Item -LiteralPath $script:served.Zip -Destination $Path
}

function Get-AuthenticodeSigner {
    param([string]$Path)

    $name = [System.IO.Path]::GetFileName($Path)
    $script:signatureChecks += , $name
    if ($script:signatures.ContainsKey($name)) { return $script:signatures[$name] }
    return [pscustomobject]@{ Status = "Valid"; Name = "Microsoft Corporation" }
}

# Refuses to move the installed folder aside while $script:inUse is set, as Windows does while a
# program in it is running, and the release in while $script:refuseRelease is set.
function Move-Folder {
    param([string]$Path, [string]$Destination)

    $script:moves += , "$([System.IO.Path]::GetFileName($Path)) -> $([System.IO.Path]::GetFileName($Destination))"
    if ($script:inUse -and $Path -eq $installFolder) {
        throw "The process cannot access the file because it is being used by another process."
    }
    if ($script:refuseRelease -and $Destination -eq $installFolder -and $Path -notlike "*.old-*") {
        throw "Access to the path is denied."
    }
    [System.IO.Directory]::Move($Path, $Destination)
}

# Prints a case's outcome under the suite's prefix. Write-Host belongs in a Show- function, as
# PSScriptAnalyzer's PSAvoidUsingWriteHost puts it, so Invoke-TestCase leaves the printing here.
function Show-TestResult {
    param([string]$Message)

    Write-Host "[test-install-openssh-windows] $Message"
}

function Invoke-TestCase {
    param([string]$Description, [scriptblock]$Body)

    $script:served = $v2
    $script:downloads = @()
    $script:downloadError = $null
    $script:signatureChecks = @()
    $script:signatures = @{}
    $script:moves = @()
    $script:inUse = $false
    $script:refuseRelease = $false
    Remove-Item -LiteralPath $programs, $sshdMark -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $programs | Out-Null
    try {
        & $Body
        Show-TestResult "PASS: $Description"
    }
    catch {
        Show-TestResult "FAIL: $Description -- $_"
        $script:failures++
    }
}

function Assert-That {
    param([bool]$Condition, [string]$Message)

    if (-not $Condition) { throw $Message }
}

# Installs as a run of the script does, pinned to v2 unless a case pins another release, and
# returns what it printed and what it threw.
function Invoke-Install {
    param([hashtable]$Pin = $v2, [string]$Into = $installFolder)

    $result = @{ Output = ""; Error = $null }
    try {
        $result.Output = (Install-OpenSsh -Folder $Into -ZipSha256 $Pin.ZipSha256 -SshSha256 $Pin.SshSha256 6>&1 2>&1 | ForEach-Object { "$_" }) -join "`n"
    }
    catch {
        $result.Error = "$_"
    }
    return $result
}

# Installs a release by hand, as the user did before the script existed: the ZIP's folder, renamed.
function Install-ByHand {
    param([hashtable]$Release)

    $expanded = Join-Path $testRoot "by-hand-$([guid]::NewGuid())"
    Expand-Archive -LiteralPath $Release.Zip -DestinationPath $expanded
    Move-Item -LiteralPath (Join-Path $expanded "OpenSSH-Win64") -Destination $installFolder
    Remove-Item -LiteralPath $expanded -Recurse -Force
}

# The client the folder holds, as its ssh.exe reads, or nothing.
function Get-InstalledClient {
    $client = Join-Path $installFolder "ssh.exe"
    if (Test-Path -LiteralPath $client) { return (Get-Content -LiteralPath $client -Raw).Trim() }
    return ""
}

# What Programs holds besides the install: a staging folder or a previous install left behind.
function Get-Leftover {
    return @(Get-ChildItem -LiteralPath $programs -Force | Where-Object { $_.Name -ne "OpenSSH" } | ForEach-Object { $_.Name })
}

Invoke-TestCase "dot-sourcing the script defines its functions without installing anything" {
    # given the script dot-sourced above

    # when nothing else ran

    # then
    Assert-That ($script:loadOutput -eq "") "dot-sourcing ran the install: $script:loadOutput"
    Assert-That ([bool](Get-Command Install-OpenSsh -ErrorAction SilentlyContinue)) "Install-OpenSsh is not defined"
}

Invoke-TestCase "installs the pinned release from GitHub when nothing is installed" {
    # given nothing installed

    # when
    $result = Invoke-Install

    # then
    Assert-That (-not $result.Error) "threw: $($result.Error)"
    Assert-That ((Get-InstalledClient) -eq "ssh 2") "the folder holds '$(Get-InstalledClient)'"
    Assert-That (Test-Path -LiteralPath (Join-Path $installFolder "libcrypto.dll")) "the rest of the release is missing: $(Get-ChildItem -LiteralPath $installFolder -Name)"
    Assert-That (($script:downloads -join "|") -eq "https://github.com/PowerShell/Win32-OpenSSH/releases/download/$version/OpenSSH-Win64.zip") "downloaded: $($script:downloads -join ' | ')"
    Assert-That (($script:signatureChecks -join "|") -eq "ssh.exe|ssh-add.exe") "checked the signatures of: $($script:signatureChecks -join ', ')"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
    Assert-That ($result.Output -match "installed Win32-OpenSSH $([regex]::Escape($version)) in") "the install is not reported: $($result.Output)"
    Assert-That (-not (Test-Path -LiteralPath $sshdMark)) "the ZIP's install-sshd.ps1 ran"
}

Invoke-TestCase "leaves an install whose ssh.exe has the pinned digest alone, however it got there" {
    # given the pinned release installed by hand
    Install-ByHand -Release $v2

    # when
    $result = Invoke-Install

    # then
    Assert-That (-not $result.Error) "threw: $($result.Error)"
    Assert-That ($script:downloads.Count -eq 0) "downloaded: $($script:downloads -join ' | ')"
    Assert-That ($script:moves.Count -eq 0) "moved: $($script:moves -join ' | ')"
    Assert-That ($result.Output -match "is already installed in") "the skip is not reported: $($result.Output)"
}

Invoke-TestCase "replaces an older install whole" {
    # given the previous release installed, with a file the new one does not have
    Install-ByHand -Release $v1
    Set-Content -LiteralPath (Join-Path $installFolder "only-in-v1.txt") -Value "old"

    # when
    $result = Invoke-Install

    # then
    Assert-That (-not $result.Error) "threw: $($result.Error)"
    Assert-That ((Get-InstalledClient) -eq "ssh 2") "the folder holds '$(Get-InstalledClient)'"
    Assert-That (-not (Test-Path -LiteralPath (Join-Path $installFolder "only-in-v1.txt"))) "a file of the old release is left in the folder"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
    Assert-That (($script:moves -join "|") -match "^OpenSSH -> OpenSSH\.old-[0-9a-f-]+\|OpenSSH-Win64 -> OpenSSH$") "moved: $($script:moves -join ' | ')"
}

Invoke-TestCase "leaves an install in use whole and fails, so that the next apply tries again" {
    # given the previous release installed, and a program in it running
    Install-ByHand -Release $v1
    $script:inUse = $true

    # when
    $result = Invoke-Install

    # then
    Assert-That ($result.Error -match "could not be moved aside, most likely because a program in it is running") "threw: $($result.Error)"
    Assert-That ($result.Error -match "apply again") "the error does not say what to do: $($result.Error)"
    Assert-That ((Get-InstalledClient) -eq "ssh 1") "the folder holds '$(Get-InstalledClient)'"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
}

Invoke-TestCase "puts the previous install back when the release cannot move in" {
    # given the previous release installed, and a release that cannot move into its place
    Install-ByHand -Release $v1
    $script:refuseRelease = $true

    # when
    $result = Invoke-Install

    # then
    Assert-That ($result.Error -match "could not be moved into .*, which holds what it held before") "threw: $($result.Error)"
    Assert-That ((Get-InstalledClient) -eq "ssh 1") "the folder holds '$(Get-InstalledClient)'"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
}

Invoke-TestCase "refuses a ZIP that is not the pinned one before expanding it" {
    # given the previous release installed, and a download that serves it where the new one is pinned
    Install-ByHand -Release $v1
    $script:served = $v1

    # when
    $result = Invoke-Install

    # then
    Assert-That ($result.Error -match "SHA-256 mismatch for https://") "threw: $($result.Error)"
    Assert-That ($script:signatureChecks.Count -eq 0) "checked signatures of an archive it should have refused"
    Assert-That ((Get-InstalledClient) -eq "ssh 1") "the folder holds '$(Get-InstalledClient)'"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
}

Invoke-TestCase "stops on a stale ssh.exe pin and names the digest to pin" {
    # given the new release's ZIP pinned with the old release's ssh.exe
    $pin = @{ ZipSha256 = $v2.ZipSha256; SshSha256 = $v1.SshSha256 }

    # when
    $result = Invoke-Install -Pin $pin

    # then
    Assert-That ($result.Error -match "update \`$clientSha256 to $($v2.SshSha256.ToLowerInvariant())") "threw: $($result.Error)"
    Assert-That (-not (Test-Path -LiteralPath $installFolder)) "installed a release its pin does not describe"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
}

foreach ($unsigned in @(
        @{ File = "ssh-add.exe"; Status = "NotSigned"; Name = $null },
        @{ File = "ssh.exe"; Status = "Valid"; Name = "Someone Else" },
        @{ File = "ssh.exe"; Status = "HashMismatch"; Name = "Microsoft Corporation" })) {
    Invoke-TestCase "refuses $($unsigned.File) with a $($unsigned.Status) signature by '$($unsigned.Name)', leaving the install as it was" {
        # given the previous release installed, and the new one's file signed so
        Install-ByHand -Release $v1
        $script:signatures[$unsigned.File] = [pscustomobject]@{ Status = $unsigned.Status; Name = $unsigned.Name }

        # when
        $result = Invoke-Install

        # then
        Assert-That ($result.Error -match "$([regex]::Escape($unsigned.File)) is not validly signed by Microsoft Corporation") "threw: $($result.Error)"
        Assert-That ((Get-InstalledClient) -eq "ssh 1") "the folder holds '$(Get-InstalledClient)'"
        Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
    }
}

Invoke-TestCase "fails a download that does not complete, leaving the install as it was" {
    # given the previous release installed, and no network
    Install-ByHand -Release $v1
    $script:downloadError = "Unable to connect to the remote server"

    # when
    $result = Invoke-Install

    # then
    Assert-That ($result.Error -match "Unable to connect to the remote server") "threw: $($result.Error)"
    Assert-That ((Get-InstalledClient) -eq "ssh 1") "the folder holds '$(Get-InstalledClient)'"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
}

Invoke-TestCase "refuses an archive without OpenSSH-Win64\ssh.exe" {
    # given the pinned archive holding the files without their folder
    $script:served = $flat

    # when
    $result = Invoke-Install -Pin $flat

    # then
    Assert-That ($result.Error -match "the archive holds no OpenSSH-Win64\\ssh\.exe") "threw: $($result.Error)"
    Assert-That (-not (Test-Path -LiteralPath $installFolder)) "installed from an archive without the client"
    Assert-That ((Get-Leftover).Count -eq 0) "left behind: $(Get-Leftover)"
}

Invoke-TestCase "fails without LOCALAPPDATA, before downloading anything" {
    # given no folder to install in

    # when
    $result = Invoke-Install -Into ""

    # then
    Assert-That ($result.Error -match "LOCALAPPDATA is not set") "threw: $($result.Error)"
    Assert-That ($script:downloads.Count -eq 0) "downloaded: $($script:downloads -join ' | ')"
}

Invoke-TestCase "exits 1 with an ERROR when it cannot install, which stops the apply" {
    # given the script run as chezmoi runs it, where LOCALAPPDATA is not set
    $saved = $env:LOCALAPPDATA
    $env:LOCALAPPDATA = $null

    # when
    try {
        $output = (& $pwsh -NoProfile -NonInteractive -File $scriptUnderTest 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $code = $LASTEXITCODE
    }
    finally {
        $env:LOCALAPPDATA = $saved
    }

    # then
    Assert-That ($code -eq 1) "exited ${code}: $output"
    Assert-That ($output -match "\[openssh\] ERROR: Win32-OpenSSH .* is not installed: LOCALAPPDATA is not set") "printed: $output"
}

Invoke-TestCase "never runs a script from the ZIP, a service command or an installer" {
    # given the script's syntax tree
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptUnderTest, [ref]$null, [ref]$null)

    # when
    $commands = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
            ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
    # Quoted strings only: a command's name and a bare argument are string constants too.
    $strings = @($ast.FindAll({ param($node)
                ($node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $node.StringConstantType -ne "BareWord") -or
                $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true) |
            ForEach-Object { $_.Value })

    # then
    $forbidden = @($commands | Where-Object { $_ -match 'Service|^sc(\.exe)?$|msiexec|Firewall|netsh|winget|Start-Process|\.ps1$' })
    Assert-That ($forbidden.Count -eq 0) "runs: $($forbidden -join ', ')"
    Assert-That ($commands -contains "Invoke-WebRequest" -and $commands -contains "Expand-Archive") "the syntax tree is not the installer's: $($commands -join ', ')"
    $named = @($strings | Where-Object { $_ -match 'sshd|install-|\.ps1' })
    Assert-That ($named.Count -eq 0) "names: $($named -join ', ')"
}

Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue

if ($script:failures -gt 0) {
    exit 1
}
Write-Host "[test-install-openssh-windows] all Win32-OpenSSH install tests passed"
exit 0
