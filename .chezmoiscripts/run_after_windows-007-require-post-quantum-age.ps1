# Sets the user's AGE_PQC_REQUIRED to YES, so that age refuses every classic key on Windows as it
# does in every shell on Linux and Android, where ~/.zshenv sets the same (see "Age Keys" in
# AGENTS.md). age 1.4.0 then encrypts to no recipient that is not post-quantum (an X25519 `age1`
# one, an SSH key) and decrypts no file encrypted to one; unset, it does both with a warning.
#
# A `run_after_` script, not `run_once_`: it runs on every apply, so a value removed or changed by
# hand is set back by the next apply, and it writes and prints nothing while the value is already
# YES. That spelling exactly, compared case-sensitively: age takes no other, and with any other
# value every age command fails with `invalid AGE_PQC_REQUIRED value`. It writes the user's
# variable, under HKCU, which needs no administrator rights, and leaves the machine's alone: a
# user's variable wins over the machine's of the same name. One session can still open a file
# written to a classic key, with that key, after `$env:AGE_PQC_REQUIRED = "ALLOW_ONLY_DECRYPT"`. A
# failure only warns, since the next apply tries again.
#
# The registry read, the write and the broadcast after it are functions of their own, for
# test-age-pqc-required-windows.ps1, which dot-sources this file and replaces them; chezmoi passes
# no argument.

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

$prefix = "age-pqc"
$variableName = "AGE_PQC_REQUIRED"
$requiredValue = "YES"

# The user's variable as the registry holds it, unexpanded; $null when there is none.
function Get-UserVariable {
    param([string]$Name)

    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment")
    if ($null -eq $key) { return $null }
    try {
        return $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    }
    finally {
        $key.Close()
    }
}

# Writes the user's variable as a REG_SZ value, the kind the Environment Variables dialog gives a
# value that names no other variable.
function Write-UserVariable {
    param([string]$Name, [string]$Value)

    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("Environment")
    try {
        $key.SetValue($Name, $Value, [Microsoft.Win32.RegistryValueKind]::String)
    }
    finally {
        $key.Close()
    }
}

# Tells the running programs that the environment changed, as the Environment Variables dialog does,
# so that Explorer, which starts Windows Terminal, passes the new value on without a sign-out.
function Send-EnvironmentChange {
    if (-not ("Dotfiles.EnvironmentChange" -as [type])) {
        Add-Type -Namespace Dotfiles -Name EnvironmentChange -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);'
    }
    $result = [UIntPtr]::Zero
    # HWND_BROADCAST and WM_SETTINGCHANGE; SMTO_ABORTIFHUNG skips a hung window instead of waiting
    # on it, and any other window gets five seconds at most.
    [void][Dotfiles.EnvironmentChange]::SendMessageTimeout([IntPtr]0xffff, 0x1a, [UIntPtr]::Zero, "Environment", 2, 5000, [ref]$result)
}

# Sets the user's AGE_PQC_REQUIRED to YES unless it already is, naming any value it replaces.
function Invoke-AgePqcRequired {
    $current = Get-UserVariable -Name $variableName
    if ($current -ceq $requiredValue) { return }

    $replaced = if ($current) { " (it was `"$current`")" } else { "" }
    try {
        Write-UserVariable -Name $variableName -Value $requiredValue
    }
    catch {
        Write-Host "[$prefix] WARN: the user's $variableName was not set to $requiredValue$($replaced): $_; the next apply tries again"
        return
    }
    try {
        Send-EnvironmentChange
        Write-Host "[$prefix] set the user's $variableName to $requiredValue$($replaced): age refuses every classic key in the programs started from now on; restart Windows Terminal for its shells to see it"
    }
    catch {
        Write-Host "[$prefix] WARN: set the user's $variableName to $requiredValue$($replaced), but running programs were not told ($_); sign out and back in for Windows Terminal to see it"
    }
}

# Dot-sourcing the script, as `make test ONLY=age-pqc-required-windows` does, stops here with the
# functions defined; running it sets the variable when it is not YES.
if ($MyInvocation.InvocationName -eq ".") { return }

Invoke-AgePqcRequired
