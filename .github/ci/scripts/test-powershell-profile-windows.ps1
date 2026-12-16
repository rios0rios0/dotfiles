# Exercises how PowerShell 7 gets its profile on Windows. Windows Terminal's PowerShell profile
# (AppData/Local/Packages/Microsoft.WindowsTerminal_+/LocalState/settings.json) starts pwsh with a
# command line that dot-sources ~/.config/powershell/profile.ps1, which chezmoi deploys from
# dot_config/powershell/profile.ps1. That command runs here in a child pwsh whose home is a scratch
# folder holding the profile: with a stub oh-my-posh, the init gets the theme's path and what it
# prints lands in the session's own scope; without one, the session starts with no error. Where
# Win32-OpenSSH is installed under %LOCALAPPDATA%, its folder comes first on PATH, once, ahead of
# Windows' own client; where it is not, PATH stays as it was. Runs under pwsh on Linux, where $HOME
# follows the HOME variable.

$repo = Join-Path $PSScriptRoot "../../.."
$settingsPath = Join-Path $repo "AppData/Local/Packages/Microsoft.WindowsTerminal_+/LocalState/settings.json"
$profileSource = Join-Path $repo "dot_config/powershell/profile.ps1"
$pwsh = (Get-Process -Id $PID).Path
$script:failures = 0

Write-Host "[test-powershell-profile-windows] testing PowerShell 7's profile from Windows Terminal..."

$root = Join-Path ([System.IO.Path]::GetTempPath()) "pwsh-profile-test-$([guid]::NewGuid())"

$terminalProfile = (Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json).profiles.list |
    Where-Object { $_.source -eq "Windows.Terminal.PowershellCore" }
$commandLine = [string]$terminalProfile.commandline

# Prints a case's outcome under the suite's prefix. Write-Host belongs in a Show- function, as
# PSScriptAnalyzer's PSAvoidUsingWriteHost puts it, so Invoke-TestCase leaves the printing here.
function Show-TestResult {
    param([string]$Message)

    Write-Host "[test-powershell-profile-windows] $Message"
}

function Invoke-TestCase {
    param([string]$Description, [scriptblock]$Body)

    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path (Join-Path $root ".config/powershell") -Force | Out-Null
    Copy-Item -LiteralPath $profileSource -Destination (Join-Path $root ".config/powershell/profile.ps1")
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

# Runs what Windows Terminal hands to -Command in a child pwsh whose home is the scratch folder,
# between $Prelude and $Probe, and returns everything the session printed.
function Invoke-TerminalCommand {
    param([string]$Prelude, [string]$Probe)

    $command = [regex]::Match($commandLine, '-Command "(.*)"$').Groups[1].Value
    $savedHome = $env:HOME
    try {
        $env:HOME = $root
        $session = (@($Prelude, $command, $Probe) | Where-Object { $_ }) -join "; "
        (& $pwsh -NoProfile -NonInteractive -Command $session 2>&1 | ForEach-Object { "$_" }) -join "`n"
    }
    finally {
        $env:HOME = $savedHome
    }
}

Invoke-TestCase "starts pwsh through its alias, keeps the session open, and dot-sources the profile" {
    Assert-That ($commandLine -ceq 'pwsh.exe -NoExit -Command ". $HOME/.config/powershell/profile.ps1"') "command line: $commandLine"
}

Invoke-TestCase "runs Oh My Posh's init with the theme, in the session's own scope" {
    $output = Invoke-TerminalCommand -Prelude 'function oh-my-posh { "`$ompInit = ''$($args -join '' '')''" }' -Probe '"init=$ompInit"'
    $theme = Join-Path $root ".oh-my-posh.json"
    Assert-That ($output -ceq "init=init pwsh --config $theme") "printed: $output"
}

Invoke-TestCase "starts the session with no error where Oh My Posh is not installed" {
    $output = Invoke-TerminalCommand -Probe '"started"'
    Assert-That ($output -ceq "started") "printed: $output"
}

# Win32-OpenSSH's folder under the scratch %LOCALAPPDATA%, and a prelude that points the session at
# it. Join-Path, as the profile builds it, so the separators match on any OS.
$localAppData = Join-Path $root "AppData/Local"
$openssh = Join-Path (Join-Path $localAppData "Programs") "OpenSSH"
$pointAtScratch = "`$env:LOCALAPPDATA = '$localAppData'"
$probeFirst = '"first=$(($env:PATH -split [System.IO.Path]::PathSeparator)[0])"'

Invoke-TestCase "puts Win32-OpenSSH's folder first on PATH, ahead of Windows' own client, and nothing in the session" {
    # given Win32-OpenSSH installed
    New-Item -ItemType Directory -Path $openssh -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $openssh "ssh.exe") -Value "client"

    # when
    $output = Invoke-TerminalCommand -Prelude $pointAtScratch -Probe "$probeFirst; `"leaked=`$([bool](Get-Variable -Name openssh, first -ErrorAction SilentlyContinue))`""

    # then
    Assert-That ($output -ceq "first=$openssh`nleaked=False") "printed: $output"
}

Invoke-TestCase "puts it there once, where PATH already starts with it" {
    # given Win32-OpenSSH installed, and a session started from one that ran the profile
    New-Item -ItemType Directory -Path $openssh -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $openssh "ssh.exe") -Value "client"
    $prelude = "$pointAtScratch; `$env:PATH = '$openssh' + [System.IO.Path]::PathSeparator + `$env:PATH"

    # when
    $output = Invoke-TerminalCommand -Prelude $prelude -Probe '"count=$(@($env:PATH -split [System.IO.Path]::PathSeparator | Where-Object { $_ -eq (Join-Path (Join-Path $env:LOCALAPPDATA ''Programs'') ''OpenSSH'') }).Count)"'

    # then
    Assert-That ($output -ceq "count=1") "printed: $output"
}

Invoke-TestCase "leaves PATH as it was where Win32-OpenSSH is not installed" {
    # given no ssh.exe in the folder
    $before = ($env:PATH -split [System.IO.Path]::PathSeparator)[0]

    # when
    $output = Invoke-TerminalCommand -Prelude $pointAtScratch -Probe $probeFirst

    # then
    Assert-That ($output -ceq "first=$before") "printed: $output"
}

Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue

if ($script:failures -gt 0) {
    exit 1
}
Write-Host "[test-powershell-profile-windows] all PowerShell profile tests passed"
exit 0
