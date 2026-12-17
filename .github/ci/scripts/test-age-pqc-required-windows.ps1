# Exercises .chezmoiscripts/run_after_windows-007-require-post-quantum-age.ps1, which sets the user's
# AGE_PQC_REQUIRED to YES on every apply, so that age refuses every classic key on Windows as it does
# in every shell on Linux and Android. YES, spelled exactly so, is left alone, with nothing written
# or printed; anything else -- no value, an empty one, a value age takes in no other spelling
# (`yes`), a weaker one -- is replaced, named in the message, and the running programs are told. A
# failed write and a failed broadcast only warn.
#
# Get-UserVariable, Write-UserVariable and Send-EnvironmentChange are replaced after the script is
# dot-sourced, so this runs under pwsh on any OS and touches no registry. test-age-pqc-required.sh
# checks what age does with the value.

$scriptUnderTest = Join-Path $PSScriptRoot "../../../.chezmoiscripts/run_after_windows-007-require-post-quantum-age.ps1"
$script:failures = 0

Write-Host "[test-age-pqc-required-windows] testing the user's AGE_PQC_REQUIRED..."

# Defines the functions without touching the registry.
. $scriptUnderTest

# Defined after the dot-source, these replace the script's own functions of the same names.
function Get-UserVariable {
    param([string]$Name)

    $script:reads += , $Name
    return $script:userValue
}

function Write-UserVariable {
    param([string]$Name, [string]$Value)

    if ($script:writeFails) { throw "access denied" }
    $script:writes += , @{ Name = $Name; Value = $Value }
}

function Send-EnvironmentChange {
    $script:broadcasts++
    if ($script:broadcastFails) { throw "no window answered" }
}

# Prints a case's outcome under the suite's prefix. Write-Host belongs in a Show- function, as
# PSScriptAnalyzer's PSAvoidUsingWriteHost puts it, so Invoke-TestCase leaves the printing here.
function Show-TestResult {
    param([string]$Message)

    Write-Host "[test-age-pqc-required-windows] $Message"
}

function Invoke-TestCase {
    param([string]$Description, [scriptblock]$Body)

    # A user with no AGE_PQC_REQUIRED, whose write and broadcast go through.
    $script:userValue = $null
    $script:reads = @()
    $script:writes = @()
    $script:broadcasts = 0
    $script:writeFails = $false
    $script:broadcastFails = $false
    try {
        & $Body
        Show-TestResult "PASS: $Description"
    }
    catch {
        Show-TestResult "FAIL: $Description -- $_"
        $script:failures++
    }
}

# Runs the script's work and returns every line it printed.
function Get-AgePqcOutput {
    (Invoke-AgePqcRequired 6>&1 2>&1 | ForEach-Object { "$_" }) -join "`n"
}

function Assert-That {
    param([bool]$Condition, [string]$Message)

    if (-not $Condition) { throw $Message }
}

# The one value written, after checking that exactly one was, to the user's AGE_PQC_REQUIRED.
function Get-OnlyWrite {
    Assert-That ($script:writes.Count -eq 1) "expected one write, got $($script:writes.Count)"
    Assert-That ($script:writes[0].Name -ceq "AGE_PQC_REQUIRED") "wrote the variable $($script:writes[0].Name)"
    return $script:writes[0]
}

Invoke-TestCase "sets YES for a user who has no value, and tells the running programs" {
    $output = Get-AgePqcOutput
    Assert-That ($script:reads.Count -eq 1 -and $script:reads[0] -ceq "AGE_PQC_REQUIRED") "read the variables: $($script:reads -join ', ')"
    Assert-That ((Get-OnlyWrite).Value -ceq "YES") "wrote: $($script:writes[0].Value)"
    Assert-That ($script:broadcasts -eq 1) "broadcast $($script:broadcasts) times"
    Assert-That ($output -match "\[age-pqc\] set the user's AGE_PQC_REQUIRED to YES: age refuses every classic key") "the change is not reported: $output"
    Assert-That ($output -notmatch "WARN|it was") "printed: $output"
}

Invoke-TestCase "writes and prints nothing while the value is YES" {
    $script:userValue = "YES"
    $output = Get-AgePqcOutput
    Assert-That ($script:writes.Count -eq 0 -and $script:broadcasts -eq 0) "wrote: $($script:writes.Value -join '; ')"
    Assert-That (-not $output) "printed: $output"
}

Invoke-TestCase "replaces a lowercase yes, which age refuses as an invalid value" {
    $script:userValue = "yes"
    $output = Get-AgePqcOutput
    Assert-That ((Get-OnlyWrite).Value -ceq "YES") "wrote: $($script:writes[0].Value)"
    Assert-That ($output -match [regex]::Escape("set the user's AGE_PQC_REQUIRED to YES (it was `"yes`")")) "printed: $output"
}

Invoke-TestCase "replaces a value that lets age use classic keys" {
    foreach ($weaker in @("ALLOW_INSECURE", "ALLOW_ONLY_DECRYPT")) {
        $script:writes = @()
        $script:userValue = $weaker
        $output = Get-AgePqcOutput
        Assert-That ((Get-OnlyWrite).Value -ceq "YES") "wrote over $($weaker): $($script:writes[0].Value)"
        Assert-That ($output -match [regex]::Escape("(it was `"$weaker`")")) "printed: $output"
    }
}

Invoke-TestCase "replaces an empty value without naming it" {
    $script:userValue = ""
    $output = Get-AgePqcOutput
    Assert-That ((Get-OnlyWrite).Value -ceq "YES") "wrote: $($script:writes[0].Value)"
    Assert-That ($output -notmatch "it was") "printed: $output"
}

Invoke-TestCase "only warns when the write fails, and tells no program" {
    $script:writeFails = $true
    $output = Get-AgePqcOutput
    Assert-That ($script:broadcasts -eq 0) "broadcast after a failed write"
    Assert-That ($output -match "WARN: the user's AGE_PQC_REQUIRED was not set to YES: access denied; the next apply tries again") "printed: $output"
}

Invoke-TestCase "keeps the value it wrote and only warns when the broadcast fails" {
    $script:broadcastFails = $true
    $output = Get-AgePqcOutput
    Get-OnlyWrite | Out-Null
    Assert-That ($output -match "WARN: set the user's AGE_PQC_REQUIRED to YES, but running programs were not told \(no window answered\); sign out and back in") "printed: $output"
}

if ($script:failures -gt 0) {
    Write-Host "[test-age-pqc-required-windows] $($script:failures) test(s) failed"
    exit 1
}
Write-Host "[test-age-pqc-required-windows] all AGE_PQC_REQUIRED tests passed"
exit 0
