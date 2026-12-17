# Exercises .chezmoiscripts/run_once_after_windows-001-create-ssh-known-hosts.ps1, which adds the
# git hosts' keys to ~\.ssh\known_hosts on a Windows device's first apply and whenever the script
# changes. That file holds the key of every host Windows or WSL has connected to, since WSL's ssh is
# Windows' ssh.exe, and the scan once emptied it with New-Item -Force on every run after the first.
# A known_hosts that holds keys is left byte for byte, a missing folder and file are created, every
# git endpoint is scanned with accept-new and without public-key authentication, a host key ssh
# refused is a warning, and nothing else is printed.
#
# ssh is a function of this test, so this runs under pwsh on any OS, connects nowhere, and writes
# only under a temporary folder.

$scriptUnderTest = Join-Path $PSScriptRoot "../../../.chezmoiscripts/run_once_after_windows-001-create-ssh-known-hosts.ps1"
$script:failures = 0
$script:sshCalls = @()
$script:sshAnswers = @{}

Write-Host "[test-ssh-known-hosts-windows] testing the known-hosts scan..."

# Answers in place of ssh.exe: records each call's arguments, and prints what $script:sshAnswers
# holds for the call's destination. Defined before the dot-source, so that a script that scanned
# while loading would reach no host and no real known_hosts.
function ssh {
    $script:sshCalls += , ($args -join " ")
    $destination = "$($args[-1])"
    if ($script:sshAnswers.ContainsKey($destination)) { $script:sshAnswers[$destination] }
}

# Defines the function without scanning anything.
$script:loadOutput = (. $scriptUnderTest 6>&1 2>&1 | ForEach-Object { "$_" }) -join "`n"
$script:loadCalls = $script:sshCalls.Count

# Prints a case's outcome under the suite's prefix. Write-Host belongs in a Show- function, as
# PSScriptAnalyzer's PSAvoidUsingWriteHost puts it, so Invoke-TestCase leaves the printing here.
function Show-TestResult {
    param([string]$Message)

    Write-Host "[test-ssh-known-hosts-windows] $Message"
}

function Invoke-TestCase {
    param([string]$Description, [scriptblock]$Body)

    # A home of its own, with no .ssh folder, whose ssh answers nothing.
    $script:sandbox = Join-Path ([System.IO.Path]::GetTempPath()) "ssh-known-hosts-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $script:sandbox | Out-Null
    $script:sshFolder = Join-Path $script:sandbox ".ssh"
    $script:knownHosts = Join-Path $script:sshFolder "known_hosts"
    $script:sshCalls = @()
    $script:sshAnswers = @{}
    try {
        & $Body
        Show-TestResult "PASS: $Description"
    }
    catch {
        Show-TestResult "FAIL: $Description -- $_"
        $script:failures++
    }
    finally {
        Remove-Item -LiteralPath $script:sandbox -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Assert-That {
    param([bool]$Condition, [string]$Message)

    if (-not $Condition) { throw $Message }
}

# Runs the scan on the sandbox's .ssh folder and returns every line it printed.
function Invoke-Scan {
    (Add-GitHostKey -SshFolder $script:sshFolder 6>&1 2>&1 | ForEach-Object { "$_" }) -join "`n"
}

Invoke-TestCase "dot-sourcing the script defines its function without scanning anything" {
    # given the script dot-sourced above

    # when nothing else ran

    # then
    Assert-That ($script:loadOutput -eq "") "dot-sourcing printed: $script:loadOutput"
    Assert-That ($script:loadCalls -eq 0) "dot-sourcing ran ssh $script:loadCalls times"
    Assert-That ([bool](Get-Command Add-GitHostKey -ErrorAction SilentlyContinue)) "Add-GitHostKey is not defined"
}

Invoke-TestCase "keeps every key a known_hosts already holds, byte for byte" {
    # given a known_hosts holding another host's key, a hashed entry and a certificate authority,
    # with CRLF line endings and no newline at its end
    New-Item -ItemType Directory -Path $script:sshFolder | Out-Null
    $held = "bastion.example.com ssh-ed25519 fixture-host-key-placeholder`r`n" +
        "|1|fixture-salt-placeholder|fixture-hash-placeholder ssh-ed25519 fixture-host-key-placeholder`r`n" +
        "@cert-authority *.example.com ssh-ed25519 fixture-ca-key-placeholder"
    [System.IO.File]::WriteAllText($script:knownHosts, $held)
    $before = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:knownHosts))

    # when
    Invoke-Scan | Out-Null

    # then
    $after = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:knownHosts))
    Assert-That ($after -ceq $before) "known_hosts changed to: $([System.IO.File]::ReadAllText($script:knownHosts))"
    Assert-That ($script:sshCalls.Count -eq 8) "ran ssh $($script:sshCalls.Count) times"
}

Invoke-TestCase "creates the .ssh folder and an empty known_hosts where neither exists, printing only its own lines" {
    # given a home with no .ssh folder

    # when
    $output = Invoke-Scan

    # then
    Assert-That (Test-Path -LiteralPath $script:sshFolder -PathType Container) "no .ssh folder"
    Assert-That (Test-Path -LiteralPath $script:knownHosts -PathType Leaf) "no known_hosts"
    Assert-That ((Get-Item -LiteralPath $script:knownHosts).Length -eq 0) "known_hosts is not empty"
    $foreign = @($output -split "`n" | Where-Object { $_ -notmatch '^\[ssh-known-hosts\] ' })
    Assert-That ($foreign.Count -eq 0) "printed lines that are not its own: $($foreign -join ' | ')"
}

Invoke-TestCase "creates known_hosts in a .ssh folder that lacks it, leaving the folder's other files alone" {
    # given a .ssh folder that holds only a public key
    New-Item -ItemType Directory -Path $script:sshFolder | Out-Null
    $publicKey = Join-Path $script:sshFolder "laptop@mine.ssh.pub"
    [System.IO.File]::WriteAllText($publicKey, "fixture-public-key-placeholder`n")

    # when
    Invoke-Scan | Out-Null

    # then
    Assert-That ((Get-Item -LiteralPath $script:knownHosts).Length -eq 0) "known_hosts is not an empty file"
    Assert-That ([System.IO.File]::ReadAllText($publicKey) -ceq "fixture-public-key-placeholder`n") "the public key changed"
}

Invoke-TestCase "scans the five git hosts on SSH's port and three endpoints on 443, with accept-new and no public-key authentication" {
    # given a home with no .ssh folder
    $options = "-o StrictHostKeyChecking=accept-new -o BatchMode=yes -o PubkeyAuthentication=no -o ConnectTimeout=10"
    $expected = @(
        "$options -T git@github.com",
        "$options -T git@gist.github.com",
        "$options -T git@gitlab.com",
        "$options -T git@ssh.dev.azure.com",
        "$options -T git@bitbucket.org",
        "$options -p 443 -T git@ssh.github.com",
        "$options -p 443 -T git@altssh.gitlab.com",
        "$options -p 443 -T git@altssh.bitbucket.org"
    )

    # when
    $output = Invoke-Scan

    # then
    Assert-That (($script:sshCalls -join "`n") -ceq ($expected -join "`n")) "ran ssh with: $($script:sshCalls -join ' | ')"
    Assert-That ($output -match [regex]::Escape("[ssh-known-hosts] scanning github.com...")) "the scan of github.com is not reported: $output"
    Assert-That ($output -match [regex]::Escape("[ssh-known-hosts] scanning ssh.github.com on port 443...")) "the port-443 scan is not reported: $output"
    Assert-That ($output -match [regex]::Escape("[ssh-known-hosts] known_hosts populated with 5 hosts plus 3 port-443 endpoints")) "the summary is missing: $output"
    Assert-That ($output -notmatch "WARN") "warned: $output"
}

Invoke-TestCase "warns about a host whose key ssh refused, naming the entry to remove, and scans the rest" {
    # given a known_hosts whose key for ssh.github.com on 443 is not the one the host shows
    $script:sshAnswers["git@ssh.github.com"] = "Host key verification failed."

    # when
    $output = Invoke-Scan

    # then
    Assert-That ($script:sshCalls.Count -eq 8) "ran ssh $($script:sshCalls.Count) times"
    Assert-That ($output -match [regex]::Escape("[ssh-known-hosts] WARN: [ssh.github.com]:443 showed a key other than the one known_hosts holds for it, and ssh refused it")) "the refusal is not reported: $output"
    Assert-That ($output -match [regex]::Escape('ssh-keygen -R "[ssh.github.com]:443"')) "the entry to remove is not named: $output"
    Assert-That ([regex]::Matches($output, "WARN").Count -eq 1) "warned about another host: $output"
}

if ($script:failures -gt 0) {
    Write-Host "[test-ssh-known-hosts-windows] $($script:failures) test(s) failed"
    exit 1
}
Write-Host "[test-ssh-known-hosts-windows] all known-hosts tests passed"
exit 0
