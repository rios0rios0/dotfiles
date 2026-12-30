# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

This file is not edited by hand. Every change writes its own fragment under
`.changes/unreleased/` with [chlog](https://github.com/luizjhonata/chlog), and a release compiles
the pending fragments into a version section here — so two branches each adding an entry no
longer touch the same lines, and a rebase that used to conflict on this file now conflicts on
nothing.

When a new release is proposed:

1. Create a new branch `bump/x.x.x` (this isn't a long-lived branch!!!);
2. The fragments pending under `.changes/unreleased/` are compiled into a version section by `chlog batch auto && chlog merge` (AutoBump does this for you — it reads the fragments directly);
3. Open a Pull Request with the bump version changes targeting the `main` branch;
4. When the Pull Request is merged a new Git tag must be created using [GitHub environment](https://github.com/rios0rios0/dotfiles/tags).

Releases to productive environments should run from a tagged version.
Exceptions are acceptable depending on the circumstances (critical bug fixes that can be cherry-picked, etc.).

## [Unreleased]

## [4.0.1] - 2026-12-30

### Changed

- changed the gitleaks CI scans with from `8.24.0` to `8.30.1`, the release the shared pipelines pin and the machines run, checked it against the checksums published with the release, and installed it for the tests too, which commit through the global pre-commit hook with it

### Fixed

- fixed every commit on Linux being refused while the GitGuardian workspace had no calls left for the month, which left `--no-verify`, and so no scan at all, as the only way to commit: the global pre-commit hook now has gitleaks scan the staged lines then, with its own rules and the shared pipelines', and refuses the commit when it finds a secret or cannot scan; any other ggshield failure, and a machine without gitleaks, still refuses it
- fixed the `windows-module-path`, `chezmoiignore` and `aifiles-sync` tests failing at random on a busy machine with nothing wrong: each piped a program into `head` or `grep -q`, which stop reading once they have what they need, and when that killed the program, `pipefail` reported a failed check; the tests now read the whole output, and a new case, a script longer than a pipe holds, fails every time with the old `windows-module-path` check

## [4.0.0] - 2026-12-23

### Added

- added `.github/CODEOWNERS` naming `@rios0rios0` the code owner of every path, so the code-owner review the default branch requires needs the owner's approval

### Changed

- **BREAKING CHANGE:** changed the 1Password items a device note lists to carry their type in front instead of at the end, `<type>:<context>@<target>` (`ssh:laptop@mine`, `pem:acme@deploy`, `docker:mine@ghcr.io`), so that each line of the note is its item's title as it is, the type keeping titles of different types apart: `.chezmoitemplates/lib-note-line.tmpl` reads every line for every template and still reads a line of the old shape, `<type>:<name>.<type>`, as the item `<name>.<type>`, which `run_after_zz-warn-old-item-names.tmpl` warns about once an apply, naming the title to rename the item and the line to, so a note moves over one line at a time; every key file keeps the name it had, `<name>.<type>`, which `.chezmoitemplates/lib-item-file-name.tmpl` now gives the SSH config and the Windows and Android key writers, since Windows reads a `:` in a path as an alternate data stream; a Docker registry without a `registry name` is the host after the `@` of either shape; and the Windows PEM writer no longer looks for the copy an earlier revision saved under a bare title, which only a title of neither shape could have left. A line of neither shape, whose name does not end in its type, such as `ssh:Laptop key`, now names the item titled as the line is, so give its item the type in front before the next apply; "Item names" in `AGENTS.md` says how to move a note over
- changed `replaced` in `.chezmoidata/age-keys.yaml` into an optional field, set only while archives written to the old key remain, and dropped its two entries, whose classic items were deleted from 1Password on 2026-12-21: `omniroute-restore` and `secrets-restore` name an old key's 1Password item only while one is set
- changed the Chrome DevTools MCP server to show the browser in a window whenever the session has a display, adding `--headless` only where there is none (tmux, SSH, the tailnet), through a new `chrome-devtools-mcp-launch` launcher that both Claude Code and OpenCode start
- changed the failure `secrets-restore` and `omniroute-restore` print for an archive no key opens to say that the item of the key a rotation replaced may have to be restored from 1Password's Archive first, as the classic backup keys' items were archived on 2026-12-17, and that an archive written to a classic key also needs `AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT` in front of the restore
- changed the file names no key may have, `.chezmoitemplates/lib-unsafe-file-name.tmpl`, to the same set on every platform: besides a `:`, a `/` or a `\`, a `"`, a `*`, a `<`, a `>`, a `?`, a `|` or a control character, which no Windows file name may hold, and a `${`, which OpenSSH reads in `IdentityFile` as an environment variable that nothing escapes. Every SSH and PEM key writer skips such a key with a warning, and the SSH config leaves out its hosts, so rename the item
- changed the minimum aisync the aifiles hook holds every device at from `2.2.0` to `3.0.0`, the first release that honours `AGE_PQC_REQUIRED`, which every device sets to `YES`: the next apply updates an older aisync on Linux/WSL and rebuilds it from source on Android, and aisync then refuses classic keys on every device, as age does
- changed the pipeline runtime `golang` from `1.26` to `1.27`
- changed what `AGENTS.md`, `.chezmoidata/age-keys.yaml` and `.chezmoiremove` say about the classic age keys' 1Password items: they were deleted from 1Password on 2026-12-21, so the Archive no longer keeps them
- named the 1Password items a device note lists after one shape, `<context>@<target>.<type>` with no spaces, as the SSH, GPG and PEM keys already were, and let a Docker registry item without a `registry name` field take the registry's host from a name of that shape; "Item names" in `AGENTS.md` gives each type's shape
- replaced every reference to the pull requests, issues and commits of the history before 2026-12-16, which is no longer public and whose pull request and issue numbers the new history reuses, with what each changed, when and why, and rewrote "History Before 2026-12-16" in `AGENTS.md`, to which the home guide now points, to say why the history restarted twice and how a clone made before 2026-12-16 03:05 UTC moves onto the new one
- reworded what `AGENTS.md` and `.chezmoiremove` say about the retired chezmoi key to its facts and their dates: the copies it opened left the public history on 2026-12-16, the classic `chezmoi.age` was archived in 1Password on 2026-12-17, and `chezmoi-pq.age` stays

### Fixed

- dated the history restart 2026-12-16 in `AGENTS.md` and in the home guide, which tell every agent never to push from a clone made before it, and dropped the `.gitleaksignore` entries for the first restart's root commit, whose two test strings the new root commit no longer holds
- fixed `chezmoi apply` on Windows deleting from `~/.aws/config` every profile no `aws:` item writes, such as those `aws login` and `aws configure sso` add, and the whole file once the device note listed no item: `~/.aws/config` now comes from a modify-template, `dot_aws/modify_config`, which marks each section an item writes with a comment line of its own, drops the marked sections and any unmarked one of a listed item's profile, keeps everything else as it is, appends the items' sections, and deletes the file only when nothing is left; a section the template wrote before this stays once its item leaves the note, so apply once before taking an item off it, and `~/.aws/credentials` stays the template's alone, since a key belongs in an item
- fixed `~/.zshenv` putting the newest installed Go first on `PATH` whatever gvm had selected, which in every shell started from one where gvm had chosen another version (a default older than the newest, a `gvm use`, a Go installed after the parent started) paired one version's `go` with the other's `GOROOT` and failed every build with `compile: version "go1.27.4" does not match go tool version "go1.27.5"`: the block now keeps the inherited selection and its pkgset (`gvm use system` and gvm's `GOPATH` list included), takes the newest only when nothing usable was inherited, never exports `GOROOT`, and unsets an inherited one that is not the root of the Go it puts first; interactive shells still end on gvm's default, and the comment that blamed an exported `GOROOT` for breaking toolchain switching was corrected, since Go sets `GOROOT` itself when it switches
- fixed a key whose title holds a `:` inside its name, such as `ssh:laptop@host:22`, which `.chezmoitemplates/lib-item-file-name.tmpl` keeps, since it drops only the title's leading `<type>:`: Windows read the path as a stream of another file, so the key went into a hidden stream and the file the SSH config names did not exist. Every SSH and PEM key writer, on Windows and on Android, now skips with a warning a key whose file name holds a `:`, a `/` or a `\`, which `.chezmoitemplates/lib-unsafe-file-name.tmpl` refuses, the Android PEM writer's own `/` check among them
- fixed every Windows script failing when chezmoi, run from a PowerShell 7 prompt, ran it with Windows PowerShell, as it does from a prompt of the Microsoft Store's build and always before `2.69.4`: Windows PowerShell inherited PowerShell 7's `PSModulePath` and could not find `Get-FileHash`, `Expand-Archive`, `Get-Acl` or `Get-AuthenticodeSignature`, which stopped the apply at the OpenSSH install. Each script that runs on every apply or when it changes now sets Windows PowerShell's own module path first
- fixed the Android PEM hosts, whose `IdentityFile` named key files nothing wrote on the phone: `run_after_android-013-create-ssh-pems.sh.tmpl` writes each `pem:` key the device note lists to the file the SSH config names, through `.chezmoitemplates/lib-pem-file-name.tmpl` as the Windows writer does, holding the key and one newline, 600 in a 700 `~/.ssh`, through a temporary file renamed into place and only when the file holds another key
- fixed the Android SSH key writer, `run_after_android-001-create-ssh-keys.sh.tmpl`, which rewrote every key on every apply, left a new private key readable by everyone until its `chmod 600`, put each file name, which comes from a title, in a double-quoted string, and ended each key at a line `EOF`: it now saves both halves as the PEM writer saves its keys, through `.chezmoitemplates/lib-key-writer.sh`, under `umask 077`, through a temporary file renamed into place only when the file holds another key, the private key 600 and the public key 644 in a 700 `~/.ssh`, each file name single-quoted, and skips with a warning a key missing either half or holding the line that ends its here-document
- fixed the dependency installer, the WSL setup and the known-hosts scan, the Windows `run_once_` scripts, still running without Windows PowerShell's own module path: from a PowerShell 7 prompt the installer only warned about each download that failed for want of it, such as RustDesk's or PowerPanel Business's, and was then recorded as done, so the package stayed missing for good. They set it first now too, and therefore run once more on every Windows device: the installer installs whatever is missing, and the WSL setup runs `wsl --update` and may ask again about moving WSL's disks
- fixed the fresh-machine guide naming aisync `1.7.0` as what Android's aifiles hook needs: the floor is `2.2.0` on both platforms, the first release that reads the post-quantum key aifiles is encrypted to
- fixed the SSH config naming key files nothing writes: `dot_ssh/config.tmpl` now takes each key's file from `.chezmoitemplates/lib-key-file.tmpl`, the decision every SSH and PEM key writer on Windows and Android reads, and leaves out, with an `[ssh-config] WARN`, the hosts of a key they all skip, one whose file name they refuse, that is empty or missing a field, or that holds the line ending the Android writers' here-documents. It also writes a `%` of a key's file name as `%%`, which OpenSSH would otherwise expand in `IdentityFile` as a token
- fixed the Windows known-hosts scan emptying `~\.ssh\known_hosts` each time it ran again, which dropped the key of every host but the git hosts it scans, for WSL's `ssh.exe` too, which reads the same file: it now creates the file only where it is missing and adds only the keys it lacks, warns about a key that changed with the `ssh-keygen -R` that removes it, and signs in with public-key authentication off, so a scan never asks 1Password for a signature
- fixed the Windows PEM keys no SSH host could use: the SSH config's `IdentityFile` added `.pem` to every item title while `run_after_windows-002-create-ssh-pems.ps1.tmpl` saved each key under its bare title, so a host whose item had a standard `<context>@<key name>.pem` title named `<title>.pem.pem`, and every other host a file nothing wrote. Both now take the file name from `.chezmoitemplates/lib-pem-file-name.tmpl`, the title with `.pem` added only when it does not already end in it, in any case
- fixed the Windows PEM keys OpenSSH could not load: `run_after_windows-002-create-ssh-pems.ps1.tmpl` kept the blank lines of the Markdown code block an item's notes hold the key in, so each file began with an empty line, and saved an empty key as well. It now trims them as Android's writer does and skips an empty key with a warning, and, like `run_after_windows-001-create-ssh-public-keys.ps1.tmpl` for the public keys, saves through `.chezmoitemplates/lib-key-writer.ps1` exactly the key and one LF newline, as UTF-8 without a BOM, through .NET, which Windows PowerShell 5.1 runs as pwsh does, and only when the file holds something else. Both writers now give PowerShell each key as base64, where they pasted it into a double-quoted string, in which a `$`, a backtick or a `"` of a key was read as code
- read the Compose project's images whole before the OmniRoute start script looks for the pinned image, since `grep -m1` reading a pipe could fail the pipeline under `pipefail` and drop the warning about a gateway that runs another image than the pin (shellcheck 0.12's SC2337)

### Removed

- **BREAKING CHANGE:** removed the GPG key import, the last path by which the dotfiles put a classic GPG key on a device: `run_after_linux-002-import-gpg-keys.sh.tmpl`, which imported the key each `gpg:` line of a device note names into the GPG keyring, is gone, and `~/.gitconfig` no longer gets the `gpg<alias>` alias that switched a repository to signing with it, since every device signs commits with an SSH key; `run_after_zz-warn-old-item-names.tmpl` now warns about each `gpg:` line, of either shape, on every apply, as a line to remove, and a key an earlier apply imported stays in the GPG keyring until it is deleted by hand

### Security

- **BREAKING CHANGE:** made `age` refuse every classic key on every device, so that nothing new is encrypted to a key a future quantum computer could break and no file encrypted to one opens unnoticed: `~/.zshenv` exports `AGE_PQC_REQUIRED=YES` on Linux, WSL and Android unless the shell inherited a value, the `omniroute-backup`, `secrets-backup` and `secrets-sync` systemd units set it themselves, since a unit reads no `~/.zshenv`, and the new `run_after_windows-007-require-post-quantum-age.ps1` sets the user's variable on Windows on every apply; age `1.4.0` then encrypts to no X25519 or SSH recipient and decrypts no file encrypted to one, where it only warned, and a file written to a classic key still opens on purpose, with `AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT` in front of the command; the age key tests run their post-quantum cases under `YES` and their classic ones under `ALLOW_INSECURE`, whatever the shell exports, and `make test ONLY=age-pqc-required` and `make test ONLY=age-pqc-required-windows` cover the new settings
- kept commands that carry a credential out of the shell history on Linux, WSL and Termux: Atuin's `history_filter` and a new `zshaddhistory` hook in `~/.zshrc` refuse, from one list in `.chezmoidata/shell-history.yaml`, a password, token or key known by where it sits -- an option such as `--password`, `-p` after a registry's `login`, an `Authorization` or another credential's header, an assignment such as `GITHUB_TOKEN=`, a password in a URL, curl's `-u user:password` and OpenSSL's `pass:` -- which Atuin's `secrets_filter`, still on, lets through, since it knows a token only by its format; a value given by reference (`$VAR`, `$(...)`, `<placeholder>`) or read from a file or stdin keeps the command. `HIST_IGNORE_SPACE` is now set after Oh My Zsh, which sets it too, so a command typed with a leading space stays out of `~/.zsh_history` whatever Oh My Zsh does, as Atuin keeps it out by itself, and `make test ONLY=shell-history` runs commands that must be refused and commands that must be kept through zsh, an interactive zsh's history file and the pinned Atuin, which CI now installs. Nothing either history already recorded is removed
- made 1Password's SSH agent on each Windows device offer only the SSH keys its device note lists, in the note's order, through the agent's own config, `%LOCALAPPDATA%\1Password\config\ssh\agent.toml`, which `AppData/Local/1Password/config/ssh/agent.toml.tmpl` renders from the note's `ssh:` lines by item ID: any host the SSH config does not pin was offered every key the agent held, 13 of them, keys no note lists and one from another account among them, and WSL, whose `ssh.exe` reaches the same agent, now gets the same list. A note that lists no key the agent can offer renders no file, which keeps the agent's default, and deleting the file brings that default back at once
- removed the GPG import, which in earlier versions handed each key's password to `gpg` as an argument, where any local user can read it in `/proc/<pid>/cmdline`, pasted the key and its password into double-quoted shell strings, where a `$`, a backtick or a `"` ran or broke the script, and wrote the key, readable by every user of the device, to a file of `~/.gpg` named after the item's title, which only a run that succeeded deleted: a `~/.gpg` still on a device may hold a key, and is shredded and deleted by hand
- restarted the history again from a single commit that holds the files of `main` unchanged, once they held no ciphertext, so that not even the post-quantum copies of the six age files that the first restart kept stay fetchable from the public repository: the 13 commits in between, with their pull requests, are no longer public either

## [3.0.0] - 2026-12-16

### Added

- added `make test ONLY=no-ciphertext`, which fails when a tracked path carries chezmoi's `encrypted_` attribute or age's `.age` suffix, when a tracked file starts with age's binary header or holds its armored form, or when `.chezmoidata/age-keys.yaml` names a recipient that is not post-quantum, and the rule it guards: every token lives in 1Password as fields, a config file's credentials as one item per registry, profile or account that each device's note lists for the file's template to iterate over, and a value only a shell needs as a `cred:` field, never as a whole file, with identifying values such as profile names and feed URLs kept in item fields and item titles only on device notes, and never through `chezmoi add --encrypt`
- added support for post-quantum age keys (`AGE-SECRET-KEY-PQ-1` identities, `age1pq1` recipients), which `age-keygen` makes by default since age `1.4.0`: the Linux key export, the aisync hook and `secrets-sync` took only classic X25519 keys, so `aifiles-sync`, `export-keys` and `secrets-sync` failed on any machine with age `1.4.0`; every test that makes age keys now runs with both kinds, and CI installs age `1.4.0` from its release instead of the `1.1.1` that Ubuntu 24.04 ships, which makes no post-quantum keys
- added the keys a rotation replaced to `omniroute-restore` and `secrets-restore`, which now try every `<key>.old-*` beside the backup key, so an archive written before a rotation still restores, and name the replaced item in 1Password when no key here opens it

### Changed

- **BREAKING CHANGE:** changed `~/.npmrc` on Linux and `~/.aws/credentials`, `~/.aws/config` and `~/.azure/service_principal_entries.json` on Windows to come from the `npm:`, `aws:` and `azure-sp:` items the device's 1Password note lists, read through the new `.chezmoitemplates/lib-device-items.tmpl`, so a device gets them only when its note lists the items: on its next apply a device that lists none loses the AWS and Azure files, which chezmoi removes once their templates render empty, and its `~/.npmrc` falls back to registry.npmjs.org alone; an npm item without a scope replaces npmjs, one with a username logs in with a password, the AWS profile named `default` is written as `[default]`, an incomplete item is skipped with a warning, and `~/.npmrc` is now private (`0600`)

### Fixed

- fixed `secrets-sync` never republishing a device's snapshots after a key rotation when its folders had not changed: every device then skipped them as encrypted to another key and failed every run until the folder changed; the publish digest now takes in the key, so the first run after a rotation rewrites them
- fixed a remote in a workspace that names a provider's own SSH host, such as `git@ssh.dev.azure.com:` instead of one of the SSH config's `<host>-<alias>` hosts, offering every SSH key in 1Password: on WSL and Android it now connects through the workspace identity's key, through the `url.<base>.insteadOf` rewrites of `~/.config/git/remotes/<alias>`, which `~/.gitconfig` includes deepest workspace first because git takes the first of two equally long matches
- fixed the `[oh-my-zsh] The symfony6 plugin is deprecated. Use symfony instead.` warning that every new zsh printed once Oh My Zsh merged `symfony2` and `symfony6` into `symfony` (ohmyzsh/ohmyzsh#14333): `dot_zshrc.tmpl` now loads `symfony` instead of `symfony6`, which by then only printed the warning and loaded `symfony`, so the `sf*` aliases and the console completion are unchanged; on an Oh My Zsh from before that change `symfony` is still the Symfony 1 plugin, and `omz update` brings the console completion back
- fixed the PEM hosts in the SSH config that Windows and Android render, which a `-}}` before each host's block glued onto the line before it: the first onto the `###### PEM` header, a comment, so OpenSSH never saw that host and read its lines as part of the host above it, and each later one onto the previous host's `IdentitiesOnly yes`, an option OpenSSH refuses, and with it the whole file, so a device note with more than one `pem:` entry failed every SSH connection; `make test ONLY=ssh-config` renders two PEM hosts and checks what OpenSSH reads for each
- fixed the SSH config that Windows and Android render for an SSH key or PEM item whose 1Password title holds a space: OpenSSH split the unquoted `IdentityFile` path at the space and refused the whole file, and every host in it; each `IdentityFile` path is now in double quotes, which OpenSSH strips before it reads the path
- stopped the links to pull requests and issues of the earlier history from pointing into this repository, whose new numbering would one day give their numbers to unrelated ones, and replaced the `.gitleaksignore` entries, which named commits the new history does not hold, with fingerprints for the two export-key test strings that the GitLab-customised ruleset of `make sast` matches in the root commit of 2026-12-15

### Removed

- removed `~/.azure/azureProfile.json`, which the Azure CLI rewrites itself, and `~/.npmrc.2` from the files chezmoi manages: the machines keep their copies, and a new Windows machine logs the Azure CLI in once with `az login` (see `.docs/fresh-machine-setup.md`)
- removed the chezmoi age key and everything that served it: the `encryption` and `age` settings of `.chezmoi.yaml.tmpl`, its entry in `.chezmoidata/age-keys.yaml`, `~/.age_recipients`, the Windows key export, the chezmoi key of the Linux one, and the check both ran that the `age` on `PATH` could use it; `.chezmoiremove` deletes `~/.ssh/chezmoi` and `~/.age_recipients` from every machine, the Linux export now only warns when a key cannot be fetched, and a config rendered before keeps an `encryption: age` that nothing uses until its next `chezmoi init`

### Security

- made every SSH connection to GitHub, GitLab and Bitbucket exchange its keys post-quantum on Windows and WSL, or fail rather than fall back to a classical exchange: Windows' own OpenSSH (`9.5p2`, in `System32\OpenSSH`) has no post-quantum key exchange and agreed on `curve25519-sha256` with GitHub, so `run_onchange_before_windows-005-install-openssh.ps1.tmpl` installs Win32-OpenSSH `10.4.0.0p1-Preview` for the user in `%LOCALAPPDATA%\Programs\OpenSSH` from its portable ZIP (not the MSI, which starts the `ssh-agent` service on 1Password's pipe, adds `sshd` with a firewall rule and changes the machine's `PATH`), checked against the pinned SHA-256 of the ZIP and of its `ssh.exe` and for Microsoft's Authenticode signature, leaves an install whose `ssh.exe` has the pinned digest alone, replaces any other whole, and stops the apply on any failure; Git on Windows runs it through `core.sshCommand`, PowerShell 7's profile puts it first on `PATH`, and `run_before_linux-006-link-openssh.sh.tmpl` links `~/.local/bin/ssh.exe` and `ssh-add.exe` to it on WSL; the SSH config's GitHub, gist, GitLab and Bitbucket hosts carry `KexAlgorithms -*curve25519*,ecdh-*,diffie-hellman-*`, a removal list that leaves only `mlkem768x25519-sha256` and `sntrup761x25519-sha512` and that Windows' `9.5` still parses, while Azure DevOps, which offers only classical exchanges, and the PEM hosts keep the defaults; WSL's home guide now makes SSH the default way to push, since HTTPS to github.com negotiates classical X25519, with HTTPS through gh's credential helper as the fallback when the 1Password agent does not answer
- moved aifiles to the post-quantum `aisync-pq.age` key, which `aisync key rekey` re-encrypted it to, and raised the aisync the sync hook requires to `2.2.0` on Linux and Android, the first release that reads post-quantum keys
- removed every age ciphertext from the public repository, so that no key or algorithm a future attack breaks can open a secret kept there: `~/.npmrc`, `~/.aws/credentials`, `~/.aws/config` and `~/.azure/service_principal_entries.json` are now rendered from 1Password items, one per npm registry, AWS profile or Azure service principal, which a device's note lists as `npm:`, `aws:` and `azure-sp:` lines, as it lists Docker registries as `docker:` lines, and on the devices whose notes list them they render byte for byte the files they replace, the profile names and the registry URLs included, so that the repository names no employer; the encrypted copies that the first restart's root commit still held left the public history with the second restart, on 2026-12-16, and every credential they held is to be rotated
- restarted the history from a single commit that holds the files of the previous `main` unchanged, so that no copy encrypted to the classic age keys or to the SSH key before them stays fetchable from the public repository: the earlier history, with its pull requests, issues, releases and tags, is no longer public, and the home guide now tells every agent never to push to `rios0rios0/dotfiles` from a clone made before the restart
- rotated the OmniRoute and home-secrets backup keys to post-quantum keys (ML-KEM-768 + X25519, the `omniroute-backup-pq.age` and `secrets-backup-pq.age` items in 1Password); each machine fetches the new keys on its next apply, and the backup keys they replace are kept beside them as `<key>.old-<UTC time>`

## [2.2.1] - 2026-12-09

### Changed

- changed `install_autobump` on Linux and WSL to run `autobump self-update --force` on every run, as `install_aisync` does, so a machine no longer keeps the release it first installed and misses upstream fixes; a failed self-update only warns
- refreshed `AGENTS.md`, `.github/copilot-instructions.md` and the `code-review` skill: Windows's Docker is Docker Desktop, the Copilot 1Password example takes its account from `lib-onepassword.tmpl`, and the skill names `make test ONLY=<name>` and the `Makefile`'s own `lint`, `test` and `sast` targets
- updated the shared ignore rules of `rios0rios0/pipelines` in `.gitignore`

## [2.2.0] - 2026-12-02

### Added

- added TFLint to the Linux/WSL dependency installer, so `make lint` in the Terraform repositories finds it on a fresh machine instead of failing: `install_tflint` downloads the release zip pinned to `v0.66.0`, the version and digests the pipelines repository installs on CI, into `~/.local/bin/tflint`, checked against a SHA-256 per architecture, and runs its version checks with `TFLINT_DISABLE_VERSION_CHECK=1`, because `tflint --version` otherwise asks GitHub for the latest release; `make test ONLY=tflint` covers the install, and the README, the Copilot instructions and the fresh-machine runbook list the tool

### Changed

- documented the sturdier fix for Android's phantom process killer: the home guide, `AGENTS.md` and the README now give `adb shell settings put global settings_enable_monitor_phantom_procs false`, which outlives turning Developer Options off where the "Disable child process restrictions" toggle does not, with how Termux pairs its own `adb`, the log lines that confirm a phantom kill and that the oldest processes (the session's shell) go first; agents on Termux now keep fan-outs small only until the killer is known to be off
- raised Claude Code's concurrent subagent limit on Linux from its default of 20 to 32: `dot_claude/modify_settings.json` now merges `env.CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` into `~/.claude/settings.json` key by key, keeping any variable of your own, so that a session leading many parallel agents is not refused its next one; Android does not get it, since every agent there counts against the phantom-process budget

### Fixed

- fixed `grep` and `find` exiting 127 inside Claude Code's tool calls on Termux: behind a server-side flag, 2.1.332's shell snapshot runs `process.execPath`, the musl binary itself, instead of `$CLAUDE_CODE_EXECPATH`, so the `claude-exec-shim` repoint no longer reached them; the new `run_after_android-012-patch-musl-loader.sh` makes the musl loader ignore `LD_PRELOAD` by turning its one `LD_PRELOAD` string into `LD_PRELOA=`, which holds however the binary is started and lets the programs it runs keep termux-exec
- fixed `make test` on Termux, where 10 tests failed that CI passed: the tests that run a script with a sandboxed `PATH` now put the system's directories behind their stubs through `.github/ci/scripts/lib-system-path.sh`, which adds the running bash's directory (Termux's `$PREFIX/bin`) ahead of `/usr/bin:/bin`, since Android has no `/usr` and its `/bin` holds no bash, git, jq or zsh; `claude-lsp`'s stubs name that bash in their shebang, because its cases run under `env -i`, which drops the termux-exec preload `#!/bin/bash` needs there; `install-nvm` points `install_nvm`'s Termux check at a directory that never exists, `local-llm` stubs `uname -m`, as the pinned Ollama release is x86_64's, `modify-scripts` writes its UTF-16 sample with `printf` instead of `iconv`, and `secrets-restore` plants a file of its own instead of `/etc/hostname`; `ocode` now reports a failed run instead of exiting silently
- fixed `npm_global` tombstones reaching only the active npm's tree: `remove_npm_global` now also removes the package from the tree of every Node.js NVM installed, with that Node's own `node` and npm, and checks that it is gone, so an older Node kept for the projects that pin it no longer keeps what the repository retired (Node `v24` on alien-a51 still held the `pyright` and `typescript-language-server` copies that the language-server move left behind, out of reach of tombstones that only saw `v26`)
- fixed a new Node.js LTS silently starting without the global npm packages of the version before it, as Node `v26` did on alien-a51, which received none of `v24`'s: `install_nvm` now carries them over itself with `carry_npm_globals`, one `npm install -g --ignore-scripts` per package at the version it had, in place of nvm's `--reinstall-packages-from`, which put them all into one install with their scripts so that a single failure carried none, and whose failure nothing reported; it names every package that does not come across with the command that installs it, and a switch that goes wrong (a package that does not come across, or an LTS that does not install) fails the run once, through `verify`, with a marker in `$NVM_DIR` so that the next run retries it, while a retry that goes wrong too only warns, so that a package which can never install does not re-run the 45-120 minute installer on every apply; it never carries `npm`, `corepack`, linked packages or a package whose command is already in `~/.local/bin`, which a copy in NVM's bin would shadow, and once it is done it names the old version with the `nvm uninstall` that removes it
- fixed Claude Code reporting `pyright-langserver` (and, for TypeScript files, `typescript-language-server`) not found after NVM's default Node changes: `run_onchange_after_linux-012-setup-claude-lsp.sh` now installs `pyright` and `typescript-language-server`, with `typescript` `6.0.3`, into `~/.local/share/claude-lsp` and links the two servers from `~/.local/bin`, where `gopls` already lives, instead of into NVM's per-version tree, where the switch from Node `v24` to `v26` left them behind; the Linux removal script drops the copies an earlier apply left in the current Node's tree, which `.zshenv` would put ahead of the links, and `make test ONLY=claude-lsp` covers the prefix, the links, a repointed link and a new NVM default
- fixed the `[oh-my-zsh] The laravel5 plugin is deprecated. Use laravel instead.` warning that every new zsh printed once Oh My Zsh folded its versioned Laravel plugins into `laravel` (ohmyzsh/ohmyzsh#14282): `dot_zshrc.tmpl` now loads `laravel` instead of `laravel5`; the only loss is the four legacy aliases `laravel5` kept: `artisan` and `pacac` replace `la5` and `la5cache`, and `la5routes` and `la5vendor` have no successor, so run `php artisan route:list` and `php artisan vendor:publish`
- fixed Windows Terminal's PowerShell profile failing to open with error `0x80070002` ("The system cannot find the file specified") when PowerShell 7's folder is on neither `PATH`: the profile starts `pwsh.exe` by name, so `run_after_windows-004-add-powershell-to-path.ps1` now adds the folder PowerShell's installer recorded, or `%ProgramFiles%\PowerShell\7`, to the end of the user's `PATH` on every apply where no folder on the machine's or the user's `PATH` holds `pwsh.exe`, without elevation, keeping the other entries, their unexpanded variables and the value's kind, and tells Explorer about the change; `make test ONLY=powershell-path-windows` covers it
- kept Termux from hanging on exit over Go module sources copied out of the cache: on Android `dot_zshenv.tmpl` now exports `GOFLAGS=-modcacherw`, so the entries Go writes to the module cache, and any copy of them, stay deletable when Termux clears `$TMPDIR` on its UI thread; 1,684 read-only module directories left in a Claude Code scratchpad, which neither the `GOMODCACHE` pin nor the `*/pkg/mod` sweep reaches, had made every exit an ANR

## [2.1.1] - 2026-11-18

### Fixed

- fixed the default kubectl context of a new shell moving on its own: the kubeconfig loader merged `~/.kube/config-files` in the order `find` returned, which changes whenever a tool rewrites a file; it now lists `~/.kube/config` first and the other files sorted by name

## [2.1.0] - 2026-11-16

### Added

- added Armoury Crate to every Windows device, last in the installer: `Install-ArmouryCrate` skips a machine that has the `B9ECED6F.ArmouryCrate` package and otherwise runs `Asus.ArmouryCrate` with `--override "-silent"`, because `winget list` never finds what the tool installs and the tool reads the `/SILENT` of the winget manifest as a request for its interactive installer, which is why it stayed commented out as never found and always asking to install; `make test ONLY=install-dependencies-windows` covers it and `AGENTS.md` records why
- added PowerPanel Business (Local) `4.12.4` on the device `.chezmoidata/ups.yaml` names, `alien-a51`, for its CyberPower `OL1500RTXL2U` UPS: CyberPower recommends Business for the OL series and winget only carries its Management module, so `Install-PowerPanelBusiness` downloads the pinned installer, checks its SHA-256 and its `Cyber Power Systems, Inc.` signature, installs it silently and goes by `PowerPanel Business Service`; `CyberPowerSystems.PowerPanel.Personal` left the commented-out list, the Windows installer became `run_once_before_windows-001-install-dependencies.ps1.tmpl`, and the first login at `http://localhost:3052/local` replaces the default password
- added the DigitalOcean CLI (`doctl`) to the Linux/WSL dependency installer: `install_doctl` downloads the release pinned to `v2.3.0` into `~/.local/bin/doctl`, checked against a SHA-256 per architecture, and bounds each `doctl version` check with `timeout`, because that command also asks GitHub for the latest release through an HTTP client with no timeout; Oh My Zsh's `doctl` plugin writes its zsh completion, `make test ONLY=doctl` covers the install, and the README, the Copilot instructions and the fresh-machine runbook list the tool and its login

### Fixed

- fixed commits in a work repository using the default (personal) Git identity and signing key: a workspace on the device note (`ws:<alias>`) named after the `ssh alias` of an SSH key now commits and signs as the identity of that key, through an `includeIf "gitdir:..."` in `~/.gitconfig` and a `~/.config/git/identities/<alias>` file that the new `run_after_linux-003` and `run_after_android-002` scripts write from 1Password, so no work name, email or path is written in this public repository; repositories outside every workspace keep the first SSH key as before, Windows gets no includes because its projects live in WSL, `make test ONLY=git-identities` covers it with real commits, and the README, `AGENTS.md` and the Copilot instructions describe it

### Removed

- removed Grammarly (`Grammarly.Grammarly`) from the Windows dependency installer and tombstoned it, so the next apply uninstalls it with winget where it is installed

## [2.0.0] - 2026-11-04

### Added

- added "Recover from an old Docker Desktop disk" to `.docs/omniroute-local.md`: with no archive left, the OmniRoute database comes out of the old installation's `docker_data.vhdx` through a copy, `qemu-img` (the journal replayed, a sparse raw image), `debugfs` in read-only mode and `VACUUM INTO`, packed as an archive `omniroute-restore` checks before it restores, as was done on `alien-a51` on 2026-10-28
- added `modify_dot_wslconfig`, which keeps the WSL settings `.chezmoidata/wsl.yaml` names in Windows' `%UserProfile%\.wslconfig`: gradual memory reclaim, sparse VHDs for new distributions, and `instanceIdleTimeout=-1` ("Keep WSL running"), so a WSL machine's Ollama goes on serving the tailnet share after its last WSL terminal closes; it is a modify-template that sets a managed key whose value differs, adds a missing one, keeps every other line and the file's own line endings, compares keys and values case-insensitively as WSL does, and passes a file with nothing to change through byte for byte; `make test-modify-scripts` covers it
- added `omniroute-restore`, which brings the OmniRoute stack back from the newest archive of this device or of another one (`--device`), on a fresh machine too: it refuses an archive member `omniroute-backup` never writes, a database that fails its integrity check or is newer than the pinned image, and a key that does not decrypt a stored credential (checked with OmniRoute's own two derivations in a throwaway container, the key passed in its environment), takes `.env` from the checkout, then the archive, then the copy in 1Password, never from new values, snapshots and stops a running stack first, writes the database into the volume as the container's user, never runs `docker compose down -v`, and stages the `.env` it writes under a name git ignores (`.env.restore.*`), so an interrupted restore never leaves the secrets committable in the checkout
- added `run_after_windows-006-setup-powershell-profile.ps1`, which makes PowerShell 7 start with Oh My Posh and the `~/.oh-my-posh.json` theme that chezmoi deployed but nothing ever loaded: it keeps a marked block running `oh-my-posh init pwsh` in the all-hosts profile under the Documents folder Windows reports (OneDrive's, when it moved it), leaves the rest of the profile alone, and says whether the block was already set up, updated or added; Windows PowerShell 5.1 is left out, since its default execution policy runs no profile; `make test-powershell-profile-windows` covers it
- added `secrets-backup` and `secrets-restore` (WSL only): age-encrypted daily backups of `~/.john`, `~/.sqlmap` and `~/.kube` (`config` and `config-files`) -- the folders that stopped syncing through chezmoi when the folder watcher was removed -- kept in `~/.local/share/secrets-backups` and copied to the personal OneDrive per device, exactly as the OmniRoute backups are. They use a dedicated `secrets-backup.age` key, carry only the configured sources, and the restore refuses a planted archive (an absolute path, a `..` component, or anything outside the sources) and never overwrites an existing folder without `--force`; a systemd user timer runs the backup daily at 03:45. See `.docs/secrets-backup.md`.
- added `secrets-sync`, which keeps `~/.kube/config-files`, `~/.john/john.pot` and `~/.sqlmap/output` the same on every WSL device through the personal OneDrive, without a server: each device publishes one age-encrypted, HMAC-authenticated snapshot per tool to `Backup\sync\<tool>\<device>.tar.age` and merges the other devices' snapshots on read, so the newest change wins, a delete on one device reaches the others, and a losing change is kept in `~/.local/state/secrets-sync/conflicts`; each kubeconfig keeps its `current-context` on its own device, a vanished folder or a mass delete stops until `--allow-deletes`, and a systemd user timer runs it hourly
- added `~/AGENTS.md`, one agent guide in every home folder, rendered for WSL, bare-metal Linux, Termux or Windows from `.chezmoitemplates/home-agents.md` and read by OpenCode and Claude Code alike, which chezmoi now sets to read `AGENTS.md` beside `CLAUDE.md` (Project instructions `claude-md-and-agents-md`): the interactive `cp`/`rm`/`mv` guards, `ls` being `eza`, zsh's global aliases, quoting through each layer and how zsh differs from Bash, the git rules, the agent tools, Termux's paths and limits, and PowerShell's aliases, error handling and encodings
- added a question to the Windows configure step (`run_once_before_windows-002-configure-dependencies.ps1`): when `kali-linux` or Docker Desktop's disks are on the system drive and another internal NTFS or ReFS drive has room (never a USB one, which reports itself as fixed too), it offers to move them to `<drive>:\wsl` and does so on a yes. Kali moves with `wsl --manage kali-linux --move` and is made the default again; Docker Desktop's data disk (`docker_data.vhdx`, every image, container and volume, which no `wsl` command can move, since it is no distribution) is copied, `CustomWslDistroDir` is pointed at the copy, and only then is the original deleted, with its 100 MB `docker-desktop` distribution moved into `main\` beside it; Docker Desktop is stopped and WSL shut down meanwhile, and a Docker Desktop that never started only gets the location, so that its first start creates its disks there. A target folder that already holds a disk is never written over, nothing is asked without a terminal, and no step fails the apply
- added Docker Desktop's settings to the Windows apply: `AppData/Roaming/Docker/modify_settings-store.json` merges `.chezmoidata/docker-desktop.yaml` into `%APPDATA%\Docker\settings-store.json`, turning on the WSL integration for `kali-linux` and the start at sign-in, so `docker` works in WSL and the Atuin sync server and the OmniRoute stack come back after a reboot; every other key and distribution stays, a matching file passes through untouched, and Docker Desktop reads the change at its next start
- added shell history sync with Atuin on Linux and Termux: every zsh records its commands with `atuin` `18.24.2` (the release tarball, pinned and SHA-256 checked, on Linux; Termux's `atuin` package), which syncs them end-to-end encrypted through one self-hosted server, a Docker container on `alien-a51` defined in `local-services/atuin/compose.yaml` and pinned by digest, that `tailscale-up` shares on the tailnet; `.chezmoidata/atuin.yaml` names the server, which every other device reaches by its MagicDNS name, the client never contacts `api.atuin.sh`, Atuin starts after Oh My Zsh so that its Ctrl-R and up-arrow bindings win, Termux records its device name rather than `localhost`, and `.docs/atuin-sync.md` covers the server, the account and the one-time import of the old history, covered by `make test-atuin`; moving the server to an always-on machine waits for one to exist
- added Termux's aisync hook building aisync from source when it is missing or older than the `1.7.0` aifiles needs, as the Android installer's `install_aisync` does: it clones or fast-forwards `~/Development/github.com/rios0rios0/aisync` over HTTPS and runs `make install` into `~/.local/bin`, leaving a checkout with local work alone and warning, with the command to run by hand, only when the build fails, where it used to stop at that command every time
- added the Atuin login and the one-time zsh-histdb import to every apply on Linux and Termux: a device with no Atuin session logs in with the account in the 1Password item `Atuin` (fields `password` and `key`, named in `.chezmoidata/atuin.yaml`), the password handed to `atuin login` in its environment and the key on its stdin, read through `op` at run time on Linux and rendered from chezmoi's own 1Password session on Termux, only when the render finds no session; once logged in, the apply imports the commands recorded under the device's own hosts from a private copy of `~/.histdb/zsh-history.db` (the desktop's two names, and Termux's `localhost` under the device's name), once, then syncs them with an `ATUIN_SESSION` of its own, retrying on every apply until a sync succeeds (two markers in `~/.atuin/data/`); every failure is a warning the next apply retries, registration stays by hand on the server's device, and the client's config now names the key where Atuin `18.24.2` keeps it, `~/.atuin/data/key`
- added the OmniRoute backup key to the keys `chezmoi apply` fetches on WSL: `run_before_linux-005-export-private-key.sh.tmpl` writes `op://Private/omniroute-backup.age/private key` to `~/.ssh/omniroute-backup-key` whenever that file is missing or holds another key, only warning when it cannot, so a first apply no longer leaves the daily backup failing until the key is copied by hand; the Linux export also runs before every apply now, signs in only when a key differs, and no longer deletes `~/.ssh`, which held the SSH agent bridge's socket
- fetched the aisync age key from 1Password into `~/.config/aisync/key.txt` before every apply that finds none, never replacing a different key there, and recognised age keys written without the comment `age-keygen` adds
- installed AutoBump with the other CLIs, which no machine got from the installers: on Linux/WSL `install_autobump` runs its upstream `install.sh` through `run_remote_installer`, which puts the latest release binary in `~/.local/bin`, and on Android it is built from source with Termux's `golang`, like `aisync`, so that its go-git pushes and GitHub API calls resolve names through bionic
- installed chlog on Linux/WSL and Android with the owner's other CLIs, so `chlog new` and `chlog check` work on every machine: `install_chlog` in `lib-install-deps.sh` runs `go install` on upstream's `github.com/luizjhonata/chlog` at the pinned `v0.4.1` into `~/.local/bin`, verified by the Go checksum database and stamped with the version upstream's release builds carry, so a later run skips the pinned build and replaces an older one; the `rios0rios0/chlog` fork only adds a `.gitignore` change and cannot be installed under its own name; both installers verify the call, and `make test-chlog` covers it against a stubbed `go`
- kept the OmniRoute stack running across applies on WSL, without ever creating its database: a new run_after script (linux-015) starts a stack whose data volume exists, with `--no-recreate`, failing the apply if it does not become healthy; leaves a running or stopped container alone and warns when it runs another image than the pin; names the newest archive to restore when there is no volume; and says when Docker Desktop does not start at sign-in, which leaves the gateway down after every reboot
- made every OmniRoute archive restore the gateway by itself and copied it off the machine: `omniroute-backup` now packs `compose.env` (the secrets `.env` gives the gateway, cut to an allowlist; its `STORAGE_ENCRYPTION_KEY` is the only key that decrypts the stored provider credentials), a `manifest` (device, image, schema, provider and API key counts) and the CA bundle `OMNIROUTE_CA_BUNDLE` names beside the database and `server.env`, and copies each archive to a per-device folder in the personal OneDrive (`%OneDriveConsumer%`, never `%OneDrive%`, which on a machine also signed in to a work account names that one), where the newest 14 stay plus the newest of each of the last 12 months; an empty gateway rotates nothing out and is never mirrored, and a mirror that cannot be written fails the unit after the archive is kept
- pulled the private aifiles repository into `~/.claude` and `~/.config/opencode` through aisync after every apply on Linux/WSL and Android, so a fresh machine gets its instructions, rules, skills and memories with no manual step; the pull never prompts, never pushes and never fails the apply, a device's first sync lets aifiles' copy win after backing up every local file it may replace to `$TMPDIR`, and the phone keeps its own `settings.json`, `CLAUDE.md` and `AGENTS.md`
- shared the `ocode` web UI with the tailnet from `tailscale-up`, with the port and the switch declared once in `.chezmoidata/opencode.yaml` and read through `lib-opencode.tmpl`: the forward is a plain-TCP `tailscale serve` entry to the service's loopback socket -- `localhost` on WSL, which Windows' client reaches through WSL's relay, and `127.0.0.1` on bare metal -- so nothing on the Wi-Fi network reaches it and `ocode service set hostname 0.0.0.0` is not needed; a phone pairs with `ocode pair --url http://<machine>.<tailnet>.ts.net:<webPort>`, so the one-time link and its QR code name an address it can dial, and `ocode service unset password` signs every paired device out; `webPort` is the port the fork derives from the channel the build stamps, which `make test-tailscale` recomputes from the build script, failing when a renamed channel leaves `webPort` behind
- the ocode fork builder now clones `rios0rios0/opencode` onto `reworked` under `~/Development/github.com/rios0rios0/opencode` when the checkout is missing and switches an existing checkout off another branch, so a fresh machine gets `ocode` and an editable checkout from one `chezmoi apply`, while a failed clone, a non-checkout directory and a checkout without the branch warn and skip instead of failing the apply

### Changed

- **BREAKING CHANGE:** changed `yq` on Linux/WSL from Kali's apt package, kislyuk's Python wrapper around jq, to mikefarah's yq, the one `make lint-syntax` and CI call as `yq eval`, which the apt one rejects, so every YAML file failed the lint locally whatever its content: `install_yq` downloads the release pinned to `v4.54.1` into `~/.local/bin/yq`, checked against a SHA-256 per architecture, `yq` left the apt list, and the next apply removes the apt package (its `xq` and `tomlq` with it) where passwordless sudo allows; `make test-yq` covers the install
- **BREAKING CHANGE:** changed the chezmoi encryption key from the SSH key that signs commits to an age key of its own, the `chezmoi.age` item in 1Password's `Private` vault: every `encrypted_*.age` file is re-encrypted to it (each checked to decrypt to the same SHA-256), `.chezmoidata/age-keys.yaml` names it and its public key, `~/.age_recipients` is rendered from there instead of from 1Password, and the export scripts replace a `~/.ssh/chezmoi` holding the old key on the next apply; the old key still decrypts only the older versions in the repository's history
- changed `install_aisync` on Linux/WSL to run `aisync self-update --force` after the install, as `install_terra` does with terra, so every run of the dependency installer moves aisync to its latest release instead of leaving a machine on the one it first got; the call finds a first install in `~/.local/bin` before any shell put it on PATH, a failed self-update only warns, and `make test-aisync-install` covers it. Android still builds aisync from source, where releases carry no binary to update to
- changed a `~/.config/aisync/key.txt` holding another key than aifiles' from stopping every sync until it was moved by hand to being renamed to `key.txt.old-<UTC time>`, kept whole, and replaced with aifiles' key once 1Password returns it: by the key export on Linux, and by the hook on Termux, whose render now reads 1Password for such a key too
- changed Claude Code on Linux from the `@anthropic-ai/claude-code` npm package to Anthropic's native build, installed from `claude.ai/install.sh` behind `~/.local/bin/claude` and updating itself, and tombstoned the npm package: `npm` `12` blocks the postinstall that copies the native binary over the package's placeholder, which left `claude` a stub that exits 1 and made Claude Code's own updates fail; the installer verifies the native build, so a failed install stops the apply before the npm package is removed, covered by `make test-claude-install`
- changed every `[atuin] WARN:` line to carry the causes Atuin's report lists under `Caused by:`, joined after its error on one line as eyre's one-line form joins them: a login that cannot reach the server now ends in `dns error: failed to lookup address information: …` or `tcp connect error: Connection refused …`, where it said only `error sending request for url (http://alien-a51:8888/login)` when the phone's Tailscale was off
- changed the `Makefile` to one target per task: `make lint` runs every linter from one script (`.github/ci/scripts/lint.sh`, one function per linter, replacing the four `lint-*.sh` scripts) and `make test` every test from one runner (`.github/ci/scripts/test.sh`, which finds each `test-<name>.sh` and `test-<name>.ps1`), with `ONLY=` to run some of them (`make test ONLY="yq chlog"`), instead of 46 per-linter and per-test targets. Both keep going after a failure and fail at the end, and on CI a missing `pwsh` fails instead of skipping. A new test is a new script and nothing else
- changed the `ocode` fork build's version stamp from `2.0.<build time>`, which read lower than the upstream release the fork is built on once `reworked` moved onto `v2.1.4`, to `<release>-reworked.<build time>` (e.g. `2.1.4-reworked.2610241230`): `<release>` is the checkout's `packages/cli/package.json` `version`, so the stamp follows every upstream release the fork is rebased onto, the suffix is the fork's branch, and the build time stays because a launch replaces the background service only when the versions differ; a CLI package that names no release version stamps `2.0.0` with a warning
- changed the icon of the Kali profile in Windows Terminal to a red dragon on a black disc, a 1024x1024 PNG kept under the same name, `kali-dragon-icon.png`, so `settings.json` needs no change
- changed the validation workflow to run as linear stages -- code-check, security, tests and delivery -- each starting only once the one before it has passed, instead of 47 jobs that all started at once (19 of them running together on a pull request): the five lint jobs run as one job, `code-check > style:lint`, the 41 test jobs as one, `tests > test:all`, and the separate `checks` and `release` workflows now run in the same pipeline as its first and last stage
- changed the Windows font installer and both age key exports to say what they found on every apply: `[fonts]` names each family as already installed or being installed, with the number of files it installed, and `[export-key]` reports each key already in place, so an apply that changed nothing still shows that the checks ran
- corrected the AI Rules Sync note in `CLAUDE.md`: aifiles now syncs only Claude Code and OpenCode (it dropped Cursor, Codex and Copilot on 2026-10-28), so the `.cursor` entry in `.chezmoiremove` is the retired Cursor CLI's tombstone rather than a path aisync writes
- moved the agent instructions from `CLAUDE.md` to `AGENTS.md`, keeping a `CLAUDE.md` that imports it
- refreshed `AGENTS.md`, `.github/copilot-instructions.md`, the code-review skill, `README.md` and `CONTRIBUTING.md` to point at `AGENTS.md`, list the home-secrets backup key and its systemd installer, install the Azure CLI through pipx, and drop rules for Python code the repository does not have
- replaced Adobe Acrobat Reader with SumatraPDF and CCleaner with BleachBit in the Windows dependency installer, both open source (GPL-3.0), and tombstoned `Adobe.Acrobat.Reader.64-bit` and `Piriform.CCleaner`, so the next apply uninstalls them where they are installed; SumatraPDF fills no PDF forms, which Edge's built-in viewer does
- resolved every finding SonarCloud reported on the repository: conditionals use `[[ ]]`, functions copy their positional parameters into named locals, repeated literals became constants, every `case` has a default branch, local variables are lowercase, the Windows test suites print their results through a `Show-` function, the template checker's `main` was split into functions, and the Atuin test's assertions on the plain-HTTP sync addresses carry `NOSONAR` beside the reason they need no TLS; an apply behaves as before, except that the font installers on Linux and Android run once more, because `lib-install-fonts.sh` changed, and download the fonts again
- upgraded `npm` to its latest release with `nvm install-latest-npm` after every Node.js LTS install, and on an LTS that was already installed, so `npm install -g` no longer opens with `New major version of npm available!` (Node.js `24.22.1` ships `npm` `11.19.1`); `npm` `12` blocks the install scripts of global packages, which no CLI installed here needs, covered by `make test-install-nvm`
- upgraded `pip` in the `pyenv` Python to its latest release on every pass of the Linux dependency installer, so `pip install` no longer ends with `A new release of pip is available` (Python `3.13.2` ships `pip` `24.3.1`); `pipx` keeps its own `pip` for the virtualenvs it manages

### Fixed

- corrected the OmniRoute guide: `API_KEY_SECRET` signs the check digits of the `sk-` keys the dashboard creates rather than encrypting provider keys, `STORAGE_ENCRYPTION_KEY` encrypts the stored provider credentials rather than the whole database, the backups now cover a lost machine as the guide claimed, and the manual restore steps, which failed on a fresh machine (no container to stop, a volume created outside Compose, a world-readable plaintext database in `/tmp`, no word on `.env`), gave way to `omniroute-restore`
- fixed `chezmoi add --encrypt` stopping with `age: error: missing recipients`, since the config named an identity but no recipient: `.chezmoi.yaml.tmpl` sets `age.recipientsFile` to `~/.age_recipients`, which reaches a machine with its next `chezmoi init`
- fixed `chezmoi init --apply` on Windows dying at `.aws/config` with `age: error: reading ".../.ssh/chezmoi": ... cannot find the file`: the key export called `op read` without `--account my`, which fails with two accounts in the 1Password CLI, and as a `run_once_` PowerShell script it was recorded as done anyway, because a native command's failure does not fail the script; it is now `run_before_windows-004-export-private-key.ps1.tmpl`, which runs before every apply, returns at once while `~/.ssh/chezmoi` holds the right key, stages and verifies a fetched key before replacing the file, and stops the apply with a message when 1Password returns nothing usable
- fixed `compinit:533: no such file or directory: /usr/share/zsh/vendor-completions/_docker` on the first shell of a new WSL machine while Docker Desktop was not up yet: Docker Desktop links that file into a mount that exists only while it runs, and `compinit` opens every completion file when it builds its dump. `.zshrc` now installs `docker/cli`'s `_docker` with `zinit ice as"completion"` before Oh My Zsh runs `compinit`, whether or not `docker` answers, so `compinit` takes that copy and never opens the link. The snippet is no longer sourced at every shell start either, which ran `_docker` outside the completion system and replaced the completion Oh My Zsh's `docker` plugin generates for the installed Docker CLI
- fixed `make test-ocode` on Ubuntu 26.04, which `ubuntu-latest` now runs: its running-ocode cases started a copy of `/bin/sleep` as `~/.local/bin/ocode`, and uutils coreutils, Ubuntu's default since 25.10, is one multi-call binary that picks the utility from its own file name, so the copy exited at once with `coreutils: unknown program 'ocode'` and every case that needs a running ocode failed on every pull request; a copy of bash waiting on a FIFO stands in for it now, which runs under any name and with any coreutils
- fixed `omniroute-restore` writing the Markdown code fence that 1Password's `OmniRouter` note wraps the `.env` in, which Compose refused (`unexpected character "`" in variable name`), by dropping lines that start with three backticks; and fixed the restore and the start on apply blaming a pull the registry refused on being offline: a stale `ghcr.io` login in `~/.docker/config.json` fails even the public image with `denied`, and both now name the refused login
- fixed commit signing on WSL and Windows machines where 1Password is not the machine-wide install: `dot_gitconfig.tmpl` pointed git at `op-ssh-sign` under `C:\Program Files\1Password\app\8\`, which the Microsoft Store build and the per-user installer never create, so every commit failed with `cannot exec ... No such file or directory` while the SSH agent bridge answered with every key; WSL now signs with Linux's `ssh-keygen`, which takes the signature from the agent through the bridge as Android does with its own, Windows finds `op-ssh-sign.exe` on `PATH` (the Store build's alias) before falling back, and Linux verifies against `~/.config/git/allowed_signers`, rendered from the same fragment as Windows' and Android's `~/.ssh/allowed_signers`, instead of a Windows path built from the WSL user's name
- fixed every `chezmoi apply` on Windows and WSL failing at its first 1Password template with `cannot connect to 1Password app, make sure it is running`: the 1Password app removes the pipe its CLI connects through for about 0.9 s after an `op account list`, and chezmoi runs `op signin` straight after it, so the WSL `op` wrapper now retries exactly that failure a second later, and on Windows chezmoi runs `op.exe` itself with `OP_ACCOUNT` set and the templates naming no account, so it never runs `op account list` there and one approval covers the whole apply; a Windows machine picks this up with `chezmoi init`, which the config guard now asks for
- fixed every reasoning model appearing several times in OpenCode's picker: OmniRoute's `/v1/models` added a `<model>-<tier>` row for each effort tier, and the Compose file now sets `OMNIROUTE_DISABLE_THINKING_LEVEL_VARIANTS`, so a model is listed once and its effort stays selectable as the variants ocode's OmniRoute provider builds from `capabilities.effort_tiers` (`ctrl+t`, or `ocode run -m omniroute/<model>#high`); the stack is pinned to the newest successful build of the fork's `reworked` branch, `f019053548`
- fixed ggshield's pre-commit hook still appending `# Added by ggshield` and `.cache_ggshield` to the `.gitignore` of a repository holding its cache, which the `~/.gitignore` entry added for it on 2026-09-29 never prevented: ggshield runs git with `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` blanked, so its `git check-ignore` never reads `core.excludesFile` and falls back to `~/.config/git/ignore`, which chezmoi now manages on Linux with that entry
- fixed PowerShell 7 starting without Oh My Posh where OneDrive holds Documents: `run_after_windows-006-setup-powershell-profile.ps1` wrote its block into the profile in the Documents folder Windows reports, where Controlled Folder Access blocked it, and printed that it had set up Oh My Posh, because `Set-Content` failed without stopping; chezmoi now keeps PowerShell 7's profile in the user folder as `~/.config/powershell/profile.ps1`, and Windows Terminal's PowerShell profile dot-sources it (`pwsh.exe -NoExit -Command`), so nothing writes into Documents; `make test-powershell-profile-windows` runs that command line against a stubbed `oh-my-posh`
- fixed the `.wslconfig` merge for files Windows PowerShell 5.1 writes: a UTF-8 BOM, from `Set-Content -Encoding UTF8`, hid the first section, so the merge added a second `[experimental]` instead of setting the value in place, and it now stays in front and is read past; a UTF-16 file, from `>` or `Out-File`, would have had ASCII lines written into it, and is now passed through untouched with a warning
- fixed the `cygheap read copy failed` and `fork: retry: Resource temporarily unavailable` lines Git for Windows printed on every `chezmoi update` that pulled commits: chezmoi recursed into submodules by default, which made git run `git submodule update`, a shell script there, and the repository has none, so `update.recurseSubmodules` is now off
- fixed the `ocode` build skipping a checkout whose fork remote is `origin`, as a plain `git clone` of the fork names it: `run_after_linux-006-build-ocode.sh` looked for the `reworked` branch only under a remote named `fork` and warned `has no reworked branch` on every apply; it now finds the fork's remote by its URL and, when that remote has never fetched `reworked`, fetches it over the fork's HTTPS URL first, so an SSH remote's 1Password approval never holds up an apply
- fixed the `ocode` fork build failing on a fresh clone and under a bun newer than the one the checkout pins: `run_after_linux-006-build-ocode.sh` now runs `bun install --frozen-lockfile` in the checkout before every build, since the build's `--skip-install` only skips its own cross-platform install of two native packages and a fresh clone died on dozens of `Could not resolve: "effect"`, and it installs and builds with the bun pinned in the checkout's `package.json` `packageManager`, as upstream OpenCode's CI does, since bun 1.4.4 refused a patch file that the 1.4.2 pin applies; that bun is the resolved one when it is that version and otherwise a copy under `~/.cache/ocode-bun/<version>/`, downloaded from bun's GitHub release (the `-baseline` x64 build on a CPU without AVX2) and verified against the release's `SHASUMS256.txt`, while a missing or unreadable pin and a failed download warn and fall back to the resolved bun
- fixed the Atuin login on Termux, which failed on every apply before it reached the server because Atuin creates its key file through a hard link, which Android refuses ([atuinsh/atuin#4329](https://github.com/atuinsh/atuin/issues/4329)): Termux's login now writes the key file first, from the 1Password item's `key` field, which holds the base64 form `atuin key --base64` prints, and warns instead when that field still holds the 24-word phrase; every `[atuin] WARN:` line now carries Atuin's own error rather than the `Location:` line its report ends with, which was all the phone showed
- fixed the PowerShell CI jobs failing at setup with `Unable to locate package powershell` once `ubuntu-latest` moved to 26.04, for which Microsoft publishes no PowerShell package yet, by pinning them to `ubuntu-24.04`; added `make test-export-keys` and `make test-export-key-windows` for the two key exports
- fixed the Windows installation steps in the README and the fresh-machine runbook, which started at `winget install` on machines where winget did not answer yet: they now install the App Installer bundle from the `winget-cli` release first, add `C:\Users\<USER>\AppData\Local\Microsoft\WindowsApps`, where the `winget.exe` alias lives, to the user `Path`, and open a new terminal before the first `winget install`
- fixed Windows Terminal opening with `MesloLGS NF` not found: the font installer copied into `$env:WINDIR\Fonts`, which needs an elevated shell, and without one it warned and exited 0, so chezmoi recorded the `run_once_` script as done and never ran it again; `run_before_windows-003-install-fonts.ps1` installs MesloLGS NF and the FiraCode and Meslo Nerd Fonts for the current user instead (`%LOCALAPPDATA%\Microsoft\Windows\Fonts` and `HKCU`, no elevation), runs before every apply, returns at once while every family is installed, and only warns on a failed download; `make test-install-fonts-windows` covers it
- replaced the manual aisync steps in `CLAUDE.md`, whose bare `aisync init` generated a new age key and whose `aisync source add` broke every later pull
- stopped deploying the repository's `AGENTS.md`, 161 KB written for agents working on the dotfiles, to `~/AGENTS.md` on every platform, where OpenCode V2, which reads every `AGENTS.md` up to the home folder, loaded it into every session started under `~`

### Removed

- **BREAKING CHANGE:** removed `claude-omni` and `claude-omni-task` with everything that served only them: the profile look in `dot_claude-omni/`, `.chezmoitemplates/lib-omniroute.tmpl`, the one-time `~/.claude-local` profile move, the status line's per-model window table, the ccswitch capacity hint in `dot_zshrc.tmpl` and `make test-claude-omni`; `.chezmoidata/omniroute.yaml` keeps only the `baseUrl` the OpenCode configuration reads, the next apply deletes `~/.local/bin/claude-omni`, `~/.local/bin/claude-omni-task` and the `~/.claude-omni` profile, and the OmniRoute gateway, Ollama and the Tailscale share stay
- **BREAKING CHANGE:** removed from Windows the apps and CLIs it no longer uses -- VirtualBox, Slack, Discord, Claude Code, NVM for Windows, the GitHub CLI, Go, the JetBrains Toolbox, Visual Studio 2022, Postman, ShellCheck, yq, jq and bat -- with what served only them: the `nvm install --lts` step, the JetBrains themes script and its staged themes, and Claude Code's `~/.claude.json` and `~/.claude/` files, which Windows no longer receives; the next apply runs `winget uninstall` for each and leaves their data directories in place
- **BREAKING CHANGE:** removed the GitHub Copilot and Codex CLIs from every platform: `install_copilot_cli` and `install_codex_cli` left the Linux and Android installers, `GitHub.Copilot` and `OpenAI.Codex` the winget list, and with Codex went its Termux wrapper (`run_once_before_android-001f`), the `codexx` shortcut, the `~/.codex/config.toml` look in `dot_codex/` and the shell environment policy that handed `LD_PRELOAD` to its tool shells; the next apply uninstalls both packages, deletes `~/.local/bin/copilot` on Linux and the wrapper, its builds under `~/.local/share/codex` and its update stamp on Android, and leaves `~/.codex` and `~/.copilot` in place
- **BREAKING CHANGE:** removed the official OpenCode CLI from Linux/WSL, where `ocode`, the fork build, replaces it and reads the same `~/.config/opencode/` configuration: `install_opencode` left the shared install library, the `~/.opencode/bin` PATH block left `dot_zshenv.tmpl`, `make test-opencode-cli` went with them, and the next apply deletes `~/.opencode`
- removed `claude/CLAUDE.md` and `opencode/AGENTS.md` from the phone's aisync exclude file: aisync no longer syncs a tool's root `CLAUDE.md` or `AGENTS.md` (rios0rios0/aisync#213), and aifiles dropped its copies and ignores both even for an older aisync, so only `settings.json` still needs a line. "AI Rules Sync" and "The Home AGENTS.md" in `AGENTS.md`, the `.chezmoiremove` note, `README.md` and the fresh-machine guide now say so, and that `.chezmoiremove` only clears the copies earlier syncs left behind
- removed `zsh-histdb` and the encrypted copy of `~/.histdb` from the repository, which Atuin replaces: the copy had stopped at 2025-03-14, the folder watcher had been archiving `~/.histdb` into the chezmoi source after nearly every command without anything committing it, and whole-file copies could not merge two devices' history; tombstones remove the plugin's `zinit` checkout and its Oh My Zsh link on Linux and Android, while `~/.histdb` itself stays as a fallback after its one-time import into Atuin
- removed aisync's global instruction files, `~/.claude/CLAUDE.md` and `~/.config/opencode/AGENTS.md`, which `.chezmoiremove` now deletes on every platform: the home guide is the only home-level instruction file, and it carries what they held beyond the machine facts -- the git rules, the credential loader, Claude Code's and OpenCode's own directories, and OpenCode's pointer to its standards; aisync keeps the deletions as outgoing changes, which the next `aisync sync` removes from aifiles
- removed the folder watcher (`dot_scripts/executable_linux-toolbox-watch-compress-folders.sh`), its first-apply restore (`run_once_after_linux-001-extract-compressed-folders.sh`), the `dot_zshrc.tmpl` launcher that started it in every interactive shell and `make test-extract-folders`, and stopped syncing the directories it archived -- `~/.john`, `~/.sqlmap` and `~/.kube` (`dot_john/`, `dot_sqlmap/` and `private_dot_kube/`, the primary kubeconfig included): the mechanism was unmaintained and failed silently. chezmoi leaves unmanaged files in place, so the decrypted copies stay on each machine and only stop syncing between devices; the stale `~/.kube/config-files.tar` the old tarball deployed is tombstoned in `.chezmoiremove`, and `linux-engineering-detect-kube-config-files.sh` still merges any local `~/.kube/config-files/` at shell start

### Security

- restricted the `GITHUB_TOKEN` of every job in `validate.yaml` to `contents: read`, declared per job as `checks.yaml` does: none of the 32 jobs needs more than to check out the repository, the token was read-only only through the repository's default setting, and CodeQL flagged every job with `actions/missing-workflow-permissions`

## [1.0.0] - 2026-10-21

### Added

- added `claude-omni`, which starts Claude Code through OmniRoute on a model picked at launch, with each one's context window on its line, or named with `-m`: it gives Claude Code the model's real window (for a GPU model the one the Ollama server allocates, which OmniRoute cannot see), pins every tier to that model, offers `/model` the listed models that hold the session's window, keeps the GPU checks of the launchers it replaces, and adds `--list` and `--probe`; the status line names a switched model's own window, in red when it is smaller than the session's
- added `make test-sentry-setup`, covering the Sentry CLI version floor on both platforms: the version comparison, a CLI at the floor left alone, an older one upgraded before the setup, a failed upgrade and one that leaves the CLI on PATH older both failing the script, a CLI that reports no version, no CLI at all, and the Linux script finding the CLI under NVM
- added `make test-statusline`, which runs the Claude Code status line in both profiles against stubbed `curl` and `mkdir`: what each profile draws, that one without a claude.ai login starts no usage refresh, and that the OAuth token reaches `curl` on stdin, never in its arguments
- added `make test-zshrc-functions`, covering `top-size` and `sentry-ds` on both platforms: the ranking, the depth, a named and a symlinked directory, rejected arguments, `sudo` authenticating first or refusing, the work store with and without `XDG_CONFIG_HOME`, the dropped tokens, and completion
- added `run_after_linux-006-build-ocode.sh`, which builds the personal OpenCode fork checkout (`~/Development/github.com/opencode/opencode`, branch `feat/provider-omniroute`) into `~/.local/bin/ocode` whenever its HEAD moved past the last build, so `ocode` always carries the fork's custom features; no checkout or no `bun` skips, a failed build fails the apply, and `make test-ocode` covers it against stubbed `git` and `bun`
- added `run_onchange_after_linux-011-setup-chrome.sh`, which installs Google Chrome on every Linux machine from Google's apt repository for the Chrome DevTools MCP server, trusting the signing key, fetched over HTTPS only, for that repository only and only once its primary key proves to be Google's, rather than Kali's `chromium`, which trailed the stable channel by five releases
- added `run_onchange_after_linux-012-setup-claude-lsp.sh`, which gives Claude Code code intelligence on every Linux machine: it installs pinned `gopls` (into `~/.local/bin`, so a Go upgrade cannot drop it from `PATH`), `typescript-language-server` with `typescript` `6.0.3` (TypeScript 7 ships no tsserver) and `pyright`, then installs the official `gopls-lsp`, `typescript-lsp` and `pyright-lsp` plugins at user scope, since enabling a plugin in `settings.json` does not install it; `make test-claude-lsp` covers the pins, the order, the regular profile and the first apply's bash
- added `sentry-ds`, which runs the Sentry CLI on the work account from a login store of its own (`SENTRY_CONFIG_DIR`, beside the default store), drops any exported Sentry token so that a missing work login never falls back to another account, and completes org and project slugs from that store
- added `top-size [count] [depth: 1-3] [dir]` on Linux and Android, which lists the biggest entries under a directory, largest first: hidden entries are ranked too and the directory's own total is left out, it stays on the directory's file system and follows a symlinked directory, and it reads through `sudo` only where `sudo` exists, failing visibly when `sudo` cannot authenticate instead of printing an empty list
- added a loopback-only OmniRoute Compose deployment with persistent local data, required encryption secrets and Claude Code routing instructions for NVIDIA NIM, OpenRouter and Baseten
- added configurable CA bundle trust for OmniRoute outbound HTTPS requests
- added per-device OmniRoute GPU routing so the laptop (`alien-a51`) maps `ollama-laptop` as local and `ollama` as tailnet, while the desktop (`mxhero-z790`) swaps those roles; Ollama binds to all interfaces so Tailscale Serve can expose it for remote access, while Docker Desktop reaches the local instance through `host.docker.internal`
- added Tailscale (`Tailscale.Tailscale`) to the Windows dependency installer
- added the `rebuild-ocode` zsh function (Linux), which runs the same fork-build script `chezmoi apply` runs, resolved through `chezmoi source-path`, so a build can be caught up after pulling the fork checkout -- or when an apply found nothing to build -- without a whole apply
- added the Context7 MCP server on every platform, through its remote HTTP endpoint with the key in an `Authorization` header that Claude Code fills from `CONTEXT7_API_KEY` (a `cred:CONTEXT7_API_KEY` field on the device note), and the Chrome DevTools MCP server on Linux, pinned to `chrome-devtools-mcp@1.10.1` and run headless with a throwaway profile per session, redacted network headers, and Google's usage statistics, CrUX lookups and update checks turned off
- added the Neon CLI (`neon`, the npm package from `neondatabase/neon-pkgs`, for Neon Serverless Postgres) to the Linux/WSL and Android dependency installers through a shared `install_neon_cli` in `.chezmoitemplates/lib-install-deps.sh` (`npm install -g --ignore-scripts neon`, behind a Node.js 20.19.0+ guard, called after `install_sentry_cli`), and there is deliberately no Termux wrapper, with Windows left out as for the Sentry CLI. Fresh installs take the `neon` package, never `neonctl`: since the two-package split `neon` holds the CLI and its executable, while `neonctl` is a compatibility shim whose only executable imports `neon/cli` in-process. The npm package is the whole CLI as a plain JavaScript ESM bundle (`bin` links `neon` to `dist/cli.js` with a `#!/usr/bin/env node` shebang), so one function body serves Termux native Node and NVM on Linux/WSL, and the shebang resolution under Termux is the Sentry CLI story. npm treats a mismatched engine as a warning, so the installer skips with a warning below 20.19.0 instead of installing a launcher the CLI docs say cannot run or upgrade. The standalone `neon-linux-arm64` binary is glibc-linked (interpreter `/lib/ld-linux-aarch64.so.1`) and cannot start on bionic, which is why the npm route is the one used on both platforms. The two native optional dependencies degrade on their own: `@napi-rs/keyring` (the opt-in `--keyring` OS-keyring storage) publishes no android-arm64 target and the CLI falls back to file-based credentials there, while `esbuild` (only for the bundling commands, `NEON_ESBUILD_PATH` overrides) ships `@esbuild/android-arm64` as a plain optional dependency, so `--ignore-scripts` skips only its fallback postinstall, verified with the JS API still bundling. Login is a browser flow (`neon login`) or an API key (`NEON_API_KEY`, `--api-key`, or `neon profile create <name> --api-key -` reading the key from stdin, so it never reaches an argument list), the API key being the route to rely on on the phone, where a `cred:NEON_API_KEY` field on the device note already reaches every shell through the credential loader. The README (development tools list and a known issue), `CLAUDE.md` (a `Neon CLI` section and the shared-library list), the Copilot instructions and the fresh-machine runbook (both install tables, the login steps and the verify blocks) document the tool. Both dependency installers change, so chezmoi re-runs the two `run_once_` scripts on the next apply; the guards make that pass mostly a no-op. The `--ignore-scripts` install, `neon --version` and the esbuild half are verified on Linux; the Termux half rests on the same properties as the Sentry CLI and is not yet verified on a device.
- added the OpenCode V2 CLI to the machines the dotfiles provision: `install_opencode()` runs the upstream V2 installer with `--no-modify-path` and `dot_zshenv.tmpl` carries the `~/.opencode/bin` PATH block, restoring `opencode` after a `chezmoi apply` had stripped the PATH line the installer appended to `~/.zshrc`
- added the OpenCode V2 global configuration under `dot_config/opencode/`: OmniRoute as the primary provider, discovering the models the API key allows from the gateway itself (`omniroute/auto/coding` by default), the context7 and Chrome DevTools (Linux only) MCP servers, the Claude Code permission set as V2 ordered entries, a `dotfiles` reference to the chezmoi source, and a `cli.json` mirroring the existing terminal look; the key reaches OpenCode as `{env:OMNIROUTE_API_KEY}`, its own load-time substitution, never as a literal, and `make test-opencode` renders the template for both platforms, parses it, and checks every field, the MCP server shape and the absence of shell-style placeholders
- added the terminal look of Claude Code (the `dark-ansi` theme, the fullscreen renderer and a status line styled after the p10k prompt) and of Codex (its status line items and colours) to the managed files: modify-templates keep only those keys in `~/.claude/settings.json` on Linux, in `~/.claude-omni/settings.json`, so `claude-omni` looks like the regular `claude`, and in `~/.codex/config.toml` on every platform
- the local OmniRoute stack now gets a daily encrypted backup: `omniroute-backup` takes a consistent `VACUUM INTO` snapshot of the gateway database inside its container, packs it with the bootstrap `server.env`, age-encrypts the tar with a key of its own (`~/.ssh/omniroute-backup-key`), rotates `~/.local/share/omniroute-backups`, and a systemd user timer runs it daily on WSL; the OmniRoute guide documents the restore and the copy of the key to keep

### Changed

- aligned the managed `~/.config/opencode/cli.json` look with the live TUI preference: `thinking: hide` and the low session verbosity, so the next `chezmoi apply` no longer reverts the hand-picked look
- changed `claude-local-task` into `claude-omni-task`, which takes the first free and serving GPU in `taskGpus`, under a lock per GPU, or a model named with `-m`, and records in its audit which cloud provider received the files a cloud model read
- changed `claude-omni` to fetch its model lineup from OmniRoute's `/v1/models` on every launch instead of a hand-curated `models` list committed in `.chezmoidata/omniroute.yaml`: it keeps every chat model that can call tools, leads with each GPU's model, and follows models added, hidden or restricted in OmniRoute's dashboard, leaving `efforts` as the one per-model setting the repository holds
- configured Redis and OmniRoute to restart automatically whenever the Docker daemon starts
- documented OmniRoute's Docker Desktop route to WSL-hosted Ollama and retained the tailnet access path
- documented where the OpenCode Claude-compat skill filter stands: upstream's restore of `OPENCODE_DISABLE_CLAUDE_CODE` was closed unmerged (sst/opencode#51888), the gate lives on the personal opencode fork branch `feat/provider-omniroute` (rios0rios0/opencode), and the local `no-claude-skills` plugin stays the stopgap until a fork build runs on the machine
- left the local model unloaded after an apply: the Ollama installer now proves GPU discovery from the start-up log of the server it just restarted (`library=cpu` alone fails the run) instead of loading the model and reading where it landed, so the ~17 GB of weights and the cold start move to the first request that asks for them, and a busy GPU is reported as a forecast from the log's free VRAM before the model pull
- moved the OmniRoute Compose stack and environment template into `local-services/omniroute/` while preserving its existing Docker project and data volumes
- moved the tailnet client of WSL machines to Windows: Windows' Tailscale client is now the machine's, WSL reaches its CLI through a `tailscale` wrapper, and `tailscale-up` shares the local model's server through Windows' `tailscale serve`, which also puts Windows' own services and Docker Desktop's containers on the tailnet; bare-metal Linux keeps `tailscaled`
- pinned the local OmniRoute stack to the digest of the `rios0rios0/OmniRoute` fork image published to GHCR on every push to `feat/model-quota-api`, replacing the official upstream image, and added `update-image.sh` to move the pin to the newest successful build
- pinned the OmniRoute stack to the digest of the manually dispatched fork build and documented the fork's disabled inherited workflows
- raised the time OmniRoute waits for a provider to start answering before retrying to two minutes, so a request NVIDIA NIM is still queueing is waited for once instead of being aborted at 30 seconds and queued again, which doubled the wait to over a minute

### Fixed

- fixed `claude-omni` failing every request to this machine's GPU through OmniRoute with a 502, because Ollama's `0.0.0.0` bind is dual-stack: WSL relays it to Windows' `::1` alone while Docker Desktop dials Windows' IPv4 loopback through `host.docker.internal`, so the server now binds `127.0.0.1:11434` and Windows relays that on its own `127.0.0.1`, where the container connects
- fixed `sentry-ds` quietly running on the personal login on machines whose Sentry CLI predates `0.47.0`, which ignores `SENTRY_CONFIG_DIR`: the dependency installers never upgrade an existing CLI, so the Sentry CLI setup scripts now raise an older one with `sentry cli upgrade`, through whichever method installed it, and fail until it reaches `0.47.0`, so that the next apply retries
- fixed Redis snapshot failures by letting the image repair data volume ownership and drop privileges before starting the server
- fixed systemd never starting on WSL distributions that ship no `/etc/wsl.conf`, such as Kali, which left the SSH agent bridge and Ollama unconfigured: `chezmoi apply` now sets `systemd=true` under `[boot]` and says when to restart WSL, the installers that wait for systemd run again by themselves on the first apply after systemd starts instead of staying recorded as done, and with systemd running an unreachable user manager now fails the bridge and Ollama installers so that the next apply retries them; the Claude Code launcher now reports that systemd is not running instead of pointing at a `systemctl` command that fails the same way
- fixed the `ocode` fork build being refused by the OpenCode free tier: `run_after_linux-006-build-ocode.sh` now builds it as a release-grade client on the fork channel (`OPENCODE_CHANNEL=feat-provider-omniroute`, `OPENCODE_VERSION=2.0.<%y%m%d%H%M>`), because the Console reads the client version from the User-Agent and refuses the free tier below 1.18.0, which the branch build preview version (`0.0.0-<branch>-<time>`) was; the build stamp also makes each rebuild replace the background service on the next launch
- fixed the `ocode` fork build failing with `Text file busy` on a machine running `ocode`: the builder now finds the processes executing `~/.local/bin/ocode` (through `/proc/<pid>/exe`, so one started from another path is left alone), asks whether to kill them before the minutes-long build, skips with exit 0 when declined or unattended so the next apply retries, and installs through a temporary name and a rename so an `ocode` started mid-build cannot fail it either
- fixed the `ocode` fork build skipping when a running ocode was left alone: answering no to the kill prompt -- or applying unattended, where nothing answers -- now leaves the session running and builds anyway, because the staged rename replaces the binary under a running process without disturbing it, and a process that survives SIGKILL is warned about instead of failing the apply
- fixed the `ocode` fork build skipping with `bun is not on PATH` on a machine whose bun was installed all along: `install_bun` (shared library, called by the Linux installer) now provisions bun into `~/.bun` through `bun.sh/install` run with `SHELL` empty so its shell detection cannot append a PATH line to an rc file chezmoi owns, `dot_zshenv.tmpl` carries the `~/.bun/bin` block, and the builder resolves bun from PATH with a fallback to `~/.bun/bin/bun`, so the first apply after the install builds even before a new shell sees the export
- fixed the `terra update` calls in the Linux and Android dependency installers to set `TERRA_ASSUME_YES=true`, so `terraform` and `terragrunt` actually update during an unattended `chezmoi apply` instead of terra reporting "Non-interactive session - skipping update" (since terra 1.16.10 a non-terminal stdin, a `yes y` pipe included, makes it skip the prompt, and the variable the warning names is the only auto-answer); the `yes y` pipe stays as a fallback for a terra older than 1.16.10, whose prompt does read stdin
- fixed the Default row of `/model` in a Claude Code session on a non-Anthropic model, which switched to the model's `[1m]` variant and sized its context window at 1,000,000 tokens, past the point where the server truncates the prompt
- fixed the fresh-machine `aisync` steps: the shared age key is restored from 1Password first and `aisync --use-system-git init rios0rios0` clones the existing `aifiles` repo, where a bare `aisync init` created a new key and an empty, disconnected repo
- fixed the Linux Claude Code LSP installer using NVM's default Node even when another `npm` is already on `PATH`, failing when NVM cannot select the default, and verifying `gopls`, `typescript-language-server`, and `pyright-langserver` resolve before installing their plugins; regression tests cover package-manager successes without binaries
- fixed the tailnet share of a WSL machine's Ollama dropping every connection since Ollama began listening on every interface: Go opens that as a dual-stack IPv6 socket, which WSL relays to Windows' `::1` alone, so Windows' Tailscale Serve now forwards to `localhost` instead of `127.0.0.1`, and the next `chezmoi apply` moves an existing share
- passed OmniRoute secrets from the private environment file without embedding secret-like values in the Compose configuration
- passed the `claude-omni` model lineup and settings through stdin and a profile file, so a model catalog too large for a command-line argument no longer fails a launch with `Argument list too long`
- stopped deploying the OmniRoute Compose file to `~/local-services`, where it only drifted from the copy in the dotfiles checkout that the stack runs from
- suppressed the working-tree Gitleaks false positive for the non-secret SSH CI fixture

### Removed

- **BREAKING CHANGE:** removed `claude-local` and `claude-remote`, which `claude-omni` replaces: the next apply deletes their commands and `claude-local-task`, and moves `~/.claude-local` to `~/.claude-omni` once, transcripts and audits included
- **BREAKING CHANGE:** removed the `top5size` alias, which `top-size` replaces: with no arguments, `top-size` lists the five biggest entries of the current directory, hidden ones included
- removed `dot_claude/CLAUDE.md` and `dot_config/opencode/AGENTS.md`, the last AI-rule files chezmoi shipped: the per-machine environment-reality guide (WSL facts, the interactive `cp`/`rm`/`mv` guards, quoting rules) and the portable rules, agents, commands and skills now live in `~/.claude`, `~/.codex` and `~/.config/opencode` and are synced by aisync, whose `opencode` tool is enabled with an allowlist that excludes chezmoi's `opencode.json` and `cli.json`
- removed Tailscale's Linux client from WSL machines that had it, because a client inside WSL beside the Windows one breaks WSL's tailnet traffic, and dropped the per-shell `tailscale-up --no-login` hook on WSL, where Windows' client rejoins by itself
- removed the fake CI SSH key marker and suppressed a documented Slack prefix false positive in Gitleaks
- removed the GitHub, Azure DevOps, SonarQube and Kubernetes MCP servers in favour of their CLIs: the next `chezmoi apply` deletes them from `~/.claude.json`, and the GitHub one from mcp-hub's `servers.json` on Android, through a per-platform list of retired servers, since the merge otherwise leaves servers it no longer manages in place; it also takes the `mcp__github__*` permission rule out of `~/.claude/settings.json` on Windows and Android

## [0.27.0] - 2026-10-14

### Added

- added `claude-local-task`, which runs one unattended task on the local model (or, with `--remote`, a tailnet one) and returns an audit of the run: every action with its result, the change measured against snapshots of the working tree, one command that undoes it, and the transcript
- added `claude-local`, which runs Claude Code on a local Ollama model: on Linux with an NVIDIA GPU, `chezmoi apply` installs a pinned, checksum-verified Ollama as a user service, pulls the model named in `.chezmoidata/local-llm.yaml` and verifies that it runs on the GPU, and each session gets a context window matched to the server and a lean profile that fits in it
- added `claude-remote`, which runs `claude-local` on another machine's GPU across the tailnet, refusing a server whose context window differs from the local one and warning when part of the model runs on that machine's CPU; each machine with the local model shares its server on the tailnet unless `shareOnTailnet` is false
- added a pointer to `claude-local` in the `claude` and `claudex` wrappers when `ccswitch capacity` reports that no enrolled account has capacity left
- added an `[include]` of the unmanaged `~/.gitconfig.local` at the end of `~/.gitconfig`, replacing the commented-out `includeIf` placeholder, so machine-local settings such as a work identity selected by `includeIf` stay out of this public repository
- added Tailscale on every Linux machine: installed from its signed apt repository with the key checked by fingerprint, logged in once by `chezmoi apply` (it prints the login URL and waits for it), and kept on the tailnet by every interactive zsh through `tailscale-up --no-login`, which never waits or asks for a password

### Changed

- changed `make lint-shellcheck` to lint the shell executables under `dot_local/bin`, which it skipped for lacking a `.sh` suffix
- changed `make test-chezmoiignore` to render with a config of its own, so it no longer passes locally on data from the developer config that a CI runner lacks

## [0.26.1] - 2026-10-07

### Changed

- changed `.gitignore` to carry the block `make gitignore` generates from the shared pipeline, so the CodeQL database a failed scan leaves behind and the other files the pipeline writes into the working tree are ignored instead of waiting to be committed

## [0.26.0] - 2026-09-30

### Added

- added a pre-apply check that stops `chezmoi apply` before any installer runs when the machine's chezmoi config predates a data key the templates read, such as `deviceName`, and says to run `chezmoi init`; a config generated from an older `.chezmoi.yaml.tmpl` used to surface only after the installers, as `map has no entry for key "deviceName"` in `dot_gitconfig.tmpl`
- added RustDesk to the Windows installer as a verified download, since its publisher had it removed from winget: `Install-RustDesk` fetches the pinned `1.4.9` MSI from the GitHub release, installs it only when its SHA-256 matches and its Authenticode signature is valid and from `PURSLANE`, and skips machines where RustDesk is already installed

### Changed

- documented in `CLAUDE.md` and `.github/copilot-instructions.md` why `private_dot_kube/encrypted_config-files.tar.age` deliberately stays non-private: the headless folder watcher re-adds that tarball from a `0644` file, and chezmoi stops to confirm removing a `private_` attribute, which nothing can answer, so the `~/.kube/config-files` backup would silently stop

### Fixed

- fixed `chezmoi apply` aborting on Windows at `~/.claude.json` with `%1 is not a valid Win32 application`: the JSON `modify_` files for `~/.claude.json`, `~/.claude/.claude.json`, `~/.claude/settings.json` and mcphub's `servers.json` are now chezmoi modify-templates instead of bash scripts running embedded Python, which Windows could never start. They leave a file byte for byte untouched when it already holds every managed value, fail on invalid JSON instead of replacing the file, and `make test-modify-scripts` now covers them and rejects any `modify_` script deployed on Windows
- fixed Codex clipboard image paste in Windows Terminal by forwarding Ctrl+V to the running application and moving terminal paste to Ctrl+Shift+V
- fixed ggshield appending `# Added by ggshield` and `.cache_ggshield` to the `.gitignore` of every repository where its pre-commit hook found a secret, by ignoring `.cache_ggshield` in the global `~/.gitignore` (ggshield skips the append when `git check-ignore` already matches its cache)
- fixed the `keychain` tombstones in `.chezmoiremove` and the Android removal script citing a commit that never reached `main`, to cite the one that did, and changed the tombstone convention to cite the pull request instead, because rebasing a branch before merge rewrites its commit hashes
- fixed the Oh My Zsh deprecation warning printed at every shell start by replacing the `github` plugin, which only wraps the legacy `hub` CLI (not installed), with the `gh` plugin that generates GitHub CLI completions
- fixed the Windows dependency-removal script reporting a failed uninstall as removed: each handler now checks that its winget package, npm package or path is actually gone and otherwise prints `WARN: failed to remove`, matching the Linux and Android library, and the new `make test-remove-dependencies-windows` covers it
- fixed the Windows installer reinstalling packages that were already installed and announcing failed installs as successes: it now asks `winget list --id <id> --exact` for each package instead of trusting `winget export`, which left out installed packages (GIMP, Codex, yq, ShellCheck, the Copilot CLI and the EA app), installs Spotify as the Microsoft Store edition (`msstore:9NCBCSZSJRSB`) because the `Spotify.Spotify` installer exits 29 beside it, and reports a failed install as a `WARN` with winget's exit code, listing every failure at the end
- fixed the Windows SSH public key and PEM scripts writing only the last key when the device note lists several: a trailing `-}}` in the template glued each block onto the previous `Set-Content … -Force`, which PowerShell rejected as a parameter named `Force#`. The test fixture's device note now holds two entries of every type, so each loop is exercised across a block boundary
- fixed three Windows package IDs that winget could not resolve exactly: `PerformanceTest` is now `PassMark.PerformanceTest`, `Microsoft.AzureStorageExplorer` is now `Microsoft.Azure.StorageExplorer`, and `Brother.FullDriver`, which is not in the winget source, is commented out and documented as a manual install

### Removed

- removed Chrome Remote Desktop Host (`Google.ChromeRemoteDesktopHost`) from the Windows winget installer now that remote access goes through RustDesk, and added a `winget` tombstone so Windows machines that already installed it uninstall it on the next `chezmoi apply`

### Security

- restricted `~/.kube` to `0700` and `~/.kube/config` to `0600`: the kubeconfig source lacked the `private_` attribute, so chezmoi deployed it group- and world-readable, which also made Helm print two insecure-permission warnings at every shell start through the Oh My Zsh `helm` plugin

## [0.25.0] - 2026-09-23

### Added

- added `install_flutter` to the Linux/WSL dependency installer: the current stable Flutter SDK from the official tarball, resolved from Flutter's releases manifest and verified against the SHA-256 it publishes, under `~/.local/share/flutter` with `flutter` and `dart` linked into `~/.local/bin` (an existing hand-installed `dart` link is repointed and logged); an installed SDK is moved to the next stable with `flutter upgrade`, web artifacts are precached, and `xz-utils` joins the apt requirements for the archive
- added a WSL SSH agent bridge exposing the Windows 1Password agent as a Unix socket at `~/.ssh/agent.sock`, so Go-based tools that dial a socket instead of running `ssh` can reach the keys
- added Termux's own `dart` package to the Android installer's `languages`, and an `install_flutter` that installs the pinned community `flutter_3.47.5_aarch64.deb` from GeneralKaos666/flutter-for-termux (Flutter ships no Linux arm64 host SDK) after checking it against a SHA-256 computed from the inspected file, enables `x11-repo` for its gtk3 pre-dependency, and fronts the SDK under `$PREFIX/opt/flutter` with two bash wrappers in `~/.local/bin` — unverified on a device, so `flutter --version` is the hard check and `precache --web` is reported rather than fatal

### Fixed

- fixed Code Mode failing closed on Termux with `host executable was not found`: the Codex CLI wrapper downloaded only the `codex` release asset, leaving every version directory without the `codex-code-mode-host` sidecar that Codex resolves next to its own binary
- fixed the Android Flutter install aborting with `dpkg returned an error code (1)`: the community Termux `.deb` names `$PREFIX/share/flutter/manifest.json` without a directory entry for its parent, and `dpkg` creates no implicit parents, so `install_flutter` now creates that directory before handing the package to `apt`
- fixed the Android Flutter install failing with `does not match the pinned SHA-256` after upstream replaced the `3.47.5` release asset under the same tag; re-pinned to the current digest after re-checking the package identity (framework commit `6a19cca5`, engine `af7e796e16`, Dart `3.13.4`) against Google's release
- fixed the Android Flutter installer deleting the cached `.deb` before the SDK had started: the first launch is what writes `bin/cache/flutter.version.json`, so an apply interrupted in that window re-downloaded 615 MB; the delete now happens only after `flutter --version` answers
- fixed the Codex CLI wrapper leaving partially downloaded staging directories under `~/.local/share/codex/versions` when a download was killed mid-flight, which on Android is routine because the phantom-process killer reaps the background child it runs in
- fixed the WSL SSH agent bridge installer skipping a version bump, by gating the install on the pinned binary digest rather than on the file existing

## [0.24.0] - 2026-09-14

### Added

- added Linux and Android rendering and behavior regression checks for `codexx`, mirrored its Copilot usage contract, and formatted its changelog identifier
- added the `codexx` shell function on Linux/WSL and Android to launch Codex without command approvals or sandboxing, preserving arguments and the Termux wrapper

## [0.23.0] - 2026-09-11

### Added

- added `make test-nvm-resolution`, covering NVM default-alias resolution in `dot_zshenv.tmpl` — the alias chain past a newer Current release, a bare version number, a target that is no longer installed, a partial version alias and one that must not match a longer major, the `system` alias, an alias cycle, and no alias at all

### Changed

- changed `install_codex_cli` on Linux/WSL and Android to verify the install instead of assuming it: the Linux function now fails when `npm` is unavailable, when the install errors, or when `codex` is still absent from PATH afterwards, and the Android function fails when no build landed under `~/.local/share/codex/versions` after the wrapper bootstrap. All of these previously left the installer reporting success with no Codex CLI on the machine
- changed the Linux/WSL and Android dependency installers to propagate the failures they verify: neither script enables `set -e`, so a `return 1` from `install_codex_cli`, `install_pipx` or `install_pipx_app` used to fall through to the next installer and the final command decided the exit status. Those calls now go through a `verify` helper that collects failures and exits non-zero at the end — collecting so one failure does not skip the dozen installers after it, and exiting non-zero because chezmoi records a `run_once_` script's state only on success, so the next `chezmoi apply` retries instead of leaving a half-migrated machine reporting success

### Fixed

- fixed `az` and `oci` colliding in one Python environment on Linux/WSL: `install_azure_cli` and `install_oci_cli` both ran `pip install` into pyenv's interpreter, and because pip resolves each command against only that command's dependency graph, `pip install oci-cli` raised `cryptography` to `50.0.1` past the `<49` that azure-cli's `msal` declares and reported the breakage only after writing it — both CLIs now install through the new `install_pipx_app`, which gives each its own pipx venv, verifies the entry point resolves into that venv (`~/.local/bin/oci` was squatted by a launcher from Oracle's `install.sh`, which pipx reports as a note rather than a failure), treats an unreadable pipx layout and a failed uninstall as failures rather than skipping the check, removes only the distribution that owns the console scripts so importable libraries such as the `oci` SDK stay put, and runs `pyenv rehash` after removing the shared-environment copy so the stale shim stops shadowing it
- fixed `dot_zshenv.tmpl` putting a Node version on PATH that NVM would not have chosen: it treated an `lts/*` default alias as "use the newest installed version", so a machine holding both an LTS and a newer non-LTS Current release got the Current one, while the dependency installer's `npm install -g` had written into the LTS tree — `codex`, `sentry` and Claude Code were installed correctly and missing from every shell, with nothing reporting an error. The block now follows the alias chain to a concrete version (with a hop budget, since `nvm alias` permits cycles), honours `system` by leaving PATH alone, resolves a partial alias (`nvm alias default 22`) against the installed versions the way NVM does instead of building a directory name that cannot exist, and falls back to the newest installed version only when resolution genuinely fails
- fixed global npm packages disappearing when NVM moves to a new LTS major: `install_nvm` now passes `--reinstall-packages-from` the current version, so `codex`, `sentry` and Claude Code are rebuilt in the new tree instead of being left behind in the old one. The flag is omitted on a first install, where `nvm current` prints `none`/`system` and nvm aborts on such a source

### Removed

- removed the leftover OCI CLI installed from Oracle's own `install.sh` through tombstones for `~/.local/lib/oracle-cli` (~750 MB) and `~/.local/bin/oci-cli-scripts`, now that pipx owns `~/.local/bin/oci`; `~/.oci` is deliberately untouched, since it holds tenancy config and API keys rather than the CLI

## [0.22.1] - 2026-09-08

### Changed

- changed both `chlog new` examples in the AI-assistant instruction block of `CLAUDE.md` and `.github/copilot-instructions.md` to `--body '<past-tense description>'`: changelog bodies here are written in simple past tense, and the body is single-quoted because it carries backticks that a double-quoted shell argument would command-substitute, and added the line telling the reader to write an apostrophe inside the single-quoted body as `'\''`, since bodies here carry possessives, and switched the 2 other hand-written `chlog new` examples in `CONTRIBUTING.md` and `.github/skills/code-review/SKILL.md` to the same single-quoted body argument
- re-wrapped the secret-hygiene bullet of the `code-review` skill to the fleet-standard five-line form the weekly refresh prescribes, without changing a word of it
- refreshed `.github/skills/code-review/SKILL.md` and `.github/copilot-instructions.md` to match the current codebase: reworded the secret-hygiene bullet in the `code-review` skill to name the vendor behind each credential prefix and to drop the hyphen from the Slack example, the one shape the shared Gitleaks history scan matches on its own, added the `test-clipboard-shim` target to the `make test` summary, and added the `clipshot` logging prefix

### Fixed

- regenerated 1 hand-written changelog fragment with `chlog new`, keeping its kind and body, so the filename prefix and the `time` field come from chlog's own clock like every other fragment's

## [0.22.0] - 2026-09-07

### Added

- added an `xclip` shim and a `clipshot` stager on Android so Claude Code's Ctrl+V can attach screenshots. Claude Code reads clipboard images by shelling out to `xclip`/`wl-paste`, which can never work under Termux (no X11 or Wayland display, and Android's clipboard cannot pass a bitmap across the app sandbox), so paste always reported "No image found in clipboard". The shim answers the two invocations Claude Code makes and synthesises the clipboard from the newest screenshot in `~/storage`, bounded by a freshness window so a stale image is never attached, and marked consumed after one read so Ctrl+V still falls through to text. Both scripts read the watched folders from a single `dot_local/lib/claude-clipboard.sh`, so the shim and `clipshot -s` cannot disagree about what Ctrl+V would attach, and `make test-clipboard-shim` covers the behaviour against the literal `xclip` command lines
- added the Codex CLI to every platform: `install_codex_cli` installs the `@openai/codex` npm package on Linux/WSL next to Claude Code, `OpenAI.Codex` joins the winget development list on Windows, and Android gets `run_once_before_android-001f-create-codex-wrapper.sh`, a `codex` wrapper for the GitHub release's static `aarch64-unknown-linux-musl` binary. `npm install -g @openai/codex` cannot work on Termux -- the platform package `@openai/codex-linux-arm64` declares `os: linux` while Termux's Node reports `android`, so npm skips it and the launcher throws `Missing optional dependency` -- and the Android installer removes such an install before bootstrapping the wrapper. The wrapper runs the binary through `termux-etc-mount` for DNS (musl reads `/etc/resolv.conf` through direct syscalls), sets `SSL_CERT_FILE` to Termux's CA bundle because rustls probes the usual bundle paths with `stat()`, which Tier 3 does not redirect, defaults `sandbox_mode` to `danger-full-access` because the bubblewrap sandbox needs user namespaces that Android's SELinux policy denies (every other mode panics before running a command), parks `LD_PRELOAD` under the `TERMUX_ETC_LD_PRELOAD` contract, takes `termux-wake-lock`, and handles updates itself since `codex update` refuses manual installs: the first launch downloads the latest release in the foreground, later launches check the `releases/latest` redirect once per 24h in the background (both downloads HTTPS-only, refusing a redirect to plain HTTP like the installer scripts), keep three builds under `~/.local/share/codex/versions/`, and silence Codex's own startup update nag; `CODEX_WRAPPER_NO_AUTO_UPDATE`, `CODEX_WRAPPER_FORCE_VERSION` and `CODEX_WRAPPER_KEEP_SANDBOX` override each part. `make test-script-order` now pins every Android wrapper (`001c` to `001f`) before the installer. The three dependency installers change, so chezmoi re-runs the `run_once_` scripts on the next apply; the guards make that pass mostly a no-op
- added the Sentry CLI (`sentry`, the npm package from `getsentry/cli`, not the classic Rust `sentry-cli`) to the Linux/WSL and Android dependency installers through a shared `install_sentry_cli` in `.chezmoitemplates/lib-install-deps.sh`. The official `cli.sentry.dev/install` script is deliberately not used: it downloads a Bun-compiled `sentry-linux-<arch>` executable linked against glibc (the musl variants stopped shipping after `0.34.0`), which bionic cannot start, so on Termux it dies with `No such file or directory` before `sentry cli setup` runs. The npm package is the same CLI as a plain JavaScript bundle with no platform package and no lifecycle script (`engines.node >= 20`), so it runs under Termux's native Node without any `termux-etc-redirect` wrapper and under NVM on Linux/WSL with one function body, installed with `--ignore-scripts`; `sentry cli upgrade` detects the npm layout and upgrades through npm, and a device with the install verified `sentry --version`, `sentry cli upgrade --check` (network, TLS and `node:sqlite`) and an unauthenticated API call failing at the auth layer rather than at DNS. Both installers change, so chezmoi re-runs the two `run_once_` scripts on the next apply; the guards make that pass mostly a no-op. README, CLAUDE.md, the Copilot instructions and the fresh-machine runbook document the tool, the login flow (`sentry auth login`, a device code that works on the phone). Shell completions and the Claude Code agent skill come from `sentry cli setup --no-modify-path`, run by the new `run_onchange_after_linux-007-setup-sentry-cli.sh` and `run_onchange_after_android-006-setup-sentry-cli.sh` after the managed files are applied, with `SHELL` pinned to zsh; `dot_zshrc.tmpl` puts `~/.local/share/zsh/site-functions` on `fpath` as the quoted absolute path the CLI checks for, because even with `--no-modify-path` the command appends its own `fpath` line to `~/.zshrc` when that path is missing, an edit the next apply would revert. Windows is left out: the Windows installer is winget-only

### Fixed

- fixed `#!/usr/bin/env` scripts exec'd directly from Claude Code tool calls on Termux, which is how the npm-installed Sentry CLI failed with `bad interpreter: /usr/bin/env: no such file or directory` while `zsh -c 'sentry --version'` worked (`copilot`, another npm bin, failed the same way). The `claude` wrapper parks `LD_PRELOAD` in `TERMUX_ETC_LD_PRELOAD` and `~/.zshenv` re-exports it, but an export from inside a running zsh reaches only that shell's children (`make`, `bash -c`): the tool-call shell itself was started without `termux-exec`, so the kernel could not resolve the `/usr/bin/env` shebang of anything the shell exec'd directly. `run_once_before_android-001e-create-claude-wrapper.sh` now also writes `~/.local/bin/claude-zsh`, and the wrapper exports it as `CLAUDE_CODE_SHELL`, which Claude Code honours when the path contains `zsh`/`bash` and is executable (the shell type and rc file are derived from that string): the launcher restores the parked value, drops the `NODE_EXTRA_CA_CERTS` the wrapper sets for Claude's own musl Node (bionic Node never needs it and the Sentry CLI warned about it on every run) and execs the real zsh, so the library is mapped before the shell's first exec. A `CLAUDE_CODE_SHELL` already in the environment wins. The `.zshenv` restore stays as the fallback for a `termux-etc-mount` run by hand, an SSH login and older wrappers, and the `claude-exec-shim` repoint is unchanged: with the library in the shell, `grep`/`find` still reach the musl binary through the shim, and `termux-exec` passes `argv[0]` through untouched (verified: `ugrep 7.8.4` and `bfs 4.1.1` from a shell started by the launcher). The Sentry CLI keeps its npm layout: no per-tool wrapper, no `termux-fix-shebang` (which `sentry cli upgrade` would undo). `001e` changes, so chezmoi re-runs it on the next apply; start a fresh `claude` session afterwards
- fixed `#!/usr/bin/env` scripts exec'd directly from Codex CLI tool calls on Termux -- the other half of the Claude Code fix in this release. `sentry --version` run from a `codex exec` tool call died with `bad interpreter: /usr/bin/env: No such file or directory` (exit 126), and so did any other npm-installed CLI or `#!/usr/bin/env bash` script. `termux-etc-mount` drops `LD_PRELOAD` before the static musl `codex` binary starts and the wrapper parks it in `TERMUX_ETC_LD_PRELOAD`, but nothing handed it back to the shells Codex spawns for tool calls, not even for their children: Codex never consults `$SHELL`. It resolves the shell from the password database (`getpwuid_r`), and Termux's entry is `$PREFIX/bin/login`, which names no shell it knows, so the Linux fallback order applies, `which bash` wins, and a tool call runs `$PREFIX/bin/bash -lc "<cmd>"` -- a shell that never sources `~/.zshenv` (verified on a device: `LD_PRELOAD` unset and no `termux-exec` mapping in the tool shell). A `CLAUDE_CODE_SHELL`-style launcher is no help either, because Codex picks the shell binary itself. `run_once_before_android-001f-create-codex-wrapper.sh` therefore appends `-c 'shell_environment_policy.set.LD_PRELOAD=<parked value>'` to every launch: Codex applies that policy to the environment it spawns tool commands with, so `termux-exec` is mapped before the tool shell's first `execve`, whichever shell Codex picks. The fallback matches `~/.zshenv` (`termux-exec` alone when nothing was parked) and `CODEX_WRAPPER_KEEP_LD_PRELOAD=1` opts out. Verified end to end with `codex exec` on a device: before, `sentry --version` and a `#!/usr/bin/env bash` probe both failed with `bad interpreter` and `grep -c termux-exec /proc/$$/maps` printed `0`; after, `0.44.1`, the probe's marker, and `3`. `001f` changes, so chezmoi re-runs it on the next apply
- fixed `grep` and `find` failing with exit 127 and eleven `Error relocating ... symbol not found` lines inside every Claude Code tool call on Termux. Claude Code appends its own `grep`/`find` functions to the shell snapshot it sources into each tool call, and both run the Claude Code binary itself under another `argv[0]` (`ARGV0=ugrep "$CLAUDE_CODE_EXECPATH" ...`, `ARGV0=bfs ...`) because that binary is multi-call and dispatches on `argv[0]` alone. They reach it through `$CLAUDE_CODE_EXECPATH`, which points straight at the musl build, from a shell where `dot_zshenv.tmpl` has just restored `LD_PRELOAD` for `termux-exec` -- so the musl loader is handed a bionic library it cannot relocate and exits before `main()`. The `claude` wrapper already parks `LD_PRELOAD` for the CLI itself, but it cannot be reused here: it is a `#!` script, and the kernel replaces `argv[0]` with the interpreter path when it runs one, so `ugrep` would be lost and the binary would start as the Claude CLI. The snapshot also defines its functions after `.zshenv` is sourced, so redefining `grep`/`find` there cannot win either. The Android block of `dot_zshenv.tmpl` therefore repoints `$CLAUDE_CODE_EXECPATH` at `~/.local/bin/claude-exec-shim` (parking the real path in `TERMUX_CLAUDE_EXEC_TARGET`), a small C program that new `run_after_android-007-build-claude-exec-shim.sh` compiles with `clang`: it parks `LD_PRELOAD` under the same `TERMUX_ETC_LD_PRELOAD` contract and `execv`s the target with `argv` untouched. Ordinary processes keep `LD_PRELOAD`, so `#!/bin/bash` and `#!/usr/bin/env` shebang rewriting is unaffected; a nested shell will not park the shim as its own target, and a missing shim leaves `$CLAUDE_CODE_EXECPATH` alone. Android only -- the rendered `.zshenv` is byte-identical on Linux and Windows

### Security

- enforced HTTPS-only redirects on the `curl` and `wget` downloads in the validate workflow, the baremetal Linux dependency installer, and the shared font-install library
- locked the `ruff` install in CI to a hash-verified binary wheel instead of resolving an unpinned package with setup scripts allowed
- pinned the third-party GitHub Actions used by the validate workflow to full commit SHAs (`actions/checkout` v7.0.1, `actions/setup-go` v7.0.0)
- replaced the piped `get.chezmoi.io` installer in CI with a pinned release archive that is verified against the checksums published with that release before it is installed

## [0.21.0] - 2026-09-05

### Added

- added `.docs/fresh-machine-setup.md`, a linear runbook for provisioning an empty Windows 11, Kali on WSL or Termux machine with this repository: the 1Password items every platform reads at render time, six ordered phases with every item marked `[automated]` (with the script behind it), `[partial]` or `[manual]`, verification commands per phase, the automation gaps worth turning into issues, and the original raw checklist for an empty machine mapped item by item. Linked it from the README's Installation section, added the missing `winget install twpayne.chezmoi` to the Windows bootstrap, and corrected the "What's Managed" lists: Heroku CLI, ImageMagick and the CycloneDX CLI are not installed by any script, and `pdftk` only exists on Windows and baremetal Linux. Also corrected the `chezmoi state delete-bucket` bucket name in `.github/copilot-instructions.md` from `scriptStates` to `scriptState`, the name `chezmoi state dump` reports
- added `termux-wake-lock` to the `claude` wrapper on Android, taken before the `exec` when `termux-tools` provides it, so Android does not pause the CPU of a backgrounded Termux mid-task. The lock is a Termux-level toggle rather than a per-session one: the wrapper `exec`s, so nothing releases it when Claude exits, and it persists until `termux-wake-unlock` is run by hand. It is idempotent
- added the Fly.io CLI (`install_fly_cli`) and the Oracle Cloud CLI (`install_oci_cli`) to the Linux and Android dependency installers, after the AWS and Azure CLIs. `flyctl` comes from the upstream installer run with `--non-interactive` and without `--setup-path`, so it never edits the rc files chezmoi owns; on Linux `dot_zshenv.tmpl` puts `~/.fly/bin` on PATH, and on Android the static linux/arm64 binary is fronted by a `termux-etc-seccomp` wrapper from `run_after_android-003-wrap-terra-clis.sh`, because unwrapped it cannot resolve DNS (Go's resolver reads the `/etc/resolv.conf` Android does not have and falls back to `[::1]:53`). `oci-cli` is a pip install inside the pyenv Python on Linux; on Android the `oci` SDK's pinned `crc32c==2.8.0` wheel is pre-built with the `crc`, `crypto`, `aes` and `sha2` target features forced through `-Xclang -target-feature`, because the source relies on a GCC pragma Termux's clang ignores and `-march` is overridden by its configuration. Windows stays without both, as it is without the AWS and Azure CLIs. README and the fresh-machine runbook list the two tools and their verification

### Changed

- changed the `common-aliases` `rm`, `cp` and `mv` guards into functions that keep `-i` only when stdin is a terminal, and relaxed zsh's `nomatch` for non-interactive shells in `dot_zshenv.tmpl`. Claude Code's Bash tool snapshots the interactive shell's aliases into its runs, where `-i` reads EOF from a closed stdin and skips the copy with exit 0, and a glob that matches nothing aborted whole command lines that a script would have run
- extracted the install functions whose body is identical on Linux/WSL and Android (`command_exists`, `install_oh_my_zsh`, `install_sdkman`, `install_nvm`) into `.chezmoitemplates/lib-install-deps.sh`, included by both dependency installers with a `template` directive; `run_once_before_linux-002-install-dependencies.sh` became a `.sh.tmpl` for the include. Android now runs the hardened Linux bodies (idempotent download guards, `sdk selfupdate force`, the Node.js LTS version check) while keeping its native `nodejs` early exit, Oh My Zsh is installed `--unattended` on both platforms with the login shell switched explicitly afterwards (`usermod` on Linux, Termux's `chsh -s zsh` on Android, which the interactive installer used to do), and everything provisioned differently per platform (apt repositories versus binary downloads, upstream install scripts versus source builds, pyenv versus native Python) stays in the platform installers. Both rendered installers change, so chezmoi re-runs the two `run_once_` scripts on the next apply; the guards make that pass mostly a no-op. The shared bodies also pin the Oh My Zsh download to HTTPS (`--proto '=https'`) and install corepack with `--ignore-scripts`, closing the two SonarCloud security findings raised on the new file, and the Oh My Zsh, SDKMAN and NVM installers are downloaded to a temp file with `--proto '=https' -fsSL` and an explicit status check by a shared `run_remote_installer` helper instead of being piped from `curl` into `bash` or run through `sh -c` on a command substitution, with the login shell switched to zsh only when the Oh My Zsh install succeeded

### Fixed

- fixed `make` targets and every `#!/usr/bin/env` script failing with exit 127 inside Claude Code tool calls on Termux. The `claude` wrapper has to start the musl binary without `LD_PRELOAD` -- the musl loader cannot relocate Termux's bionic shims and exits before `main()` -- but an unset variable is inherited by every bionic process Claude spawns, so `termux-exec` stopped rewriting shebangs for the shells behind tool calls. The wrapper now parks the value in `TERMUX_ETC_LD_PRELOAD` (the same contract `termux-etc-mount` implements) and the Android block of `dot_zshenv.tmpl` restores it in every shell Claude starts, falling back to `termux-exec` alone when nothing was parked

## [0.20.0] - 2026-09-02

### Added

- added the `checks` workflow, so pull requests here run the shared `code-check > quality:basic-checks` gate (rebase status and the changelog rule) that every repository with a language pipeline already gets as that pipeline's first job. This repository has no build to attach it to, so it had no changelog enforcement at all — which is how the weekly configuration and documentation refresh hand-edited a generated `CHANGELOG.md` across the fleet before anything objected

## [0.19.1] - 2026-09-01

### Changed

- refreshed `.github/copilot-instructions.md` to document the `sox`/`libsox-fmt-pulse` voice-input dependency and the `rec`/`play` alias trap in `dot_zshrc.tmpl`, matching the SoX voice-input section already in `CLAUDE.md`

## [0.19.0] - 2026-08-29

### Added

- added `sox` and `libsox-fmt-pulse` to the Linux dependency installer so Claude Code voice input can record through WSLg's PulseAudio server (the `arecord`/ALSA path cannot work on WSL, which exposes no `/dev/snd`)

### Changed

- renamed the asciinema aliases from `rec`/`play` to `record`/`replay` so they no longer shadow SoX's `/usr/bin/rec` and `/usr/bin/play`

## [0.18.1] - 2026-08-28

### Changed

- changed the Claude workflows to call the reusable workflows in `rios0rios0/pipelines` instead of `rios0rios0/.github`, renamed them to `claude-review.yaml` and `claude-mention.yaml`, matching the `reusable-claude-review.yaml` / `reusable-claude-mention.yaml` definitions they call, and changed them to pass `CLAUDE_CODE_OAUTH_TOKEN` explicitly rather than with `secrets: inherit`, which fails Semgrep's `yaml.github-actions.security.secrets-inherit` rule

### Fixed

- restored the `.changes/unreleased/` directory with a `.gitkeep`, so the release tooling keeps recognising this project as [chlog](https://github.com/luizjhonata/chlog)-based after a release consumes the last fragment. Git tracks files rather than directories, so the bump commit that removed the final fragment removed the directory too, and the next run read the empty `[Unreleased]` section as "nothing to release"
- restored the `id-token: write` permission on both Claude workflow callers. Without it the caller grants less than the reusable workflow declares, which GitHub rejects before the job starts -- runs ended in `startup_failure`. The action needs the scope because `setupGitHubToken()` exchanges a GitHub OIDC token for the GitHub App token it posts with, unless a `github_token` is passed explicitly.

### Removed

- removed the unused `id-token: write` permission from the Claude workflow callers, and changed `claude-review.yaml`'s display name to `Claude Review` so it matches its file name and its `Claude Mention` sibling. `anthropics/claude-code-action` needs `id-token: write` only for workload identity federation or the Bedrock / Vertex / Foundry OIDC paths; these authenticate with `claude_code_oauth_token`, so the scope allowed minting OIDC tokens for any audience without ever being used.

### Security

- upgraded `golang.org/x/crypto` from `0.49.0` to `0.55.0` in the `tmplcheck` CI helper (`.github/ci/cmd/tmplcheck`), clearing 13 Dependabot alerts — 7 critical, 2 high, 4 medium — against `golang.org/x/crypto/ssh`, `ssh/agent`, and `ssh/knownhosts`. Dependabot cannot fix these itself: the module lives under `.github/`, which the Dependabot app is not authorised to write to, so every `create_pull_request` call is rejected with a 400 and 11 consecutive update runs failed. `github.com/Masterminds/semver/v3` moved `3.4.0` to `3.5.0` in the same tidy.

## [0.18.0] - 2026-08-26

### Added

- added a tailored `code-review` skill under `.github/skills/` so GitHub Copilot reviews changes against the [rios0rios0/guide](https://github.com/rios0rios0/guide/wiki) standards and this repository's own load-bearing invariants

### Changed

- changed the changelog to [chlog](https://github.com/luizjhonata/chlog) fragments: a change now writes its own YAML file under `.changes/unreleased/` through `chlog new --kind <Kind> --body "..."`, and `CHANGELOG.md` is GENERATED from them at release time by `chlog batch auto && chlog merge`. That is the one thing a single shared file cannot do — two branches each adding an entry no longer touch the same lines, so a rebase that used to conflict on `CHANGELOG.md` now conflicts on nothing. The `[Unreleased]` section was empty, so nothing had to be carried across. AutoBump already reads the fragments directly, so the release flow is unchanged.

### Fixed

- fixed the `CONTRIBUTING.md` prerequisites, which told contributors to install chlog with `go install` without listing Go itself

## [0.17.1] - 2026-08-24

### Changed

- refreshed `.github/copilot-instructions.md` to match the current codebase: documented the `make lint`/`make test`/`make sast` CI validation commands, the Android tool-wrapper ordering (`001`–`001e`), the runtime credential-removal invariants in `linux-engineering-op-loader.sh`, `install_ccswitch`, the `run_after_android-005-prune-tmp-modcache.sh` sweep, `lib-modify-mcp-servers.sh`, and the `tmp-modcache` logging prefix

## [0.17.0] - 2026-08-12

### Added

- added `make test-shell-credentials` (`.github/ci/scripts/test-shell-credentials.sh`) covering credential and workspace removal against a mock `op`: deletion unsets in the reloading shell and in a terminal that inherited the value, an unreachable vault unsets nothing, pre-manifest caches are still pruned, unrelated variables are never touched, and the cache keeps its `600` mode

### Fixed

- changed `reload-credentials` to bypass the 24h cache TTL with a flag instead of deleting `~/.cache/op-credentials.env` and `~/.cache/op-workspaces.env`, so the reload can still read the names the previous cache exported. This is what lets credentials cached before manifests existed be recognised as the loader's own and removed on the first reload, rather than lingering in the shell indefinitely because nothing could prove where they came from
- fixed `_op_load_references` in `dot_scripts/linux-engineering-op-loader.sh` reporting success when it never reached 1Password. A locked vault, a missing `op` or `jq`, or a failed `op item get` produces exactly the same "not in the response" shape as a deletion, so it now returns non-zero and callers keep the environment they already have — otherwise a brief outage would unset every credential at once
- fixed `chezmoi apply` aborting on every platform with `.chezmoiignore:7: /CLAUDE.md: invalid path` by dropping the leading slash from the `CLAUDE.md` ignore pattern. chezmoi matches ignore patterns against the target path *relative* to the destination directory, so a leading `/` makes the pattern an absolute path and is rejected. The entry was written as `/CLAUDE.md` on 2026-03-08 and older chezmoi releases tolerated it; the Termux package moved 2.70.5 → 2.71.1 → 2.72.0 between the last successful apply on 2026-07-22 and the next one on 2026-08-11, and the newer binary validates the pattern at parse time. Because `.chezmoiignore` is read before anything else, the failure aborted the whole run rather than skipping one file — the `chezmoi update` that shipped 0.16.3 pulled the commits but applied none of them, so the `$TMPDIR` module-cache guard from that release silently never reached the device it was written for. Removing the slash is behaviour-preserving: unlike `.gitignore`, a chezmoi pattern with no slash is already anchored to the destination root, so `CLAUDE.md` still matches `~/CLAUDE.md` and not `~/any/dir/CLAUDE.md`, which is exactly what the slash was there to express. Every neighbouring entry in the same block (`CHANGELOG.md`, `CONTRIBUTING.md`, `LICENSE`, `Makefile`, `README.md`) was already slash-free
- fixed a credential deleted from 1Password surviving in the shell forever, so removing a token from the device note and running `reload-credentials` left the variable exported and every terminal opened afterwards still saw it. Rewriting `~/.cache/op-credentials.env` was all the reload did, and a cache can add a variable but never take one away — the `export` had already put the value in the environment, where it outlives the file both in the shell that loaded it and in every shell forked from that one, since tmux panes, IDE terminals and MCP subshells inherit the environment rather than the cache. Each load in `dot_scripts/linux-engineering-shell-credentials.sh` and `dot_scripts/linux-engineering-workspace-aliases.sh` now records the names 1Password returned in `_OP_CRED_NAMES` / `_OP_WS_NAMES`; because those manifests travel with the environment, a name carried into a shell but absent from a later successful load is provably gone and is `unset` (or unaliased). `dot_zshenv.tmpl` runs the same prune, which is what makes a newly opened terminal drop an inherited credential, and skips it entirely unless a manifest actually changed, so an ordinary shell start pays nothing

## [0.16.3] - 2026-08-11

### Fixed

- fixed Termux crashing with an `OutOfMemoryError` every time it was closed on Android, by pinning `GOMODCACHE` to `$HOME/go/pkg/mod` in `dot_zshenv.tmpl` and adding `.chezmoiscripts/run_after_android-005-prune-tmp-modcache.sh` to sweep up any Go module cache still found under `$TMPDIR`. Go derives `GOMODCACHE` from `GOPATH`, and the pipelines Go scripts set `GOPATH="$(pwd)/.go"` when it is unset, so running `make test` from a directory inside `$TMPDIR` — Claude Code scratchpads live at `$TMPDIR/claude-<pid>/...` — created the module cache there. Go writes those entries as `0400` files inside `0500` directories and unlinking a child needs its *parent* writable, so nothing can delete them without a `chmod` first; a plain `rm -rf` fails with `EACCES` on every entry. Termux's `TermuxService.onDestroy()` calls `clearTermuxTMPDIR()`, which collects one stack trace per entry it cannot remove and then stringifies the batch, so the failure surfaced as `java.lang.OutOfMemoryError` inside `Logger.getStackTracesString` rather than anywhere near Go. Three leaked caches totalling 16,332 undeletable entries had accumulated in `$TMPDIR` (502 MB across 25,537 files), and at roughly 1.5k characters per trace the `StringBuilder` asked for 98,865,176 bytes against a 256 MB heap growth limit. Two crash reports five days apart requested that byte count *exactly* — the giveaway that the input was a fixed, undeletable file set rather than genuine memory pressure. Pinning the cache is safe because it is content-addressed and immutable, which is why `GOMODCACHE` was split out of `GOPATH` in Go 1.15; GVM pkgset isolation still applies to `bin/`, which is what it is actually for. Both halves are required, since the pin cannot retroactively remove caches left by earlier revisions nor reach a tool that exports its own `GOMODCACHE`

## [0.16.2] - 2026-08-01

### Fixed

- fixed Termux being killed with signal 9 on Android by blocking D-Bus session autolaunch in `dot_zshenv.tmpl`. Tools invoked through `termux-etc-seccomp` were starting a `dbus-daemon --session --fork` that reparented to PID 1 and was never reaped, so the orphans accumulated across days (19 leaked daemons observed from 3 days of use, holding 30 of Android's ~32-process phantom limit). With the budget permanently saturated, any trivial new subprocess — a Claude Code worker, a git hook — crossed the limit and the phantom process killer SIGKILLed the app, which read as a crash out of nowhere despite 8.9 GB of free RAM. Every leaked daemon carried `_=termux-etc-seccomp` in its environment and three appeared in the same second as an `op` invocation, making `op` the likeliest source, though the guard is set for the whole Termux environment since any wrapped tool can trigger it. Setting `DBUS_SESSION_BUS_ADDRESS=disabled:` makes both `libdbus` and Go's `godbus` fail the connection instead of autolaunching; three consecutive `op` calls under the guard spawned zero daemons. The Android tuning block is now gated by a chezmoi `eq .chezmoi.os "android"` conditional instead of a runtime `$PREFIX` test, so it is absent from `~/.zshenv` on Linux and Windows entirely — `PREFIX` is a conventional autotools variable that desktop users legitimately export for builds, and disabling the session bus there would break keyring and notification clients

## [0.16.1] - 2026-07-27

### Changed

- changed `claude` and `claudex` to share a single `_claude_ensure_account` guard that installs the current account's credentials before launching, so `ccswitch` rotation applies to both entrypoints explicitly. `claudex` previously inherited it only by calling a bare `claude`, which reached the wrapper solely because a bare command word resolves to a function before a binary — rewriting it to `command claude` would have silently dropped rotation from the entrypoint used most. The guard is a no-op when `ccswitch` is not installed
- changed `claudex` in `dot_zshrc.tmpl` from an alias to a function, so it coexists with the `ccswitch` `claude` wrapper instead of blocking it. zsh refuses to define a function whose name is already an alias — it aborts with `defining function based on alias` and a parse error — so as an alias `claudex` could never gain a body, and re-sourcing `.zshrc` in a shell that still carried the old alias hit the same error. Aliases are also expanded only in interactive shells, which left `claudex` reporting `command not found` in scripts, `zsh -c`, and `sudo zsh -c`; as a function it now resolves there too
- refreshed `.github/copilot-instructions.md` to replace two stale `proot Alpine`/`proot wrapper` references for the Android `op` wrapper with `termux-etc-seccomp` (the mechanism it has actually used since 0.4.0), resolving an internal contradiction with the file's own platform matrix

## [0.16.0] - 2026-07-23

### Added

- added `termux-change-repo` before `apt update` in the Android dependency installer, so a mirror is chosen on a fresh Termux install instead of letting every `apt` call fail against an unreachable or stale default mirror
- added the `claudex` alias (`claude --dangerously-skip-permissions --effort max`) to `dot_zshrc.tmpl` for Linux/WSL and Android

### Fixed

- fixed signed commits failing on Android with `Couldn't get agent socket?` even from a freshly-opened shell, by pinning the SSH agent to a fixed socket at `~/.ssh/agent.sock` in `dot_zshrc.tmpl` (`ssh-agent -a`) instead of delegating the agent lifecycle to `keychain`. Termux's `ssh-agent` binds a *random* socket path (`~/.ssh/agent/s.<rand>.agent.<rand>`) and `keychain` only records whichever path the agent picked, so every agent restart minted a new path and stranded already-running processes — Claude Code and everything it spawns, tmux servers, IDE helpers — on the dead one. Their environment is fixed at fork time, so opening a fresh zsh could never repair them, which is why the previously-documented "restart the child process" caveat was hit constantly: Android's Phantom Process Killer makes agent death routine. With the path pinned, a restarted agent reclaims the same socket and long-lived children recover on their own. `keychain` cannot do this — it ignores a pre-bound `SSH_AUTH_SOCK` and re-spawns at a random path regardless

### Removed

- removed `keychain` from the Android `utilities` array and stopped calling it in `dot_zshrc.tmpl`, together with the Oh My Zsh `ssh-agent` plugin fallback it guarded (the plugin would spawn a competing per-session agent at a random socket path). Added an `apt:keychain` tombstone and a `.keychain` entry in `.chezmoiremove` so existing machines drop the package and its stale state directory

## [0.15.0] - 2026-07-22

### Added

- added [`ccswitch`](https://github.com/rios0rios0/ccswitch) integration: `install_ccswitch()` installs the CLI and `dot_zshrc.tmpl` starts its monitor daemon and wraps `claude` to rotate between backup Claude accounts when usage limits are exhausted (Linux/WSL, OAuth-based)
- added `.chezmoiremove` to delete configuration directories orphaned by removed tools (`~/.cursor`, `~/.gemini`), which chezmoi cannot infer from a deleted `dot_*` source file because it has no history of the source state
- added `.docs/dependency-lifecycle.md` documenting the add/remove workflow and recording why Nix/home-manager, Homebrew Bundle, and Ansible were not selected
- added `make test-remove-dependencies` covering the removal library, including the `$HOME` safety rail that prevents `rm -rf` from escaping the home directory
- added a repository-level `.gitignore` excluding `build/`, the report directory written by `make sast` and `make lint`
- added dependency tombstones so removing a tool from this repository also removes it from machines that already installed it: `run_onchange_after_*-remove-dependencies.*` scripts for Linux/WSL, Windows, and Android, backed by the shared strategy handlers in `.chezmoitemplates/lib-remove-dependencies.sh` (`apt`, `gh_extension`, `npm_global`, `path`, `pipx`, `winget`). Deleting an `install_*()` function only stops new machines from getting a tool — chezmoi has no concept of packages, so uninstallation has to be explicit
- added the agentic [GitHub Copilot CLI](https://github.com/github/copilot-cli) on all three platforms: `install_copilot_cli()` installs it from the upstream install script into `~/.local/bin` on Linux/WSL and from the `@github/copilot` npm package on Android (best-effort, after `install_nvm`), and Windows installs the `GitHub.Copilot` winget package
- added tombstones retiring Cursor, Gemini CLI, and the deprecated `github/gh-copilot` extension from existing machines, completing the removal started on 2026-07-21, when the installers stopped installing them

### Fixed

- fixed `make sast` failing on a false-positive **SSH private key** in `.github/ci/fixtures/ssh-item-sample.json` by suppressing it by fingerprint in a new `.gitleaksignore`: the GitLab-customised ruleset matches the OPENSSH header sentinel with no check on the body, and the fixture body is the literal string `stub-private-key-for-ci-testing`
- fixed `test-script-order.sh` sorting script names with the ambient locale instead of `LC_ALL=C`: under `en_US.UTF-8` the `-` separator is ignored, so `android-001a-create-op-wrapper` sorted before `android-001-create-wrapper` and the test failed even though chezmoi's own byte-order sorting was correct

### Removed

- removed Cursor: deleted `dot_cursor/` (the `~/.cursor/mcp.json` modify script), `install_cursor_cli()` on Linux/WSL, the `Anysphere.Cursor` winget package on Windows, and the `.cursor` entries in `.chezmoiignore`, `dot_gitignore`, and `test-chezmoiignore.sh`
- removed Gemini CLI (`@google/gemini-cli`) from the Linux/WSL, Windows, and Android dependency installers, together with the Windows npm section that existed only to install it and the orphaned **Gemini API Key** entry in `.docs/mcp-1password-setup.md`
- removed the deprecated `github/gh-copilot` `gh` extension install (`install_github_copilot()`) from the Android dependency script, which GitHub deprecated in favor of the agentic GitHub Copilot CLI

## [0.14.4] - 2026-06-18

### Changed

- refreshed `CLAUDE.md` and `.github/copilot-instructions.md` to add the missing `workspaces` logging prefix (used by `dot_scripts/linux-engineering-workspace-aliases.sh`) to the documented prefix inventory

### Fixed

- fixed `is_wrapper()` idempotency check in `run_after_android-003-wrap-terra-clis.sh` to match only the current single-tool form (`exec termux-etc-seccomp`), replacing old wrappers that chain `sigsys_launcher termux-etc-seccomp` — the old chain is no longer needed because `termux-etc-seccomp` now handles SIGSYS suppression internally via a race-free TRACEME+blocking `waitpid` design

## [0.14.3] - 2026-06-09

### Changed

- refreshed `CLAUDE.md` and `.github/copilot-instructions.md` to add the missing `sync-repo` and `install-deps` logging prefixes to the documented prefix inventory

## [0.14.2] - 2026-05-19

### Changed

- refreshed `.github/copilot-instructions.md` to replace stale proot/Alpine references with `termux-etc-seccomp`, update Linux terraform/terragrunt to `terra`-based management, correct ruff and aisync installation methods, add missing `claude-wrapper` logging prefix, and add `android-patch-claude-code-tmpdir.sh` to `dot_scripts/` listing

## [0.14.1] - 2026-05-08

### Changed

- changed `install_terra` in `run_once_before_linux-002-install-dependencies.sh` to call `terra self-update --force` followed by `yes y | terra update` so terra itself, `terraform`, and `terragrunt` upgrade non-interactively when newer versions are detected (previously `terra update` only refreshed `terraform`/`terragrunt` and printed `WARN: A new version of terra is available`, leaving terra itself stuck on the installed version, and the y/N prompts blocked unattended runs; `yes` is used because the currently installed `terra update` binary exposes no auto-answer flag)
- hardened `install_krew` in `run_once_before_linux-002-install-dependencies.sh` with a new `krew_retry` helper that retries `kubectl krew upgrade`/`install` up to three times and treats persistent failures as non-fatal, so transient HTTP `500`s from the `kubernetes-sigs/krew-index` repository (e.g. `remote: Internal Server Error` during index fetch) no longer break `chezmoi apply`
- hardened `install_sdkman` in `run_once_before_linux-002-install-dependencies.sh` to recreate `$SDKMAN_DIR/tmp` before `sdk install` (preventing `curl: Failed to open .../*.headers.tmp` when SDKMAN's tmp directory has been cleared) and to run `sdk selfupdate force` so candidate metadata stays current
- updated `install_ggshield` in `run_once_before_linux-002-install-dependencies.sh` to run `python -m pipx upgrade ggshield` when ggshield is already present, so a new GitGuardian release no longer prints `A new version of ggshield (vX.Y.Z) has been released` on every commit hook invocation
- updated `install_terra` in `run_once_before_android-002-install-dependencies.sh.tmpl` to pipe `yes y` into `terra update` so the y/N prompts for newer `terraform`/`terragrunt` blobs auto-answer on Android (terra itself is built from source, so `terra self-update` is intentionally not invoked)
## [0.14.0] - 2026-05-03

### Added

- added `netcat-openbsd` to the Android `utilities` array in `run_once_before_android-002-install-dependencies.sh.tmpl` so the SSH `ProxyCommand` blocks in `dot_ssh/config.tmpl` (`nc -z -w 5 …` fallback to `ssh.github.com:443`/`altssh.gitlab.com:443`/`altssh.bitbucket.org:443`) work out of the box on Termux, where `nc` is otherwise unavailable
- added a shared `install_go_tool_from_source` helper in the Android dependency installer that clones a Go repo into `~/Development/<host>/<owner>/<repo>`, syncs to its default branch via `sync_repo_to_default`, and runs `make install`. Inline comment documents why source-build is mandatory on Android: pre-built `GOOS=linux` Go binaries open Linux-only paths (`/etc/resolv.conf`, `/etc/hosts`, `/etc/ssl/certs/...`, `/etc/passwd`) and use the `faccessat2(439)` syscall blocked by Android's seccomp policy, so they would otherwise need `termux-etc-seccomp` wrapping; building locally with the Termux `golang` apt package produces `GOOS=android` binaries that run unwrapped

### Changed

- changed `ruff` provisioning on both Android and Linux/WSL to drop the previous `pipx install ruff` route. On Android: added `"ruff"` to the `utilities` array in `run_once_before_android-002-install-dependencies.sh.tmpl` and removed `install_ruff()` and its call site, since Termux's apt repository ships the upstream Rust binary as a native `aarch64` package. On Linux/WSL: rewrote `install_ruff()` in `run_once_before_linux-002-install-dependencies.sh` to fetch and run Astral's official `https://astral.sh/ruff/install.sh` (Debian/Ubuntu apt only carries `ruff` on `sid`/`plucky` and at version `0.0.291+dfsg1-4` from Aug 2023, so apt isn't a viable cross-distro path). Motivation: the pipx route required a working Python toolchain and was fragile across pipx versions — pre-`0.15` pipx writes metadata that newer pipx refuses to manage, leaving an orphaned venv with no `~/.local/bin/ruff` shim and breaking `make lint-python` even though `ruff` was technically "installed". Migration: existing installs that already ran the dependency installer can `apt install ruff` (Termux) or `curl -fsSL https://astral.sh/ruff/install.sh | sh` (Linux/WSL) once; the broken pipx venv at `~/.local/pipx/venvs/ruff/` (or wherever pipx put it) can be removed with `rm -rf` or `python -m pipx uninstall ruff`
- changed Android `install_terra`, `install_dev_toolkit`, and `install_aisync` to all delegate to the new `install_go_tool_from_source` helper for one consistent source-build pattern. `install_terra` reverts to clone + `make install` (was briefly switched to `install.sh` in this same release cycle), `install_dev_toolkit` drops the `curl … install.sh | bash` fetch, and `install_aisync` drops `go install …@latest`
- changed Android SSH agent management in `dot_zshrc.tmpl` from the Oh My Zsh `ssh-agent` plugin to `keychain` (added to the Android `utilities` array in `run_once_before_android-002-install-dependencies.sh.tmpl`). The OMZ plugin spawns a per-session agent at a random socket path, which leaves child processes (Claude Code, tmux panes, IDE integrations) holding a dead `SSH_AUTH_SOCK` once the originating zsh exits — surfacing as "Couldn't get agent socket?" / "Connection refused" on every signed commit or `git push`. `keychain` runs a single long-lived agent across sessions and exposes a stable socket via `~/.keychain/<host>-sh`, so newly-spawned shells always inherit a live `SSH_AUTH_SOCK`. Caveat: already-running child processes keep whatever socket they inherited at fork time, so if `keychain` does have to restart a dead agent, those long-lived children still need to be restarted to pick up the new socket — the win is for shells started after the restart. Linux/WSL and Windows keep their existing setup; this change is Android-only. Migration: existing Termux installs that already ran `run_once_before_android-002-install-dependencies.sh.tmpl` will not auto-install `keychain` (`run_once_before_*` scripts don't rerun on subsequent `chezmoi apply`s); `dot_zshrc.tmpl` falls back to the OMZ `ssh-agent` plugin when `keychain` is missing so the agent keeps working unchanged. To opt in to keychain on an existing install, run `apt install keychain` once (or `rm ~/.config/chezmoi/scriptState/run_once_before_android-002-install-dependencies.sh.tmpl_*` then `chezmoi apply` to rerun the installer)
- changed Linux/WSL `install_aisync` to fetch the upstream `https://raw.githubusercontent.com/rios0rios0/aisync/main/install.sh` (mirroring `install_dev_toolkit`) instead of `go install`-ing from source — pre-built `GOOS=linux` Go binaries run natively under glibc with no `/etc/*` redirection needed, and this drops the requirement for a working `go` toolchain on the install host
- changed Linux/WSL to install `terra` (via the upstream `install.sh` from `rios0rios0/terra`) and let `terra update` provision `terraform`/`terragrunt`, replacing the standalone `install_terraform` (which added the HashiCorp apt repo + `apt install terraform`) and `install_terragrunt` (which `curl`-ed `terragrunt_linux_amd64` from a pinned Gruntwork release into `/usr/local/bin`). This brings Linux/WSL in line with Android (where `terra` has always been the only path) so per-project `terraform`/`terragrunt` versions are managed identically across platforms; on Linux the binaries `terra update` downloads run natively under glibc and need none of the `termux-etc-seccomp` wrapping that `run_after_android-003-wrap-terra-clis.sh` applies on Android

### Fixed

- fixed `install_termux_etc_redirect` in the Android dependency installer crashing with "There is no tracking information for the current branch" when the local clone was parked on a feature branch — extracted a `sync_repo_to_default` helper that fetches `origin`, resolves the upstream default branch via `refs/remotes/origin/HEAD` (with a `git remote set-head origin --auto` fallback and a final `main` fallback), checks it out, and rebases against `origin/<default>` before running the build/install step
- fixed `make test-template-render` failing on Termux with `fork/exec …/mock-op.sh: no such file or directory` — the fixture had a `#!/bin/bash` shebang that the kernel can't resolve on Termux (no `/bin/bash`, no `/usr/bin/env`). Rewrote `.github/ci/fixtures/mock-op.sh` to POSIX `sh` (`#!/bin/sh`, `[ ]` and `=` instead of `[[ ]]` and `==`) so it runs on Termux's `/bin/sh` (Android's mksh) and CI's Linux `/bin/sh -> dash` equally well
- fixed every zsh startup printing ` * Warning: --agents is deprecated, ignoring.` on Android by dropping `--agents ssh` from the `keychain --eval` invocation in `dot_zshrc.tmpl`. `keychain` `2.9.x` removed the flag — the default already targets `ssh-agent` and only adopts `gpg-agent` when `--ssh-allow-gpg`/`--ssh-spawn-gpg` is passed, so the flag was redundant and only produced noise on every new shell

## [0.13.0] - 2026-04-30

### Added

- added `export CLAUDE_UPDATE_CHANNEL="latest"` to the Android branch of `dot_zshrc.tmpl` so the wrapper's background updater tracks Anthropic's `latest` channel by default on Termux
- added `install_aisync()` to Linux/WSL and Android dependency installers — `go install`s [`rios0rios0/aisync`](https://github.com/rios0rios0/aisync) so the `aisync` binary is available out of the box; this is the tool that took over from the removed `run_after_*-install-ai-rules.*` scripts and is run by the user (e.g., `aisync init`, `aisync source add guide …`, `aisync pull`) to sync AI assistant rules into `~/.claude/`, `~/.cursor/`, etc.
- added `install_ruff()` to Linux/WSL and Android dependency installers — provisions `ruff` via `pipx` so `make lint-python` works locally without a manual `pip install ruff` step (CI already installs `ruff` per the `validate.yaml` workflow)
- added `patchelf` to the Android dependency list in `run_once_before_android-002-install-dependencies.sh.tmpl` so the new `claude` wrapper's auto-updater can `--set-interpreter` on freshly downloaded builds
- added `run_once_before_android-001e-create-claude-wrapper.sh` that generates `~/.local/bin/claude` for the Claude Code `linux-arm64-musl` build. The emitted wrapper exec's the newest installed version (an executable file named `~/.local/share/claude/versions/<X.Y.Z>`) through `termux-etc-mount`, drops the previously hand-edited hardcoded version pin, and fires a non-blocking, rate-limited (24h) background update check that downloads the latest `stable` build from Anthropic's GCS distribution, runs `patchelf --set-interpreter` against the local musl loader, atomically moves it into the versions dir, and prunes everything older than the newest three. The in-binary auto-updater stays disabled (`DISABLE_AUTOUPDATER=1`) because it cannot perform the `patchelf` step the kernel needs to resolve `PT_INTERP` on Termux. Knobs: `CLAUDE_UPDATE_CHANNEL`, `CLAUDE_NO_AUTO_UPDATE`, `CLAUDE_FORCE_VERSION`

### Changed

- changed `devforge` references to `dev-toolkit` to match the upstream rename — install scripts now define `install_dev_toolkit()` and download from `https://raw.githubusercontent.com/rios0rios0/dev-toolkit/main/install.sh` (GitHub auto-redirects the old URL, but new installs use the renamed repository)
- changed log tags and inline comments in `dot_zshrc.tmpl`, `dot_scripts/linux-engineering-version-manager.sh`, `CLAUDE.md`, and `.github/copilot-instructions.md` to use the new project name
- changed the chezmoi prefix listed in `CLAUDE.md` and `.github/copilot-instructions.md` from `devforge` to `dev-toolkit`

### Removed

- removed `run_after_linux-003-install-ai-rules.sh` and `run_after_android-002-install-ai-rules.sh.tmpl` since AI rules are now synced via `aisync` instead of being pulled from the guide repository at chezmoi-apply time
- removed the npm-based `install_claude_cli` from `run_once_before_android-002-install-dependencies.sh.tmpl` and its call site. The `@anthropic-ai/claude-code` npm package distributes the JavaScript build, but on Termux/Android the `linux-arm64-musl` binary is what runs through the new `claude` wrapper. First-time bootstrap (musl loader seed + initial `patchelf`) follows `examples/claude-code.md` in `rios0rios0/termux-etc-redirect`; subsequent updates flow through the wrapper's auto-updater

## [0.12.0] - 2026-04-28

### Added

- added `gist.github.com-{alias}` host blocks to `dot_ssh/config.tmpl` so Gist remotes work alongside GitHub aliases on every device — on Linux/Android the block uses gist's own `HostName gist.github.com` with a `ProxyCommand` (`nc -z -w 5`) that tries port 22 first and falls back to `ssh.github.com:443` when port 22 is blocked; on Windows (which lacks `nc` by default) it uses `HostName ssh.github.com` with `Port 443` directly
- added `gist.github.com` to the Windows `known_hosts` scanner so direct gist hosts are pre-trusted

### Changed

- changed `github.com-{alias}`, `gitlab.com-{alias}`, and `bitbucket.org-{alias}` blocks in `dot_ssh/config.tmpl` to the same dual-mode setup as gist: on Linux/Android, the natural `HostName` with a `ProxyCommand` (`nc -z -w 5`) that tries port 22 first and falls back to the provider's port-443 SSH endpoint (`ssh.github.com:443`, `altssh.gitlab.com:443`, `altssh.bitbucket.org:443`) only when port 22 is blocked; on Windows (which lacks `nc` by default), the alt-host with `Port 443` directly
- changed `run_once_after_windows-001-create-ssh-known-hosts.ps1` to also scan `ssh.github.com`, `altssh.gitlab.com`, and `altssh.bitbucket.org` on port 443, populating the host keys used by the new fallbacks
- refreshed `.github/copilot-instructions.md` to fix stale GVM version claim, update post-apply scripts list, correct `dot_zshenv` → `dot_zshenv.tmpl`, update `dot_scripts/` listing, and sync logging prefix list
- refreshed `CLAUDE.md` to fix `make sast` description (now includes semgrep), add `make test-modify-scripts` target, correct `dot_zshenv` → `dot_zshenv.tmpl`, and update logging prefix list

## [0.11.0] - 2026-04-24

### Added

- added `acli` (Atlassian CLI) install to Android/Termux via `install_acli` in `run_once_before_android-002-install-dependencies.sh.tmpl` (downloads `acli_linux_arm64.tar.gz` into `~/.local/bin/acli_linux_arm64`) plus `run_once_before_android-001d-create-acli-wrapper.sh` that generates a `termux-etc-seccomp` wrapper at `~/.local/bin/acli` so the Go-compiled binary survives Android's seccomp policy
- added `acli` (Atlassian CLI) install to Linux/WSL via `install_acli` in `run_once_before_linux-002-install-dependencies.sh` (downloads `acli_linux_amd64.tar.gz`/`acli_linux_arm64.tar.gz` from `acli.atlassian.com` and installs to `/usr/local/bin`)

## [0.10.1] - 2026-04-21

### Fixed

- fixed `terragrunt hcl format` and any other `terragrunt`/`terraform` call from `terra`, scripts, or non-aliased shells crashing with `SIGSYS` on Android/Termux — Go's `os/exec.LookPath` issues `faccessat2` which hits Android's seccomp trap before `termux-etc-seccomp`'s ptrace layer can rewrite it to `-ENOSYS` when the binary is invoked bare (the `terragruntw`/`terraformw` aliases only cover interactive shell use, not `exec.Command`); new `run_after_android-003-wrap-terra-clis.sh` idempotently renames `~/.local/bin/{terragrunt,terraform}` to `*_raw` and replaces them with shell wrappers that `exec termux-etc-seccomp` against the raw binary, and re-runs on every `chezmoi apply` so `terra update` overwrites are re-wrapped automatically

## [0.10.0] - 2026-04-20

### Added

- added `clang` to the Linux/WSL core requirements in `run_once_before_linux-002-install-dependencies.sh` so toolchains that prefer it over `gcc` (Go/Rust/C) have a compiler available

### Changed

- changed `install_gvm` in `run_once_before_linux-002-install-dependencies.sh` to resolve the latest stable Go version from `https://go.dev/VERSION?m=text` on every run instead of hardcoding `go1.25.5`

## [0.9.0] - 2026-04-19

### Added

- added `dot_gitmessage` (conventional-commits scaffold migrated from the legacy `WKSetup` repo) and wired `commit.template = ~/.gitmessage` in `dot_gitconfig.tmpl`
- added `rec` alias for `asciinema rec` in `dot_zshrc.tmpl` (matches the shorthand from the legacy `WKSetup` repo)
- added `run_after_linux-005-install-jetbrains-themes.sh` and `run_after_windows-004-install-jetbrains-themes.ps1` to fan the staged themes out into every detected JetBrains IDE config directory (`~/.config/JetBrains/*/` on Linux, `%APPDATA%\JetBrains\*\` on Windows) into `colors/`, `codestyles/`, and `materialCustomThemes/`
- added `send` zsh function in `dot_zshrc.tmpl` (Android/Termux-only) that uploads files and directories to the OneDrive `Downloads/` folder via rclone; directories preserve their basename in the destination, and the function guards against missing rclone or an unconfigured `onedrive:` remote
- added staged JetBrains theme assets under `dot_local/share/jetbrains-themes/` (`Darcula Coder.icls`, `Dark Coder.icls`, `Coder.xml` code style, `Dark Coder.xml` Material Theme UI variant) migrated from the legacy `WKSetup` repo
- set `AWS_CRT_BUILD_USE_SYSTEM_LIBCRYPTO=1 PIP_NO_BINARY=awscrt` on the Android/Termux AWS CLI v2 build so `awscrt` links against Termux's OpenSSL 3.x instead of its bundled libcrypto that still references the removed `FIPS_mode` symbol (fixes `ImportError: cannot locate symbol "FIPS_mode"` when loading `_awscrt.abi3.so`)

### Changed

- replaced the stale `PYTHONPATH=$TOOLS_DIR/asciinema python -m asciinema …` `record`/`play` aliases in `dot_zshrc.tmpl` with direct `asciinema rec` / `asciinema play` invocations (asciinema is now installed as a first-class dependency via `apt`/`pipx`)

### Fixed

- fixed `install_azure_cli` on Android/Termux failing to build `PyNaCl` (bundled libsodium `make` errors on Android); the `pip install azure-cli` call now runs with `SODIUM_INSTALL=system` so `PyNaCl` links against Termux's `libsodium` apt package instead of its bundled copy
- fixed `install_azure_cli` on Android/Termux failing with `platform android is not supported` when building `psutil`; the function now pre-installs a patched `psutil 7.2.2` (same `_common.py` one-liner used by `termux-packages` PR #28780 for the upcoming `python-psutil` port) so pip sees the constraint already satisfied when resolving the `azure-cli` dependency tree

## [0.8.0] - 2026-04-17

### Added

- added `dot_config/ggshield/auth_config.yaml.tmpl` rendering the ggshield auth config from 1Password item `Token: ggshield` (fields: `token`, `token name`, `workspace id`)
- added `ggshield` (GitGuardian CLI) installation to Linux dependencies via pipx
- added `kubectl krew upgrade` step to `install_krew` in `run_once_before_linux-002-install-dependencies.sh` so krew and its plugins auto-upgrade on every install run
- added `run_after_linux-004-install-ggshield-hook.sh` to (re)generate the shared ggshield hook script on every apply
- added `shellcheck` to Linux (`apt`), Android/Termux (`apt`) and Windows (`winget koalaman.shellcheck`) dependency installers so `make lint` works out of the box
- added AWS CLI v2 installation to Linux (official `awscli-exe-linux-${arch}.zip` bundle, idempotent via `--update` when `/usr/local/aws-cli` exists) and Android/Termux (source build from the `v2` branch of `aws/aws-cli`, since Termux's bionic libc can't run the glibc-linked official bundle); added `cmake` to Android/Termux deps for `awscrt` C-extension compilation; temporary source/build directories are cleaned up after install
- added global ggshield pre-commit hook on Linux via `core.hooksPath` in `dot_gitconfig.tmpl`, covering all existing and future repositories without per-repo setup
- added PostgreSQL client (`psql`) to Linux (`postgresql-client`) and Android/Termux (`postgresql`, which bundles server + client since Termux doesn't split them) dependency installers

### Changed

- changed 1Password organization from type-centric "Active *" notes to device-centric "Device: \<name\>" notes
- moved Docker registries from standalone "Active Docker Registries" note to per-device `docker:` entries in device notes
- refactored `linux-engineering-op-loader.sh` to read credentials and workspaces from device note fields instead of separate items in the Private vault
- refreshed encrypted `encrypted_dot_npmrc.age` with current home `~/.npmrc`
- updated CI test fixtures to match new device-centric 1Password structure

### Fixed

- fixed `apt install` batch failure on Android/Termux by removing `binutils` / `binutils-is-llvm` from the Android requirements; both conflict with `lld`/`llvm` (pulled in by `clang`), and `clang` + `lld` + `llvm` already provide `ld.lld` / `llvm-ar` / `llvm-nm` / `llvm-strip`, which is everything native pip wheels need
- fixed `dot_docker/config.json.tmpl` emitting an `identitytoken`-only entry with no `auth` (Docker requires both); template now defaults username to the ACR identity-token UUID and always emits `auth` alongside `identitytoken`
- fixed `dot_docker/config.json.tmpl` printing `%!s(<nil>)` when a Docker item lacks the `registry name` field; template now falls back to the 1Password item title
- fixed `install_azure_cli` on Android/Termux skipping installation forever when `~/.azure` existed but `azure-cli` wasn't installed (e.g., left over from a prior uninstall); guard now checks `pip show azure-cli`, matching the Linux installer
- fixed `linux-engineering-shell-credentials.sh` and `linux-engineering-workspace-aliases.sh` skipping the cache write when the env var or alias was already set, leaving `~/.cache/op-credentials.env` empty (deleted at end of script) and forcing every new shell to re-query 1Password; cache is now always written so subsequent shells short-circuit via the 24h TTL check

### Removed

- removed Azure Container Registry entries (`docker:Azure Container Registry (dev)` / `(prod)`) from device notes and archived the two backing 1Password items; ACR login now managed ad-hoc via `az acr login`

## [0.7.0] - 2026-04-14

### Added

- added `rclone` to Android/Termux dependencies for cloud storage sync (OneDrive, Google Drive, S3)
- added rclone OneDrive setup guide (`.docs/rclone-onedrive-setup.md`)

## [0.6.0] - 2026-04-03

### Added

- added [devforge](https://github.com/rios0rios0/devforge) (`dev` CLI) installation to Linux/WSL and Android dependency scripts

## [0.5.0] - 2026-04-01

### Added

- added beginner tmux tutorial for Termux (`docs/tmux-termux-tutorial.md`) covering sessions, windows, panes, and touchscreen-friendly workflows
- added mobile-friendly `tmux` configuration (`dot_tmux.conf`) with `Ctrl+a` prefix, mouse mode, and intuitive split keybindings optimized for Termux extra-keys

## [0.4.0] - 2026-03-31

### Added

- added `clang` dependency (for building `termux-etc-redirect`) to Android requirements alongside existing `proot` and `proot-distro`
- added `golangci-lint` wrapper using `termux-etc-seccomp` for running on Android/Termux

### Changed

- changed `install_wrapper()` to `install_termux_etc_redirect()` which clones and builds the `termux-etc-redirect` project
- changed `terraw`, `terraformw`, `terragruntw` aliases to use `termux-etc-seccomp` directly instead of `wrapper`
- replaced `proot-distro` Alpine wrapper with `termux-etc-seccomp` for running Go binaries (GitHub CLI, 1Password CLI, Terraform, Terragrunt, `kubectl`) natively on Termux
- simplified `gh` wrapper by removing GitHub token forwarding through `proot` (tokens are inherited naturally)
- simplified `op` wrapper by removing `--env` flag forwarding (environment variables are inherited naturally without `proot` boundary)

### Fixed

- fixed 1Password CLI "not owned by the current user" error under `termux-etc-seccomp` by setting `$USER` in the `op` wrapper (Go's `user.Current()` in `GOOS=linux` static binaries requires `$USER` when `/etc/passwd` is missing)

### Removed

- removed `configure_dns()` function (DNS configuration is now handled by `termux-etc-redirect`'s install script)
- removed `linux-engineering-git-clone-repos.sh` — migrated to devforge `dev repo clone`
- removed `proot-distro` Alpine distro setup (`install_wrapper` function with `/etc/profile` PATH patching)
- removed `proot` bind mounts and workspace remapping from the generic wrapper
- removed `proot`-specific environment variables (`PROOTNOCALL_VERIFY`, `PROOT_LINK2SYMLINK`, `PROOT_VERBOSE`)

## [0.3.1] - 2026-03-24

### Changed

- changed `.zshrc` to replace `_vm_use_go`, `_vm_use_node`, `_vm_use_python` calls with a single `dev-use` call after all version managers are sourced
- changed `linux-engineering-version-manager.sh` to only keep pyenv workarounds, added `dev-use` shell wrapper for `dev project use`

### Removed

- removed `linux-engineering-docker-aliases.sh` (`dip`, `dreset`) — migrated to devforge `dev docker ips` and `dev docker reset`
- removed `linux-engineering-git-sync-repos.sh` — migrated to [devforge](https://github.com/rios0rios0/devforge) `dev repo sync`
- removed version detection functions (`_vm_detect_and_use`, `_vm_extract_*`, `_vm_use_*`) — migrated to devforge `dev project use`
- updated Copilot instruction docs to stop listing `linux-engineering-docker-aliases.sh` as an available script

## [0.3.0] - 2026-03-22

### Added

- added `.chezmoiignore` platform logic tests validating file inclusion per OS (linux, windows, android)
- added `git-clone-repos` function that discovers remote repos from GitHub or Azure DevOps, clones missing ones using SSH aliases, and prompts to delete local repos no longer found on the remote
- added `replaceAllRegex` stub to Go template validator for chezmoi's regex replacement function
- added `tmux` to Android dependencies for session multiplexing under a single process tree
- added `UV_THREADPOOL_SIZE` and `MALLOC_ARENA_MAX` environment variables for Android performance tuning
- added Android OS-level optimization guide (battery, animations, RAM Plus, Termux:Boot) to `README.md`
- added CI/CD validation pipeline with GitHub Actions: shellcheck, Go template syntax validation, Python/PowerShell linting, YAML/JSON syntax checks, and gitleaks SAST
- added Go template syntax validator (`cmd/tmplcheck`) that parses all `.tmpl` files with sprig/chezmoi function stubs
- added Makefile with `lint`, `test`, and `sast` targets following the pipelines repo pattern
- added script dependency ordering tests verifying alphabetical sort matches execution requirements
- added template rendering tests with mock 1Password CLI returning deterministic fixtures
- added Termux performance documentation (Phantom Process Killer fix) to `README.md` and `CLAUDE.md`

### Changed

- extended `termux.properties` modify script to set `terminal-transcript-rows`, `bell-character`, and `terminal-cursor-blink-rate` for better performance

### Fixed

- made `sast` Makefile target self-contained instead of depending on external `common.mk` targets
- pinned yq (`v4.45.1`) and gitleaks (`v8.24.0`) to specific versions in CI workflow instead of fetching `releases/latest`

### Removed

- removed flawed cross-prefix comparison in script ordering test that compared `run_once_before` vs `run_after` filenames (chezmoi determines execution order by prefix type, not alphabetical sort)

## [0.2.1] - 2026-03-18

### Changed

- skipped GVM on Android/Termux because standard `linux/arm64` Go builds use `faccessat2` syscall blocked by Android's seccomp filter, causing `SIGSYS` crashes

## [0.2.0] - 2026-03-15

### Added

- added `.local/share` proot bind for persistent gh extensions, fonts, and zinit plugin data
- added GitHub Copilot CLI extension (`gh copilot`) installation to Android dependencies with best-effort authentication check

### Changed

- extracted `gh` CLI proot wrapper from install-dependencies script into its own `run_once_before` script
- split Android wrapper bootstrap into three single-responsibility scripts: generic proot wrapper (`001`), op wrapper (`001a`), and gh wrapper (`001b`)

## [0.1.0] - 2026-03-12

### Added

- added 1Password integration for MCP server credentials and API keys
- added `gh` CLI proot wrapper for Termux that forwards GitHub tokens (`GH_TOKEN`, `GITHUB_PERSONAL_ACCESS_TOKEN`, `GITHUB_TOKEN`) through proot-distro Alpine
- added a new feature to compress and watch many folders instead of just one folder
- added Android-compatible MCP configuration with npx alternatives to Docker-based servers
- added feature to handle SSH, PEM and GPG keys seamlessly with 1Password
- added feature to use 1Password and SSH keys to encrypt and decrypt files
- added Linux WSL features to handle Git and SSH configuration with 1Password 
- added Shell Script features to handle watching multiple files (and compressing them) for Kubernetes secrets
- added Windows feature to copy configuration inside `AppData` folder

### Changed

- added `[prefix]` logging to previously silent scripts: `clone-tools`, `ssh-known-hosts`, `configure-deps`, `kube-config`, `termux-config`, `fonts`
- added `set -euo pipefail` error handling to 5 scripts missing it: `linux-gpg-keys`, `extract-folders`, `clone-tools`, `configure-deps`, `export-key`
- added `warnf` progress logging to all 1Password template operations (`gitconfig`, `ssh-config`, `allowed-signers`, `authorized-keys`, `docker-config`, `wakatime`, `age-recipients`) showing item fetch, device match, and per-item progress
- converted MCP configuration from static JSON to Chezmoi template for cross-platform compatibility and secure credential management
- deduplicated MCP server merge scripts into a shared `lib-modify-mcp-servers.sh` chezmoi template
- deduplicated shell credentials and workspace aliases into a shared `linux-engineering-op-loader.sh` loader with structured logging
- documented 1Password template pattern (`onepassword` + `dict`/`set`) and logging convention in CLAUDE.md
- enhanced Android SSH script to export both private and public keys from 1Password, renamed from `run_after_android-001-create-ssh-private-keys.sh.tmpl` to `run_after_android-001-create-ssh-keys.sh.tmpl`
- improved logging across modify scripts with `[prefix]` tags for `mcp-servers`, `claude-trust`, `claude-settings`, `credentials`, `workspaces`, and `git-sync`
- moved `OP_SESSION_*` env var forwarding from shared `wrapper` into the `op` wrapper script
- moved script echo output from stdout to stderr in `android-ssh-keys`, `linux-gpg-keys`, `copy-appdata` to avoid mixing logs with generated content
- refactored shared proot `wrapper` to accept `--env` flags from tool wrappers instead of hardcoding tool-specific env var forwarding
- replaced `onepasswordRead` + `onepasswordItemFields` with single `onepassword` call per item across all templates, using `dict`/`set` to build local field maps — halves API calls per referenced item and fixes missing built-in fields (`public key`, `private key`)
- segregated MCP configurations into platform-specific files: `.cursor/mcp.json` for Linux (Docker-based) and `.config/mcphub/servers.json` for Android (npx-based), eliminating cross-platform conditional logic
- simplified 1Password calls by replacing list/join patterns with printf format for improved readability and consistency
- standardized bare `echo` messages with `[prefix]` format in `op-wrapper`, `extract-folders`, `export-key`
- standardized logging convention across 20 files with `[prefix]` format to stderr using `warnf` (templates), `echo >&2` (shell), and `Write-Host` (PowerShell)
- suppressed proot warnings on Android using `PROOT_VERBOSE=-1` and `--no-arch-warning` flags
- switched all "Active *" item lookups from REFERENCE field iteration to notes-based (`notesPlain`) filtering — reads item titles from notes, filters by device locally, and only fetches matching items by title (reduces API calls from N+1 to 2 per device-filtered loop)
- unified `deviceName` computation into `.chezmoi.yaml.tmpl` data section, removing duplication across 7 template files
- updated `linux-engineering-op-loader.sh` to use notes-based filtering with `--vault private` for title-based lookups

### Fixed

- fixed `gh` CLI failing DNS lookups in Termux by routing it through proot-distro Alpine (Go reads `/etc/resolv.conf` which doesn't exist in Termux)
- fixed `map has no entry for key "value"` crash in `dict`/`set` field loops by adding `hasKey` guard for 1Password fields without a value property
- fixed `onepasswordItemFields` not returning built-in SSH Key fields (`public key`, `private key`) — these are top-level detail fields not accessible via `onepasswordItemFields` which only reads section-level fields
- fixed `warnf` double newlines by removing explicit `\n` from format strings (chezmoi appends its own newline)
- fixed Unicode curly quotes (U+201C/U+201D) inadvertently introduced in 3 template files

