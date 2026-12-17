# Adds the git hosts' keys to ~\.ssh\known_hosts, so git over SSH never stops at a host-key prompt:
# WSL's git and ssh run Windows' ssh.exe too, where nothing can answer one, and read and write the
# same file. Only the keys it lacks are added (StrictHostKeyChecking=accept-new), and it is never
# emptied: it holds the key of every host Windows or WSL has connected to, and a key that changed is
# for a person to check, not for a scan to replace.
#
# Each scan signs in as git with public-key authentication off: ssh records the host's key, then
# fails to sign in without asking the SSH agent -- 1Password on Windows -- for a signature.
#
# Dot-sourcing the script, as `make test ONLY=ssh-known-hosts-windows` does, stops before anything
# runs, with the function defined.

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

$prefix = "ssh-known-hosts"

# Every git endpoint the SSH config reaches: the git hosts on SSH's own port, and the port-443
# endpoints the Windows aliases connect to directly, with no nc-based fallback as on Linux and
# Android: ssh.github.com for GitHub's repositories and gists, altssh.gitlab.com for GitLab and
# altssh.bitbucket.org for Bitbucket.
$gitEndpoints = @(
    @{ Host = "github.com" },
    @{ Host = "gist.github.com" },
    @{ Host = "gitlab.com" },
    @{ Host = "ssh.dev.azure.com" },
    @{ Host = "bitbucket.org" },
    @{ Host = "ssh.github.com"; Port = 443 },
    @{ Host = "altssh.gitlab.com"; Port = 443 },
    @{ Host = "altssh.bitbucket.org"; Port = 443 }
)

# Adds the key of each git endpoint that the user's known_hosts lacks, after creating $SshFolder and
# an empty known_hosts in it where they are missing. ssh itself writes the user's known_hosts, which
# is the one in $SshFolder whenever chezmoi runs this.
function Add-GitHostKey {
    param([string]$SshFolder)

    if (-not (Test-Path -LiteralPath $SshFolder)) {
        New-Item -ItemType Directory -Path $SshFolder | Out-Null
    }
    $knownHostsPath = [System.IO.Path]::Combine($SshFolder, "known_hosts")
    if (-not (Test-Path -LiteralPath $knownHostsPath)) {
        New-Item -ItemType File -Path $knownHostsPath | Out-Null
    }

    foreach ($endpoint in $gitEndpoints) {
        $portArgs = @()
        $name = $endpoint.Host
        if ($endpoint.Port) {
            $portArgs = @("-p", "$($endpoint.Port)")
            $name = "[$($endpoint.Host)]:$($endpoint.Port)"
            Write-Host "[$prefix] scanning $($endpoint.Host) on port $($endpoint.Port)..."
        }
        else {
            Write-Host "[$prefix] scanning $($endpoint.Host)..."
        }
        $output = ssh -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o PubkeyAuthentication=no `
            -o ConnectTimeout=10 @portArgs -T "git@$($endpoint.Host)" 2>&1 | Out-String
        if ($output -match "Host key verification failed") {
            Write-Host "[$prefix] WARN: $name showed a key other than the one known_hosts holds for it, and ssh refused it: check the key the host publishes, then run ssh-keygen -R `"$name`" and connect once from a terminal to accept the new one"
        }
    }

    $onPort443 = @($gitEndpoints | Where-Object { $_.Port }).Count
    Write-Host "[$prefix] known_hosts populated with $($gitEndpoints.Count - $onPort443) hosts plus $onPort443 port-443 endpoints"
}

if ($MyInvocation.InvocationName -eq ".") { return }

Add-GitHostKey -SshFolder ([System.IO.Path]::Combine($HOME, ".ssh"))
