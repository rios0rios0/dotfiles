# PowerShell 7's profile on Windows. PowerShell reads its own profile only from the Documents
# folder Windows reports, which OneDrive can move and Controlled Folder Access guards, so chezmoi
# keeps this one in the user folder instead, and Windows Terminal's PowerShell profile dot-sources
# it: `pwsh.exe -NoExit -Command ". $HOME/.config/powershell/profile.ps1"`. A PowerShell started
# anywhere else skips it. See "PowerShell Profile (Oh My Posh)" in the dotfiles' CLAUDE.md.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '', Justification = 'oh-my-posh init prints the script that sets up the prompt')]
param()

# Win32-OpenSSH, which chezmoi installs in %LOCALAPPDATA%\Programs\OpenSSH, ahead of Windows' own
# client in System32\OpenSSH, which the machine's PATH puts first: `ssh` and `ssh-add` then exchange
# keys post-quantum, as Git does. In a script block, so that its variables stay out of the session.
# See "Post-Quantum SSH" in the dotfiles' AGENTS.md.
& {
    if (-not $env:LOCALAPPDATA) { return }
    $openssh = Join-Path (Join-Path $env:LOCALAPPDATA 'Programs') 'OpenSSH'
    $first = ($env:PATH -split [System.IO.Path]::PathSeparator)[0]
    if ((Test-Path -LiteralPath (Join-Path $openssh 'ssh.exe')) -and $first -ne $openssh) {
        $env:PATH = $openssh + [System.IO.Path]::PathSeparator + $env:PATH
    }
}

if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    oh-my-posh init pwsh --config (Join-Path $HOME '.oh-my-posh.json') | Invoke-Expression
}
