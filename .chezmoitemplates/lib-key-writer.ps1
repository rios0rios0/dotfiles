# The key writer Windows' two key scripts share, run_after_windows-001-create-ssh-public-keys.ps1.tmpl
# and run_after_windows-002-create-ssh-pems.ps1.tmpl, which pull this in through a chezmoi `template`
# directive; lib-key-writer.sh is its Android twin. Files under .chezmoitemplates/ are parsed as
# templates themselves, so this one holds no template action delimiter, not even in a comment.
#
#   Save-KeyFile -Prefix <prefix> -Name <file> -Content <base64>
#       saves the bytes <base64> encodes as ~\.ssh\<file>, unless the file holds exactly those bytes
#       already, and names the writer in what it prints ([windows-ssh-keys], [windows-pem-keys])
#
# Each writer encodes the whole file at render time, the key and one LF newline as UTF-8, in
# base64, so nothing in a key reaches PowerShell as code: a double-quoted string expands `$` and
# the backtick's escapes, and a here-string ends at any line that starts with its terminator. The
# bytes are written as they are, through .NET, since Windows PowerShell 5.1 may run this as well as
# pwsh: no BOM and no CRLF, which either one's Set-Content adds. A key is staged beside its file and
# then replaced into place, which keeps the file's own ACL, so nothing ever reads half a key; a
# folder where the key goes fails the run rather than receiving the key; and no key is printed.

function Save-KeyFile {
    param([string] $Prefix, [string] $Name, [string] $Content)
    $folder = Join-Path -Path $HOME -ChildPath '.ssh'
    [System.IO.Directory]::CreateDirectory($folder) | Out-Null
    # A run cut short between staging a key and moving it into place left it in a file named as
    # this names them below, which no key's file is: each ends in its type, or in .pub.
    Get-ChildItem -LiteralPath $folder -Force -File |
        Where-Object { $_.Name -cmatch '^\.key-writer\.[a-z0-9]{8}\.[a-z0-9]{3}$' } |
        Remove-Item -Force
    $target = Join-Path -Path $folder -ChildPath $Name
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and
        ([System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($target)) -ceq $Content)) {
        return
    }
    if (Test-Path -LiteralPath $target -PathType Container) {
        Write-Host "[$Prefix] ERROR: `"$target`" is a folder, so the key cannot be saved there"
        exit 1
    }
    $staged = Join-Path -Path $folder -ChildPath ('.key-writer.' + [System.IO.Path]::GetRandomFileName())
    try {
        [System.IO.File]::WriteAllBytes($staged, [System.Convert]::FromBase64String($Content))
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            [System.IO.File]::Replace($staged, $target, [NullString]::Value)
        }
        else {
            [System.IO.File]::Move($staged, $target)
        }
    }
    finally {
        if (Test-Path -LiteralPath $staged) {
            Remove-Item -LiteralPath $staged -Force
        }
    }
    Write-Host "[$Prefix] wrote `"$target`""
}
