# Dotfiles Repository - Personal Configuration Management
Cross-platform dotfiles repository managed with [chezmoi](https://www.chezmoi.io/) for Kali Linux (WSL), Windows 11, and Android (Termux). Uses the 1Password CLI for secrets, which templates read when they render: the repository holds no ciphertext.

`AGENTS.md` is the fuller guide to this repository. Where this file disagrees with it or with the code, they are current and this file is stale.

## CI Validation Commands (`make`)

The "build" is `chezmoi apply`; there is no compilation step. Repo *changes* (templates, scripts, platform logic) are validated by a `Makefile`, which `.github/workflows/validate.yaml` runs on every PR. Run these locally before proposing edits — they are fast and need no 1Password login (a mock `op` backs the tests):

```bash
make lint    # shellcheck, Go template syntax, Python (ruff), PowerShell, YAML/JSON
make test    # every .github/ci/scripts/test-<name>.sh (bash) and test-<name>.ps1 (pwsh), against a mock op
make sast    # gitleaks + semgrep secret/code scanning
```

CI runs them as stages, in order, each starting only once the one before it has passed: code-check (`checks` and `style:lint`, which runs `make lint`), security (`sast:gitleaks`), tests (`test:all`, which runs `make test`) and, on pushes to `main`, delivery (`release`). Each task is one target and one script (`.github/ci/scripts/lint.sh`, `.github/ci/scripts/test.sh`); a new test is a new `.github/ci/scripts/test-<name>.sh` or `.ps1`, which `make test` finds by itself. See "The CI Pipeline (Linear Stages)" in `AGENTS.md`.

Run a single check directly, e.g. `make lint ONLY=shellcheck`, `make test ONLY=template-render`, `make test ONLY=local-llm`, `make test ONLY=tailscale`, `make test ONLY=remove-dependencies`, `make test ONLY=remove-dependencies-windows`, `make test ONLY=install-dependencies-windows`, `make test ONLY=shell-credentials`, `make test ONLY=nvm-resolution`. Several run as `make test ONLY="yq chlog"`; the test names are the script names in `.github/ci/scripts` without `test-`. The suite passes on Termux as well: a test that runs a script with a sandboxed `PATH` puts `$SYSTEM_PATH` (from `.github/ci/scripts/lib-system-path.sh`) behind its stubs, not `/usr/bin:/bin`, which on Android holds no bash (see the table under "Quality Commands" in `AGENTS.md`).

## Working Effectively

### Bootstrap and Apply Dotfiles Configuration
**CRITICAL**: This repository does NOT have a traditional "build" process. It applies configuration files across systems.

#### Linux/WSL Prerequisites and Installation
- Install prerequisites:
  ```bash
  sudo apt update
  sudo apt install -y git
  ```
- Install chezmoi and apply dotfiles:
  ```bash
  sh -c "$(curl -fsLS get.chezmoi.io/lb)" -- init --apply rios0rios0
  ```
- **TIMING**: Initial installation takes 15-45 minutes depending on dependencies. NEVER CANCEL - Set timeout to 60+ minutes.

#### Windows Prerequisites and Installation
- Install PowerShell 7:
  ```powershell
  winget install Microsoft.PowerShell
  ```
- Install basic dependencies:
  ```powershell
  winget install Git.Git
  winget install AgileBits.1Password.CLI
  ```
- Apply dotfiles:
  ```powershell
  Set-ExecutionPolicy RemoteSigned -Scope Process
  chezmoi init --apply rios0rios0
  ```

#### Android/Termux Installation
- Install from F-Droid (NOT Google Play Store):
  ```bash
  apt install git chezmoi
  chezmoi init --apply rios0rios0
  ```
- Android setup includes a `termux-etc-seccomp` wrapper for running pre-compiled Go binaries (1Password CLI, terraform, etc.) that cannot run natively on Termux.

### Dependency Installation Scripts
The repository includes comprehensive dependency installation scripts that run automatically during chezmoi application. Scripts are numbered to control execution order.

#### Script Execution Order

Scripts execute in this order per platform (numbers = execution priority):

| Order | Linux (WSL)                                            | Windows                          | Android (Termux)                       |
|-------|--------------------------------------------------------|----------------------------------|----------------------------------------|
| 001   | `create-op-wrapper.sh`                                 | `install-dependencies.ps1.tmpl`  | `create-wrapper.sh` → `001a-e` tool wrappers (`op`, `gh`, `golangci-lint`, `acli`, `claude`) |
| 002   | `install-dependencies.sh.tmpl` *(also baremetal variant)* | `configure-dependencies.ps1`     | `install-dependencies.sh.tmpl`         |
| 003   | `configure-dependencies.sh`                            | `install-fonts.ps1` *(run_before, every apply)* | `install-fonts.sh.tmpl` |
| 004   | `install-fonts.sh.tmpl`                                | —                                | —                                      |
| 005   | `export-private-key.sh.tmpl` *(run_before, every apply)* | `install-openssh.ps1.tmpl` *(run_onchange_before)* | —                              |
| 006   | `link-openssh.sh.tmpl` *(run_before, every apply; WSL only)* | —                            | —                                      |

On WSL, `run_before_linux-000-enable-wsl-systemd.sh.tmpl` runs ahead of all of them while systemd is off: it sets `systemd=true` under `[boot]` in `/etc/wsl.conf` and says to restart WSL, and renders to nothing once systemd is PID 1. The `run_onchange_` installers that call `systemctl` (`008` bridge, `009` Ollama, `013` OmniRoute backups, `018` home-secrets backups, `020` home-secrets sync, and `010` Tailscale on bare metal, since WSL's tailnet client is Windows') render whether systemd was running into a comment, so the first apply after the restart runs them again; see "systemd on WSL" in `AGENTS.md`.

After all `run_once_before_*` scripts, `run_once_after_*` scripts execute once, then `run_after_*` scripts execute on every `chezmoi apply`. `run_onchange_after_*-remove-dependencies.*` scripts (Linux `006`, Windows `005`, Android `004`) re-run whenever their tombstone list changes. `run_onchange_after_linux-007-setup-sentry-cli.sh.tmpl` and `run_onchange_after_android-006-setup-sentry-cli.sh.tmpl` raise a CLI older than `0.47.0`, the floor `sentry-ds` needs, with `sentry cli upgrade` (`SENTRY_CLI_MIN_VERSION` in `.chezmoitemplates/lib-sentry-cli.sh`; they fail until it holds), then run `sentry cli setup --no-modify-path` (zsh completion into `~/.local/share/zsh/site-functions`, agent skill into `~/.claude/skills/sentry-cli/`) after the managed files, so the CLI finds the `fpath` line `dot_zshrc.tmpl` renders as an absolute path and does not append its own to `~/.zshrc`. `run_onchange_after_linux-011-setup-chrome.sh` installs Google Chrome from Google's apt repository (key pinned by fingerprint, trusted for that repository only) for the Chrome DevTools MCP server. `run_onchange_after_linux-012-setup-claude-lsp.sh` installs the pinned language servers (`gopls` into `~/.local/bin`; `typescript-language-server`, `typescript` 6.x and `pyright` through npm into `~/.local/share/claude-lsp`, the two servers linked from `~/.local/bin`) and the official `gopls-lsp`, `typescript-lsp` and `pyright-lsp` plugins that start them, at user scope; see "Claude Code Language Servers" in `AGENTS.md`.

On Android the tool wrappers **must** be `run_once_before` scripts (not chezmoi-managed files under `dot_local/bin/`): the install-dependencies script calls `op`/`gh` during setup, before chezmoi applies managed files. Order: `001-create-wrapper` (generic `termux-etc-seccomp` wrapper) → `001a` `op` → `001b` `gh` → `001c` `golangci-lint` → `001d` `acli` → `001e` `claude` → `002-install-dependencies`. `001e` also writes `~/.local/bin/claude-zsh`, the `CLAUDE_CODE_SHELL` launcher that restores the parked `LD_PRELOAD` before each of Claude Code's tool-call shells starts, so npm-installed CLIs (`sentry`, any `#!/usr/bin/env node` bin) can be exec'd directly from tool calls. See the `LD_PRELOAD` contract in `AGENTS.md`.

#### Linux Dependencies (`.chezmoiscripts/run_once_before_linux-002-install-dependencies.sh.tmpl`)
- **TIMING**: Takes 45-90 minutes to complete. NEVER CANCEL - Set timeout to 120+ minutes.
- Installs system packages: git, curl, zip/unzip, age, gpg, zsh, eza, sqlite3, gcc, make, etc.
- Installs development tools via dedicated functions:
  - **Shared with Android** via `.chezmoitemplates/lib-install-deps.sh` (`command_exists`, Oh My Zsh, SDKMAN, NVM, the Fly.io CLI, the Sentry CLI, the Neon CLI, and the `run_remote_installer` download-then-run helper) — the `{{ template }}` include is the only reason this installer is a `.sh.tmpl`
  - **Oh My Zsh** — default Zsh framework, installed `--unattended` through `run_remote_installer`; the login shell is switched with `usermod` right after, only when the install succeeded
  - **GVM** — Go version manager (resolves and installs the latest stable Go version)
  - **kubectl** (v1.32 channel) + **krew** (with `ctx` and `ns` plugins)
  - **terra** (Terraform + Terragrunt version manager via upstream install script, same as Android)
  - **TFLint** — the linter `make lint` runs in the Terraform repositories, which terra does not fetch: a pinned release zip, checked against its SHA-256, into `~/.local/bin`, at the version and digests the pipelines repository's `pinned-versions.sh` gives CI. `tflint --version` also asks GitHub for the latest release, so `install_tflint` runs its version checks with `TFLINT_DISABLE_VERSION_CHECK=1`
  - **SDKMAN** — Java/Gradle ecosystem (installs latest Java and Gradle)
  - **NVM** (v0.40.2) — Node.js version manager (installs LTS, upgrades npm to its latest with `nvm install-latest-npm`, + corepack)
  - **Pyenv** — Python version manager (installs Python 3.13.2)
  - **Flutter** — the current stable SDK from the official tarball (resolved from Flutter's releases manifest, SHA-256 verified) under `~/.local/share/flutter`, with `flutter` and `dart` linked into `~/.local/bin`; `flutter upgrade` moves an installed SDK forward
  - **bun** — the runtime the `ocode` fork build uses, via `bun.sh/install` run with `SHELL` empty so its shell detection cannot append a PATH line to an rc file chezmoi owns; the `~/.bun/bin` block lives in `dot_zshenv.tmpl`. The build itself installs and builds with the bun the fork checkout pins (`packageManager`), downloading that version into `~/.cache/ocode-bun/<version>/` (verified against the release's `SHASUMS256.txt`) when this one differs
  - **Claude Code** — Anthropic's native build from `claude.ai/install.sh`, behind `~/.local/bin/claude`, which updates itself; not the npm package, whose postinstall npm 12 blocks (its `npm_global` tombstone is in the Linux removal script)
  - **Sentry CLI** (`sentry` npm package from `getsentry/cli`, through the shared `install_sentry_cli`; the official `cli.sentry.dev/install` script is not used because its Bun-compiled glibc binary cannot run on Termux, and npm gives both platforms the same JavaScript bundle; completions and the agent skill come from `run_onchange_after_linux-007-setup-sentry-cli.sh.tmpl`)
  - **Neon CLI** (`neon` npm package from `neondatabase/neon-pkgs`, through the shared `install_neon_cli`; fresh installs take `neon`, not the legacy `neonctl` compatibility shim, and the plain JavaScript bundle needs no wrapper on Termux — its `--keyring` native addon has no android-arm64 build and the CLI falls back to file-based credentials)
  - **GitHub CLI** (gh, via apt repository)
  - **Azure CLI** and **OCI CLI** (via pipx through `install_pipx_app`, one venv each; see "One Interpreter Per Python CLI" in `AGENTS.md`)
  - **doctl** (DigitalOcean's CLI) — a pinned release tarball, checked against its SHA-256, into `~/.local/bin`. `doctl version` also asks GitHub for the latest release with no timeout of its own, so `install_doctl` bounds each version check with `timeout`; Oh My Zsh's `doctl` plugin writes the zsh completion
  - **ggshield** (GitGuardian CLI, via pipx) — installs a global pre-commit hook script at `~/.local/share/ggshield/git-hooks/pre-commit`; `core.hooksPath` in `~/.gitconfig` points all repos there, and gitleaks does the hook's scan while the workspace has no GitGuardian calls left (see "The Pre-Commit Secret Scan" in `AGENTS.md`)
  - **ruff** (Python linter, via Astral install script) — `make lint ONLY=python` runs it over any `PYEOF` heredoc in a `modify_*` file (none at present: the JSON merges are modify-templates)
  - **yq** (mikefarah's, the one `make lint ONLY=syntax` and CI call as `yq eval`) — a pinned release binary, checked against its SHA-256, into `~/.local/bin`. Kali's apt `yq` is a different tool (kislyuk's Python wrapper around jq, with no `eval`) and is tombstoned; `install_yq` checks `~/.local/bin/yq`'s version rather than `command -v yq`, which would find the apt one and skip the install
  - **aisync** ([`rios0rios0/aisync`](https://github.com/rios0rios0/aisync), via upstream install script, then `aisync self-update --force` on every installer run, as terra) — syncs AI assistant rules/agents/skills into `~/.claude/` and other AI assistant home directories; replaces the legacy `run_after_*-install-ai-rules.*` scripts. `run_after_linux-014-sync-aifiles.sh.tmpl` (and `run_after_android-008` on Termux) clones the private aifiles repository and pulls it after every apply -- pull only, never prompting, never failing the apply; on a device's first sync aifiles' copy wins after a backup to `$TMPDIR`. Never run a bare `aisync init` (it generates a new key) or `aisync source add` (it rewrites aifiles' committed `config.yaml`)
  - **ccswitch** ([`rios0rios0/ccswitch`](https://github.com/rios0rios0/ccswitch), Linux/WSL only) — monitors Claude Code usage and rotates between enrolled backup accounts when limits are exhausted; `dot_zshrc.tmpl` starts its monitor daemon and both `claude`/`claudex` run `ccswitch ensure` before launch
  - **Speedtest CLI** (Ookla, via packagecloud)
  - **SoX** (`sox` + `libsox-fmt-pulse`) — provides `rec`/`play` so Claude Code voice input (push-to-talk) can record through WSLg's PulseAudio server; the ALSA/`arecord` path can never work on WSL, which exposes no `/dev/snd`, and `sox` needs `libsox-fmt-pulse` to reach the WSLg socket. Do **not** alias `rec`/`play` in `dot_zshrc.tmpl` — both are SoX binaries; asciinema uses the non-conflicting `record`/`replay` pair to avoid shadowing them
- Each tool installation can take 5-15 minutes individually
- **Critical**: Script requires internet access for downloading tools

#### Linux Baremetal Dependencies (`.chezmoiscripts/run_once_before_linux-002-install-dependencies(baremetal).sh`)
- Only runs on native Linux (skips automatically on WSL and Android)
- Installs GUI/desktop applications: barrier, bleachbit, GIMP, Octave, scrcpy, VLC, pdftk
- Installs Genymotion Android emulator

#### Linux Configuration (`.chezmoiscripts/run_once_before_linux-003-configure-dependencies.sh`)
- Creates `~/.local/bin/bat` symlink (workaround for Debian's `batcat` naming)

#### Android Dependencies (`.chezmoiscripts/run_once_before_android-002-install-dependencies.sh.tmpl`)
- **TIMING**: Takes 45-90 minutes. NEVER CANCEL.
- Runs `termux-setup-storage` and `termux-change-repo` first (both interactive) so storage is available and a reachable package mirror is selected before any `apt` call
- Installs Termux packages: git, curl, age, eza, sqlite, vim, neovim, zsh, proot, proot-distro, etc.
- Sets up `termux-etc-seccomp` wrapper for running pre-compiled Go binaries natively
- Installs: Oh My Zsh, GVM, terra (custom wrapper for terraform/terragrunt), kubectl (ARM64), SDKMAN, NVM, pyenv, Termux's `dart` package, Flutter (a pinned community `.deb` under `$PREFIX/opt/flutter`, fronted by bash wrappers in `~/.local/bin` — unverified on a device)
- Oh My Zsh, SDKMAN, NVM, the Fly.io CLI, the Sentry CLI and the Neon CLI come from the shared `.chezmoitemplates/lib-install-deps.sh`; the login shell is switched with Termux's `chsh -s zsh` right after Oh My Zsh (only when its install succeeded), and NVM is skipped in favour of the native `nodejs` package when `npm` is already present
- Installs: Claude CLI, Sentry CLI (`sentry` npm package through the shared `install_sentry_cli`; the plain JavaScript bundle needs no wrapper under Termux's native Node), Neon CLI (`neon` npm package through the shared `install_neon_cli`; file-based credentials under Termux's native Node, its keyring addon has no android build), 1Password CLI (ARM64 binary), GitHub CLI, Azure CLI (via pip), ruff (via apt), aisync (source build)
- Configures NeoVim with AstroVim template (`~/.config/nvim`)
- Configures Termux DNS (8.8.8.8, 8.8.4.4, 1.1.1.1)

#### Windows Dependencies (`.chezmoiscripts/run_once_before_windows-001-install-dependencies.ps1.tmpl`)
- **TIMING**: Takes 30-60 minutes to complete. NEVER CANCEL - Set timeout to 90+ minutes.
- Uses winget with exact package IDs: `winget list --id <id> --exact` decides what is already installed, `msstore:<id>` entries come from the Microsoft Store source (Spotify), and a failed install is reported as a WARN and listed at the end
- Installs: 1Password + CLI, age, Git, Oh My Posh, PowerShell 7, WSL, Windows Terminal
- Installs hardware tools: CPU-Z ROG, AIDA64 Extreme, Logitech G HUB, PassMark PerformanceTest
- Installs utilities: SumatraPDF, GIMP, Notepad++, Spotify (Microsoft Store edition), etc.
- Installs RustDesk outside winget (its publisher had it removed from winget): `Install-RustDesk` downloads the pinned MSI from the GitHub release, installs it only after its SHA-256 and its `PURSLANE` Authenticode signer check out, and skips machines where RustDesk is already installed
- Installs PowerPanel Business (Local) on the one device `.chezmoidata/ups.yaml` names, the only reason this script is a template: `Install-PowerPanelBusiness` downloads the pinned installer, checks its SHA-256 and its `Cyber Power Systems, Inc.` Authenticode signer, runs it silently and elevated with `installModule=local`, and goes by `PowerPanel Business Service`, which also skips a machine that has it
- Installs Armoury Crate on every device, last: `Install-ArmouryCrate` skips a machine with the `B9ECED6F.ArmouryCrate` MSIX and otherwise runs `Asus.ArmouryCrate` with `--override "-silent"`, since `winget list` never finds it and ASUS's tool reads the manifest's `/SILENT` as "ask interactively"; its service finishes the install in the background
- Installs development: Docker Desktop, ExpressVPN, Azure Storage Explorer, Lens, OpenVPN Connect, ripgrep
- Installs gaming: Steam, Epic Games, EA Desktop, GOG Galaxy

#### Windows Configuration (`.chezmoiscripts/run_once_before_windows-002-configure-dependencies.ps1`)
- Installs/updates Kali Linux WSL distro and sets it as default
- Asks whether to move `kali-linux` and Docker Desktop's disks off the system drive to `<drive>:\wsl` on the roomiest other internal NTFS/ReFS drive (never a USB one), and moves them on a yes: Kali with `wsl --manage --move`, Docker's data disk by copying it and pointing `CustomWslDistroDir` at it, Docker Desktop stopped and WSL shut down meanwhile; a Docker Desktop that never started only gets the location. `make test ONLY=configure-dependencies-windows` covers it (see "WSL Disks Off the System Drive" in `AGENTS.md`)

#### Font Installation
- All platforms install MesloLGS NF (for Powerlevel10k) and Nerd Fonts (FiraCode, Meslo)
- Linux: `run_once_before_linux-004-install-fonts.sh.tmpl` → installs to `~/.fonts`
- Windows: `run_before_windows-003-install-fonts.ps1` → installs for the current user (`%LOCALAPPDATA%\Microsoft\Windows\Fonts`, `HKCU` entries, no admin), before every apply where a family is missing
- Android: `run_once_before_android-003-install-fonts.sh.tmpl`
- Shared font library: `.chezmoitemplates/lib-install-fonts.sh`

#### Post-Quantum SSH (Windows and WSL)
- Windows: `run_onchange_before_windows-005-install-openssh.ps1.tmpl` installs Win32-OpenSSH `10.4.0.0p1-Preview` for the user in `%LOCALAPPDATA%\Programs\OpenSSH`, from its portable ZIP (never the MSI, which starts the `ssh-agent` service on 1Password's pipe, adds `sshd` with a firewall rule and changes the machine's `PATH`): the ZIP's and `ssh.exe`'s SHA-256 are pinned in its header, `ssh.exe` and `ssh-add.exe` must be signed by `Microsoft Corporation`, an install whose `ssh.exe` has the pinned digest is left alone, and anything else is replaced whole by renaming, so an `ssh.exe` in use fails the upgrade with the old install intact. Any failure exits 1, which stops the apply before a file is written; the next apply tries again
- `dot_gitconfig.tmpl` points Windows' `core.sshCommand` at that `ssh.exe` (single-quoted when the path holds a space), and `dot_config/powershell/profile.ps1` puts its folder first on PowerShell 7's `PATH`
- WSL: `run_before_linux-006-link-openssh.sh.tmpl` links `~/.local/bin/ssh.exe` and `ssh-add.exe` to it on every apply (`%LOCALAPPDATA%` through `cmd.exe` and `wslpath`), warning and changing nothing until Windows has installed it; chezmoi manages neither link
- `dot_ssh/config.tmpl` gives the GitHub, gist, GitLab and Bitbucket hosts `KexAlgorithms -*curve25519*,ecdh-*,diffie-hellman-*`, a removal list that leaves only the post-quantum exchanges, so Windows' own OpenSSH 9.5 fails them rather than falling back; never a list naming `mlkem768x25519-sha256`, which 9.5 rejects with the whole file, and never on Azure DevOps or the PEM hosts. `make test ONLY="openssh install-openssh-windows"` covers it (see "Post-Quantum SSH" in `AGENTS.md`)

#### Private Key Export
- Linux: `run_before_linux-005-export-private-key.sh.tmpl` — before every apply, writes each key `.chezmoidata/age-keys.yaml` names when its file is missing or holds another key: the aisync key to `~/.config/aisync/key.txt` (another key there is renamed to `key.txt.old-<UTC time>` and kept, never overwritten), and on WSL the OmniRoute and home-secrets backup keys to `~/.ssh/omniroute-backup-key` and `~/.ssh/secrets-backup-key` (see "Age Keys" in `AGENTS.md`)
- Windows: none. Its one key was the chezmoi key, retired with the ciphertext it decrypted (see "No Ciphertext in the Repository" in `AGENTS.md`)
- Android: no export script; the aisync hook carries the aisync key, rendered from chezmoi's own 1Password session

#### Post-Apply Scripts (`run_once_after_*` and `run_after_*`)
- `run_once_after_linux-002-clone-pentesting-tools.sh` — clones pentesting tools (VHostScan, dirsearch, StegCracker, stegbrute) to `~/Development/Tools/`
- `run_once_after_windows-001-create-ssh-known-hosts.ps1` — adds the keys `~/.ssh/known_hosts` lacks for GitHub, GitLab, Azure DevOps, Bitbucket and their port-443 endpoints, keeping every other host's (avoids the SSH freeze in WSL, whose `ssh.exe` reads the same file)
- `run_after_linux-004-install-ggshield-hook.sh` — (re)generates the ggshield global pre-commit hook script and adds the part that has gitleaks scan while no GitGuardian calls are left; idempotent
- `run_after_linux-005-install-jetbrains-themes.sh` — fans staged JetBrains themes into detected IDE config directories
- `run_after_windows-001-create-ssh-public-keys.ps1.tmpl` — writes SSH public key files from 1Password (device note, `ssh:` entries), each `~\.ssh\<name>.ssh.pub` for the title `ssh:<name>`, named through `.chezmoitemplates/lib-key-file.tmpl`, the decision the SSH config shares, and saved through `.chezmoitemplates/lib-key-writer.ps1`: the key and one LF newline reach PowerShell as base64, so nothing in a key is code, and are written through .NET (no BOM, no CRLF, Windows PowerShell 5.1 included) only when the file holds something else
- `run_after_windows-002-create-ssh-pems.ps1.tmpl` — writes SSH PEM files on Windows (device note, `pem:` entries), each `~\.ssh\<name>.pem` for the title `pem:<name>`, with `.pem` added only when the name does not already end in it, the file the SSH config's `IdentityFile` names: both read it from `.chezmoitemplates/lib-key-file.tmpl`, which builds on `lib-pem-file-name.tmpl` and `lib-item-file-name.tmpl`. The key is the item's notes without its code block's backticks and blank lines, saved like the public keys through `.chezmoitemplates/lib-key-writer.ps1`; an empty key is skipped with a warning, and no path holds a title's `pem:`, which Windows would read as an alternate data stream
- `run_after_windows-003-copy-app-data-files.ps1.tmpl` — copies files from `AppData/` in the repo to `~\AppData\` on Windows (directory names use `+` as wildcard for version-specific paths)
- `run_after_windows-004-add-powershell-to-path.ps1` — adds PowerShell 7's folder to the user's `PATH` (`HKCU`, no elevation) when no folder on the machine's or the user's `PATH` holds `pwsh.exe`, which Windows Terminal's PowerShell profile starts by name; every apply (see "PowerShell 7 on PATH" in `AGENTS.md`)
- `run_after_android-001-create-ssh-keys.sh.tmpl` — writes SSH private/public key files from 1Password (device note, `ssh:` entries), each `~/.ssh/<name>.ssh` for the title `ssh:<name>` and its `.pub`, named through `.chezmoitemplates/lib-key-file.tmpl` and saved through `.chezmoitemplates/lib-key-writer.sh`, as the PEM writer saves its keys: only when the file holds something else, through a temporary file renamed into place, the private key 600 and the public key 644 in a 700 `~/.ssh`
- `run_after_android-003-wrap-terra-clis.sh` — wraps terraform/terragrunt binaries with `termux-etc-seccomp` to avoid SIGSYS on Android
- `run_after_android-005-prune-tmp-modcache.sh` — chmods and sweeps any Go module cache left under `$TMPDIR` (undeletable `0400`/`0500` entries there crash Termux with an `OutOfMemoryError` on exit; `dot_zshenv.tmpl` also pins `GOMODCACHE` to `$HOME/go/pkg/mod` to prevent it, and on Android exports `GOFLAGS=-modcacherw` so the cache's entries, and any copy of them in a scratchpad, stay deletable)
- `run_after_android-007-build-claude-exec-shim.sh` — compiles `~/.local/bin/claude-exec-shim` with `clang`, the argv[0]-preserving launcher that `dot_zshenv.tmpl` points `$CLAUDE_CODE_EXECPATH` at so Claude Code's `grep`/`find` wrapper functions can run the musl binary without `LD_PRELOAD`. Skipped when the binary is already newer than its source; warns and exits 0 when no compiler is installed yet
- `run_after_android-013-create-ssh-pems.sh.tmpl` — writes the SSH PEM files on Android (device note, `pem:` entries), each `~/.ssh/<name>.pem` for the title `pem:<name>`, with `.pem` added only when the name does not already end in it, the file the SSH config's `IdentityFile` names: like the Windows writer, it reads it from `.chezmoitemplates/lib-key-file.tmpl` and each line through `.chezmoitemplates/lib-note-line.tmpl`. Through `.chezmoitemplates/lib-key-writer.sh`, a key is written only when its file holds another, through a temporary file renamed into place, 600 in a 700 `~/.ssh`; a note that lists no PEM key it can save renders no script, which chezmoi never runs
- `run_after_android-012-patch-musl-loader.sh` — makes `~/.local/musl-loader/lib/ld-musl-aarch64.so.1` ignore `LD_PRELOAD` (one byte: `LD_PRELOAD` becomes `LD_PRELOA=`), so Claude Code's `grep`/`find` functions can run the musl binary however the shell snapshot names it; patches a copy, renames it in, checks the newest Claude version through it and restores the original if that fails; every apply, silent once patched (see "The fix that holds for both bodies" in `AGENTS.md`)

#### Manual Validation After Installation
- Verify shell configuration: `zsh --version` (Linux/Android) or `pwsh --version` (Windows)
- Test Oh My Zsh/p10k theme: Open new terminal and verify Powerlevel10k prompt appears
- Test chezmoi: `chezmoi status` should show managed files
- Verify 1Password CLI: `op --version` (requires authentication setup first)
- **No ciphertext**: `make test ONLY=no-ciphertext` passes, and `~/.ssh/chezmoi` no longer exists
- **Script permissions**: Ensure `.chezmoiscripts/*.sh` files are executable

## Core Repository Structure

### Repository Files and Structure
- `dot_*` files: Managed dotfiles (become `.filename` in home directory)
- `dot_*.tmpl`: Template files processed by chezmoi (e.g., `dot_zshrc.tmpl` → `~/.zshrc`)
- `private_*.tmpl` that read 1Password: a file that holds a secret, rendered from the 1Password items the device note lists for it (`docker:`, `npm:`, `aws:`, `azure-sp:`), the template carrying the file's layout; never encrypted, since the repository holds no ciphertext (see "No Ciphertext in the Repository" in `AGENTS.md`)
- `.chezmoi.yaml.tmpl`: Main chezmoi config — sets the platform-specific `op` command path and `data.deviceName`, and no encryption. Only `chezmoi init` re-renders it, so `.chezmoiscripts/run_before_000-verify-chezmoi-config.tmpl` stops an apply whose config predates a data key; add every new `data:` key to that guard
- `.chezmoiignore`: Platform-conditional file exclusion (uses Go templates with `.chezmoi.os`)
- `.chezmoiremove`: Target paths deleted from the home directory on every apply (see "Removing a Dependency")
- `.chezmoiscripts/`: Automated setup and configuration scripts (numbered for execution order)
- `.chezmoitemplates/`: Shared template fragments (the `lib-*` libraries, `allowed-signers.tmpl`, `username.tmpl`, and `home-agents.md`, the agent guide written to `~/AGENTS.md`)
- `AGENTS.md`: Instructions for agents working on this repository; `.chezmoiignore` keeps it out of every home folder. `~/AGENTS.md` is a different file, the home guide, rendered per platform from `.chezmoitemplates/home-agents.md` by `run_onchange_after_linux-019`, `run_onchange_after_android-011` and `run_onchange_after_windows-006`; OpenCode and Claude Code both read it (`dot_claude/modify_settings.json` sets Claude Code to read `AGENTS.md` beside `CLAUDE.md`), and it is the only home-level instruction file: `.chezmoiremove` deletes aisync's `~/.claude/CLAUDE.md` and `~/.config/opencode/AGENTS.md` (see "The Home AGENTS.md" in `AGENTS.md`)
- `dot_local/bin/`: Executable user commands deployed through chezmoi (platform-filtered by `.chezmoiignore`)
- `AppData/`: Windows-specific app config files: those under a folder whose name holds `+` are copied by `run_after_windows-003-copy-app-data-files.ps1.tmpl`, and the others are chezmoi's own targets (Docker Desktop's settings, the 1Password SSH agent's config)

### Key Managed Files
- `dot_zshrc.tmpl` → `~/.zshrc`: Zsh configuration with ZINIT plugins, version managers, aliases; on Linux/WSL also keeps the [`ccswitch`](https://github.com/rios0rios0/ccswitch) monitor daemon alive and wraps `claude` to rotate between backup Claude accounts when usage limits are exhausted
- `dot_zshenv.tmpl` → `~/.zshenv`: PATH setup for all Zsh invocations (critical for IDE integration)
- `dot_gitconfig.tmpl` → `~/.gitconfig`: Git config with 1Password SSH signing, per-device keys, and each workspace's identity: an `includeIf "gitdir:..."` of `~/.config/git/identities/<alias>` for every `ws:<alias>` named after an `ssh:` entry's alias, and on WSL and Android one of `~/.config/git/remotes/<alias>`, deepest workspace first, whose `url.<base>.insteadOf` rewrites send a remote on a provider's own SSH host through that key's `<host>-<alias>` SSH host, all written by `run_after_linux-003`/`run_after_android-002-write-git-identities` (see "Git Identities per Workspace" in `AGENTS.md`; `make test ONLY=git-identities`)
- `dot_p10k.zsh` → `~/.p10k.zsh`: Powerlevel10k theme configuration
- `dot_oh-my-posh.json` → `~/.oh-my-posh.json`: Oh My Posh theme (Windows only), loaded by `~/.config/powershell/profile.ps1`
- `dot_config/powershell/profile.ps1` → `~/.config/powershell/profile.ps1`: PowerShell 7's profile (Windows only), kept in the user folder because PowerShell's own profile path is in Documents, which OneDrive moves; Windows Terminal's PowerShell profile dot-sources it (`pwsh.exe -NoExit -Command`), and `run_after_windows-004-add-powershell-to-path.ps1` keeps a folder holding `pwsh.exe` on `PATH` for it
- `modify_dot_wslconfig` → `~/.wslconfig` (Windows only): merges `.chezmoidata/wsl.yaml`'s WSL settings (gradual memory reclaim, sparse VHDs, keep WSL running) into the file the WSL Settings app writes, keeping every other line
- `AppData/Roaming/Docker/modify_settings-store.json` → `%APPDATA%\Docker\settings-store.json` (Windows only): merges `.chezmoidata/docker-desktop.yaml` into Docker Desktop's settings -- the WSL integration for `kali-linux`, and the start at sign-in -- keeping every other key; Docker Desktop reads it at its next start. See "Docker Desktop Settings" in `AGENTS.md`
- `AppData/Local/1Password/config/ssh/agent.toml.tmpl` → `%LOCALAPPDATA%\1Password\config\ssh\agent.toml` (Windows only): the 1Password SSH agent's own config, the SSH Key items of the device note's `ssh:` lines by ID, in its order, so the agent offers the device's keys alone, to Windows and WSL alike; nothing when the note lists none the agent can offer, so no file and the agent's default (see "The 1Password Agent Offers the Device's Keys Alone (Windows)" in `AGENTS.md`)
- `run_after_{linux-016,android-009}-login-atuin.sh.tmpl` and `run_after_{linux-017,android-010}-import-atuin-history.sh.tmpl`: log a device's Atuin client in with the account in the 1Password item `Atuin` when it has no session (on Termux, writing Atuin's key file first, which Atuin cannot create there: atuinsh/atuin#4329), then, once logged in, import its zsh-histdb history once and sync it until a sync succeeds (two markers in `~/.atuin/data/`); see "Shell History (Atuin)" in `AGENTS.md`
- `dot_config/atuin/config.toml.tmpl` → `~/.config/atuin/config.toml` (Linux and Android): Atuin's client settings from `.chezmoidata/atuin.yaml`, with `secrets_filter` on and a `history_filter` from `.chezmoidata/shell-history.yaml`, whose list `dot_zshrc.tmpl`'s `zshaddhistory` hook also keeps out of `~/.zsh_history`: commands whose password, token or key sits in an option, a header, an assignment or a URL. See "Shell History (Atuin)", 18, in `AGENTS.md` (`make test ONLY=shell-history`)
- `dot_aws/` → `~/.aws/credentials` and `~/.aws/config`, and `dot_azure/` → `~/.azure/service_principal_entries.json` (Windows only): a profile for each `aws:` item and a service principal login for each `azure-sp:` item the device note lists, no file when it lists none. `~/.aws/config` comes from `dot_aws/modify_config`, a modify-template that marks the sections it writes and keeps the profiles the AWS CLI adds itself (`aws login`, `aws configure sso`), so a device that lists none keeps a config holding those; `~/.aws/credentials` is the template's alone, so a key goes into an item, never into the file (see "No Ciphertext in the Repository", 8, in `AGENTS.md`). chezmoi leaves `~/.azure/azureProfile.json` to the Azure CLI, which rewrites it
- `private_dot_npmrc.tmpl` → `~/.npmrc` (Linux only): a registry for each `npm:` item the device note lists; one without a scope replaces registry.npmjs.org, which a device that lists none gets alone. `~/.npmrc.2` is no longer managed
- `modify_dot_claude.json` → `~/.claude.json`: MCP servers for Claude Code on Linux and Android (Context7 over HTTP on both, Chrome DevTools on Linux; servers it no longer manages are deleted from existing files through a per-platform retired list); a modify-template, see "MCP Servers" in `AGENTS.md`. Windows gets no `~/.claude.json`: Claude Code is not installed there
- `dot_config/mcphub/modify_servers.json` → `~/.config/mcphub/servers.json`: MCP servers for mcphub (Android only; same list and merge as `~/.claude.json`, from `.chezmoitemplates/lib-modify-mcp-servers.tmpl`)
- `dot_claude/modify_settings.json` → `~/.claude/settings.json`: on Linux, Claude Code's look (`dark-ansi` theme, fullscreen renderer, status line) from `.chezmoitemplates/lib-claude-look.tmpl` and `env.CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` at `32`, merged key by key into `env`; on Android, permission rules and `effortLevel`. A modify-template; see "Claude Code Look" in `AGENTS.md`
- `dot_claude/executable_statusline-command.sh` → `~/.claude/statusline-command.sh`: the two-line status line styled after p10k, run by Claude Code (Linux only)
- `dot_config/nvim/` → `~/.config/nvim/`: NeoVim config (Android only, AstroVim-based)
- `dot_config/systemd/user/ssh-agent-bridge.socket` + `ssh-agent-bridge@.service` → `~/.config/systemd/user/`: WSL-only SSH agent bridge (see below)
- `.chezmoiscripts/run_before_linux-000-enable-wsl-systemd.sh.tmpl`: turns systemd on in `/etc/wsl.conf` on a WSL distribution that boots without it (Kali's image ships no such file), merging into the existing file through `sudo`; renders to nothing once systemd is PID 1
- `dot_config/systemd/user/ollama.service.tmpl` → `~/.config/systemd/user/ollama.service`: the local model server (Ollama), one of OmniRoute's providers, as a user unit on Linux with an NVIDIA driver; its model, context window (`contextTokens`, rendered as `OLLAMA_CONTEXT_LENGTH`), KV cache type and keep-alive come from `.chezmoidata/local-llm.yaml` through `.chezmoitemplates/lib-local-llm.tmpl`, and `run_onchange_after_linux-009-setup-ollama.sh.tmpl` installs the binary and restarts the unit when it changes. See "Local Model Server (Ollama)" in `AGENTS.md`
- `dot_config/opencode/opencode.json.tmpl` → `~/.config/opencode/opencode.json`: OpenCode's global config, with OmniRoute (`local-services/omniroute/`, run from the checkout) as the primary provider at `.chezmoidata/omniroute.yaml`'s `baseUrl` and `omniroute/auto/coding` as the default model; the key is read at load time as `{env:OMNIROUTE_API_KEY}`, which the credential loader exports from the `cred:OMNIROUTE_API_KEY` field. The CLI that reads it is `ocode`, the fork build `run_after_linux-006-build-ocode.sh` installs into `~/.local/bin/ocode` (Linux only). See "OpenCode V2 Through OmniRoute" in `AGENTS.md`
- `dot_local/bin/executable_tailscale-up.tmpl` → `~/.local/bin/tailscale-up`: renders per kind of machine. On bare metal it logs the machine in to the tailnet (waiting for the browser), sets `--operator=$USER` and `--accept-dns=false`, and shares the local model's server with `tailscale serve`; `tailscale-up --no-login` is the quiet pass every interactive zsh runs. On WSL the client is Windows', logged in through its app: it shares the server through Windows' `tailscale serve`, and `--no-login` is what the apply runs. `run_onchange_after_linux-010-setup-tailscale.sh.tmpl` installs `tailscaled` on bare metal and only runs that pass on WSL; see "Tailscale" in `AGENTS.md`
- `dot_local/bin/executable_tailscale` → `~/.local/bin/tailscale` (WSL only): a wrapper for Windows' `tailscale.exe`, so `tailscale status` and `tailscale-up` reach Windows' client under the usual name
- `dot_scripts/` → `~/.scripts/`: User utility scripts

### Scripts and Automation
- `.chezmoiscripts/`: All automated setup scripts
- `dot_scripts/`: User scripts deployed to `~/.scripts/`:
  - `linux-engineering-version-manager.sh`: Pyenv workarounds and `dev-use` shell wrapper for `dev project use`
  - `linux-engineering-detect-kube-config-files.sh`: Builds `KUBECONFIG` from `~/.kube/config` first, then every `*.yml`/`*.yaml` in `~/.kube/config-files/` sorted by name, so the default context does not depend on directory order
  - `linux-engineering-op-loader.sh`: Centralized 1Password credential and workspace loader with 24h TTL cache, plus the prune helpers that remove entries deleted from the device note. **Invariants when editing:** (1) never prune on a failed fetch — a locked vault, missing `op`/`jq`, and a deleted field all look identical, so `_op_load_references` returns non-zero and callers must leave the environment untouched, or a brief outage would unset every credential; (2) `reload-credentials` bypasses the TTL with `_OP_RELOAD=1` rather than deleting the caches, because the fetch reads the outgoing cache to recognise credentials it exported; (3) the `dot_zshenv.tmpl` prune runs on every shell, so it stays guarded on a changed manifest (Termux's phantom-process budget makes forks costly). `make test ONLY=shell-credentials` covers all of this
  - `linux-engineering-shell-credentials.sh`: Exports `cred:` fields from 1Password device note as env vars, records the names in the `_OP_CRED_NAMES` manifest, and unsets ones a later successful load no longer returns
  - `linux-engineering-workspace-aliases.sh`: Creates shell aliases from `ws:` fields on 1Password device note, records `_OP_WS_NAMES`, and removes ones a later successful load no longer returns
  - `android-patch-claude-code-tmpdir.sh`: Patches Claude Code for Termux compatibility (replaces hardcoded `/tmp` paths, symlinks system ripgrep)

### SSH Agent Bridge (WSL Only)

On WSL the SSH keys live in 1Password on the Windows side. The `ssh` → `ssh.exe` wrapper in
`~/.local/bin` reaches them by **executing a Windows binary** (Win32-OpenSSH 10.4's, linked beside
it; see "Post-Quantum SSH" above); commit signing goes through the bridge below
(`gpg.ssh.program = ssh-keygen`, which takes the signature from the agent).

That leaves out any program doing SSH *itself* rather than shelling out to `ssh` — go-git
(AutoBump), Go's `x/crypto/ssh`, libgit2. They dial an `AF_UNIX` socket and speak the agent
protocol, never execute a binary (so `core.sshCommand` is not consulted), and cannot dial the
Windows named pipe the agent listens on. Symptom: signing and `git push` work, one tool reports
no usable SSH credential.

`ssh-agent-bridge.socket` listens on `~/.ssh/agent.sock` and hands each connection to
`ssh-agent-bridge@.service`, which runs npiperelay against `\\.\pipe\openssh-ssh-agent`.
`Accept=yes` gives listen + fork-per-connection + stdio handover natively, which is why no
`socat` and no shell-spawned daemon are needed.

**When editing:** (1) the `.chezmoiignore` gate is on `.chezmoi.kernel`, not `.chezmoi.os` —
`linux` alone does not separate WSL from bare metal, and `test-chezmoiignore.sh` substitutes a
literal kernel so both branches are assertable on any host; (2) `SSH_AUTH_SOCK` is exported from
`dot_zshenv.tmpl`, because the consumers are non-interactive shells that never read `.zshrc`, and
only the pointer belongs there — systemd binds the socket at login, so spawning a relay from the
profile would start one per shell; (3) the installer is `run_onchange_after_`, since machines
that predate it already ran every `run_once_` script; (4) the npiperelay download is checksum-pinned
and refuses to install on a mismatch. Verify with `/usr/bin/ssh-add -l` — the bare `ssh-add` is the
`.exe` wrapper and proves nothing about the bridge. Requires systemd, which `run_before_linux-000-enable-wsl-systemd.sh.tmpl` turns on in `/etc/wsl.conf`; the installer runs again by itself on the first apply after WSL restarts with it (see "systemd on WSL" in `AGENTS.md`).

### Platform Matrix

| Aspect           | Linux (WSL/Kali)                        | Windows 11                          | Android (Termux)                        |
|------------------|-----------------------------------------|-------------------------------------|-----------------------------------------|
| Shell            | Zsh + Oh My Zsh + Powerlevel10k         | PowerShell + Oh My Posh             | Zsh + Oh My Zsh + Powerlevel10k         |
| Prompt theme     | Powerlevel10k (`~/.p10k.zsh`)           | Oh My Posh (`~/.oh-my-posh.json`)   | Powerlevel10k (`~/.p10k.zsh`)           |
| Script extension | `.sh`                                   | `.ps1`                              | `.sh`                                   |
| Editor           | (any)                                   | Notepad++                           | NeoVim (AstroVim, `~/.config/nvim/`)    |
| MCP config       | `~/.claude.json` (Context7, Chrome DevTools) | N/A (no Claude Code)           | `~/.claude.json`, `~/.config/mcphub/servers.json` (Context7) |
| Terraform        | `terra` (same as Android)               | N/A                                 | `termux-etc-seccomp` wrapper (`terra`)  |
| 1Password CLI    | `~/.local/bin/op` wrapper → `op.exe`, retried when the app turns a call away | Native `op.exe`, run by chezmoi itself (one approval per apply), `OP_ACCOUNT` from chezmoi's `env` | `~/.local/bin/op` → `termux-etc-seccomp` binary |
| Docker           | Native                                  | Docker Desktop                      | N/A                                     |
| SSH client       | Win32-OpenSSH 10.4's `ssh.exe`, linked into `~/.local/bin` | Win32-OpenSSH 10.4, `%LOCALAPPDATA%\Programs\OpenSSH` | Termux's OpenSSH |
| Age keys         | `~/.config/aisync/key.txt`; on WSL also the backup keys in `~/.ssh` | None                | `~/.config/aisync/key.txt`, from the aisync hook |

## Validation Scenarios

### Essential Validation Steps
On a machine where the dotfiles are applied (with a 1Password session and the installed tools), these checks confirm a change end to end. A repository change in CI or a sandbox is validated by the `make` targets above instead.

1. **Configuration Application Test**:
   ```bash
   chezmoi status  # Should show managed files
   chezmoi diff    # Show pending changes
   chezmoi apply --dry-run  # Test without applying
   ```

2. **Shell Configuration Test**:
   - Start new shell session
   - Verify Powerlevel10k prompt appears correctly (Linux/Android)
   - Test aliases: `ll`, `la` (should use eza with icons)
   - Verify PATH includes custom scripts: `echo $PATH`

3. **Secrets Test**:
   ```bash
   make test ONLY=no-ciphertext  # the repository holds no ciphertext
   test ! -e ~/.ssh/chezmoi && echo "No chezmoi key" || echo "The retired chezmoi key is still here: run chezmoi apply"
   ```

4. **Cross-platform Validation**:
   - Linux: Verify Zsh + Powerlevel10k configuration
   - Windows: Verify PowerShell profile and Oh My Posh theme
   - Android: Verify NeoVim and `termux-etc-seccomp` wrapper work
   - Test Windows Terminal settings on Windows

5. **Development Tools Test** (after dependency installation):
   ```bash
   # Verify key tools are installed
   kubectl version --client
   terraform version
   go version
   node --version
   python --version
   ```

### Complete End-to-End Validation Scenario
**After fresh installation, verify the complete workflow**:

1. **Environment Setup Test**:
   ```bash
   # Check shell is properly configured
   echo $SHELL  # Should show zsh path on Linux/Android
   which zsh    # Should find zsh executable
   
   # Verify custom PATH additions
   echo $PATH | grep -q ".local/bin" && echo "Custom PATH configured" || echo "PATH issue"
   ```

2. **Configuration Files Test**:
   ```bash
   # Check dotfiles are properly linked/copied
   ls -la ~/.zshrc ~/.zshenv ~/.gitconfig
   
   # Verify templates were processed correctly
   grep -q "LOCAL_ROOT" ~/.zshrc && echo "Template processed" || echo "Template issue"
   ```

3. **Secrets Test**:
   ```bash
   # A template that reads a 1Password item renders (Linux; ~/.aws/credentials on Windows)
   chezmoi cat ~/.config/ggshield/auth_config.yaml > /dev/null && echo "1Password reads work" || echo "1Password read failed"
   ```

4. **Development Environment Test**:
   ```bash
   # Test key development tools
   kubectl version --client 2>/dev/null && echo "kubectl works" || echo "kubectl not available"
   terraform version 2>/dev/null && echo "terraform works" || echo "terraform not available"
   ```

5. **Shell Integration Test**:
   ```bash
   # Test aliases and functions work
   type ll >/dev/null 2>&1 && echo "Aliases configured" || echo "Aliases missing"
   
   # Test version manager auto-switching (run inside a Go project)
   # Should automatically switch Go version when go.mod is detected
   ```

## Common Tasks and Troubleshooting

### Adding New Configuration Files
1. Add file to repository as `dot_filename` or `dot_filename.tmpl`
2. Test with: `chezmoi add ~/.filename`
3. Apply changes: `chezmoi apply`
4. **Always verify**: Check file appears correctly in home directory
5. Update `.chezmoiignore` if the file should be excluded on certain platforms

### Removing a Dependency
This repository is a sync, not a bootstrapper. Deleting an `install_*()` function only stops *new* machines from installing the tool — machines that already ran the installer keep it forever, because chezmoi has no concept of packages and no history of the source state.

1. Delete the `install_*()` function (or package-list entry) from the platform's `run_once_before_*-install-dependencies.*` script
2. Add a `"<strategy>:<target>"` tombstone to `.chezmoiscripts/run_onchange_after_<platform>-*-remove-dependencies.*` for **every** platform that installed it, commenting the pull request that removed it (a commit hash from the feature branch changes when the branch is rebased)
3. Add any orphaned config directory to `.chezmoiremove`
4. Run `make test ONLY=remove-dependencies`, and `make test ONLY=remove-dependencies-windows` for the Windows script (needs `pwsh`)

Strategies: `apt`, `gh_extension`, `npm_global`, `path`, `pipx` (Linux/Android, defined in `.chezmoitemplates/lib-remove-dependencies.sh`); `npm_global`, `path`, `winget` (Windows, inline). `remove_path` refuses targets outside `$HOME` — never widen that guard, these scripts run unattended.

See `.docs/dependency-lifecycle.md` for the rationale and why Nix/home-manager was rejected.

### Installing a Python CLI (Linux/WSL)
Use `install_pipx_app <package> <binary> [pip-dists...]`, never a bare `pip install` (`install_ggshield` is
the one deliberate exception — it calls `python -m pipx install`/`upgrade` directly because it was never
pip-installed and re-upgrades on every apply). pip resolves each
command against only that command's dependency graph, so two applications in one interpreter share a
dependency namespace and the second install silently moves a pin the first one needs — that is how
`pip install oci-cli` pushed `cryptography` past the `<49` bound azure-cli's `msal` declares. Do not
answer such a collision with a pin; one venv per application removes the cause. `install_pipx_app`
also verifies the entry point resolves into the pipx venv (pipx will not overwrite a command it does
not own, and says so as a *note*, not a failure), treats an unreadable pipx layout and a failed
`pip uninstall` as failures rather than warnings, and runs `pyenv rehash` after dropping the old copy,
because `$PYENV_ROOT/shims` precedes `~/.local/bin` on PATH. Remove only the distribution that owns the
console scripts; the rest of the old dependency tree stays as orphans. Call verified installers through
`verify` so a `return 1` reaches the script's exit status — there is no `set -e`. Android still uses `pip install` — its
`crc32c`/`psutil`/PyNaCl build workarounds live in the shared environment. See "One Interpreter Per
Python CLI" in `AGENTS.md`.

### Installing a CLI from npm
Global npm packages live inside the *active* Node version's tree, so anything `npm install -g` places
disappears from PATH when NVM moves to a new LTS major, with no error anywhere. Two rules follow:
`install_nvm` carries every global package of the version it leaves into a new LTS, one
`npm install -g --ignore-scripts` per package, naming each one that does not come across; that fails
the run once, a marker in `$NVM_DIR` makes the next run retry it, and a retry that fails too only
warns, and
`dot_zshenv.tmpl` must resolve NVM's `default` alias chain to the same version the real `nvm` would —
"newest installed" is wrong on any machine that also has a non-LTS Current release. Verify the binary
is on PATH after installing rather than trusting the exit status. `make test ONLY=nvm-resolution` covers the
resolver; see "NVM Resolution Must Agree With NVM" in `AGENTS.md`.

### Go in Every Shell (GVM)
`dot_zshenv.tmpl` follows gvm rather than choosing a Go of its own: a shell that inherited gvm's
selection (`gvm_go_name`, from `gvm use` or the default gvm's loader restores in every interactive
shell) keeps that version and its pkgset, and only a shell that inherited none gets the newest
installed Go. It never exports `GOROOT`, and unsets an inherited one that is not the root of the
`go` it puts first, the pairing that fails builds with
`compile: version "goX" does not match go tool version "goY"`. A `go install`ed tool lands in one
version's pkgset, so a CLI meant for every shell goes into `~/.local/bin`, as `gopls` and `chlog` do.
`make test ONLY=gvm-resolution` covers it; see "Go Resolution Must Agree With GVM" in `AGENTS.md`.

### Adding a Secret
Every token lives in 1Password as fields; the repository holds only the files' layouts (see "No Ciphertext in the Repository" in `AGENTS.md`).
1. A credential a config file needs is one item per registry, profile or account in the `Private` vault, titled `<type>:<context>@<target>` (see "Item names" in `AGENTS.md`) and listed by that title on the note of each device that needs it; the file's template iterates over them at render time (`docker:`, `npm:`, `aws:`, `azure-sp:`), through `.chezmoitemplates/lib-device-items.tmpl`, and skips an incomplete item with a warning
2. A value only a shell needs is a `cred:NAME` field on the device note, which the credential loader exports at runtime
3. Never a whole file in 1Password. Profile names, feed URLs and organisation names are item fields, never repository content, and item titles appear only on device notes: the repository uses generic names
4. Give `.github/ci/fixtures/mock-op.sh` the items, with `fixture-<what>-placeholder` values, list them on the fixture device note, and check the render byte for byte in `make test ONLY=template-render`
5. **Never** `chezmoi add --encrypt`: the repository is public, and `make test ONLY=no-ciphertext` fails any ciphertext

### Debugging Installation Issues
- Check chezmoi status: `chezmoi doctor`
- View verbose output: `chezmoi apply --verbose`
- Check script execution: Look for logs in `/tmp/` during installation
- **SSH Issues**: Windows pre-populates known_hosts via `run_once_after_windows-001-create-ssh-known-hosts.ps1`. For Linux, run `ssh -o StrictHostKeyChecking=accept-new git@github.com` manually.

### Known Limitations and Workarounds
1. **WSL SSH Issues**: Git may freeze with SSH against unknown hosts — Windows script pre-populates known_hosts to prevent this. `no matching key exchange method found` from GitHub, GitLab or Bitbucket means Windows' own OpenSSH 9.5 ran: apply on Windows, then on WSL, so `~/.local/bin/ssh.exe` links to Win32-OpenSSH 10.4
2. **Windows Path Limits**: 256 character limitation when using WSL interoperability
3. **1Password Calls**: Each device has a single "Device: \<deviceName\>" note. The `notesPlain` field lists references to external items (`ssh:`, `pem:`, `docker:`, `npm:`, `aws:`, `azure-sp:`) fetched from the `Private` vault; a `gpg:` line names nothing any more, since the dotfiles import no GPG key, and is warned about until it goes. Credentials (`cred:`) and workspaces (`ws:`) are stored as fields directly on the device note — no separate items needed. Templates fetch this one note (cached by chezmoi across all template files) and filter by type prefix
4. **Internet Required**: All installations require internet access for downloads
5. **Android NVM/Go**: Native Termux packages are used when GVM build fails due to DNS issues in Termux

## Time Expectations
- **Full fresh installation**: 60-120 minutes
- **Dependency installation only**: 45-90 minutes (Linux), 30-60 minutes (Windows)
- **Configuration application**: 2-5 minutes
- **Individual tool installations**: 5-15 minutes each

**CRITICAL**: NEVER CANCEL long-running installations. Set appropriate timeouts:
- Use 120+ minute timeouts for full installations
- Use 60+ minute timeouts for dependency scripts
- Use 30+ minute timeouts for individual tool installations

## Repository-specific Commands

### Frequent Operations
```bash
# Check what files are managed
chezmoi managed

# See what would change
chezmoi diff

# Apply configuration changes
chezmoi apply

# Update repository
chezmoi update

# Edit configuration file
chezmoi edit ~/.zshrc

# Add new file to management
chezmoi add ~/.new-config-file

# Re-execute a run_once script (delete its hash to force re-run)
chezmoi state delete-bucket --bucket=scriptState
```

### Template Processing
- Template files use Go template syntax
- Variables available: `.chezmoi.os`, `.chezmoi.arch`, `.chezmoi.hostname`, `.chezmoi.homeDir`
- `.chezmoi.kernel` — used to detect WSL (contains `"microsoft"` string on WSL)
- `onepassword` — fetch full item by name/UUID (preferred — returns `.title` + `.fields`)
- `onepasswordRead` — fetch a single scalar field by `op://` URI (use only for simple direct reads)
- Test templates: `chezmoi execute-template < template-file`

### 1Password Template Pattern
Each device has a single **"Device: \<deviceName\>"** Secure Note in the `personal` vault. The note combines two storage mechanisms:
- **`notesPlain`**: the titles of external items, one a line, each `<type>:<context>@<target>` (`ssh:`, `pem:`, `docker:`, `npm:`, `aws:`, `azure-sp:`), fetched from the `Private` vault; a line of the old shape, `<type>:<context>@<target>.<type>`, still names the item `<context>@<target>.<type>`, and `run_after_zz-warn-old-item-names.tmpl` warns about it once an apply, as it does about each `gpg:` line, which names nothing since the dotfiles import no GPG key (see "Item names" and "No GPG keys" in `AGENTS.md`)
- **Custom fields**: credential (`cred:NAME`, concealed) and workspace (`ws:NAME`, text) values stored directly on the note

Templates fetch this note (cached by chezmoi), read each line through `.chezmoitemplates/lib-note-line.tmpl` and filter by its type, and name a file after a title only through `.chezmoitemplates/lib-item-file-name.tmpl`, which drops the title's `<type>:` (Windows reads a `:` in a path as a stream); every SSH and PEM key writer skips, with a warning, a key `.chezmoitemplates/lib-key-file.tmpl` gives a reason to skip -- a file name `.chezmoitemplates/lib-unsafe-file-name.tmpl` refuses (a `:`, a `/`, a `\`, a character no Windows file name may hold, a `${`), no key, a key holding the Android writers' here-document end -- and the SSH config leaves out its hosts, writing each `%` of a name `%%`. Runtime shell scripts use the `op-loader` to read `cred:` and `ws:` field values directly from the device note — no separate items in the `Private` vault are fetched for these types. Templates read the `ws:` fields too: a workspace named after an `ssh:` entry's `ssh alias` commits and signs as that identity (`.chezmoitemplates/lib-git-identities.tmpl`).

**Device-note pattern with type filtering** (every call takes its account from `lib-onepassword.tmpl`, never `"my"`; see "1Password CLI Retry" in `AGENTS.md`):
```go
{{- $op := includeTemplate "lib-onepassword.tmpl" . | fromJson -}}
{{- $deviceNotes := "" -}}
{{- range (onepassword (printf "Device: %s" $deviceName) "personal" $op.account).fields -}}
  {{- if and (eq .label "notesPlain") (hasKey . "value") -}}
    {{- $deviceNotes = .value -}}
  {{- end -}}
{{- end -}}
{{- range splitList "\n" $deviceNotes -}}
  {{- $line := includeTemplate "lib-note-line.tmpl" . | fromJson -}}
  {{- if eq $line.type "ssh" -}}
    {{- $item := onepassword $line.title "Private" $op.account -}}
    {{- $f := dict -}}
    {{- range $item.fields -}}
      {{- if hasKey . "value" -}}
        {{- $_ := set $f .label .value -}}
      {{- end -}}
    {{- end -}}
    {{- $val := index $f "field name" -}}
    {{- $file := includeTemplate "lib-item-file-name.tmpl" (dict "type" "ssh" "title" $item.title) | trim -}}
```

**Always guard with `hasKey . "value"`** — some 1Password fields lack a `value` property.

**Do not use `onepasswordItemFields`** — it only returns section-level fields and misses built-in properties like `"public key"` and `"private key"` on SSH Key items. The `onepassword` + `dict`/`set` pattern accesses all fields and chezmoi caches the underlying `op item get` call across all template files automatically.

### Logging Convention
All scripts and templates use a standardized `[prefix]` logging format to stderr:

```
[prefix] message              # informational (default)
[prefix] WARN: message        # non-fatal issues, skips
[prefix] ERROR: message       # fatal issues before exit
```

| Channel | How |
|---------|-----|
| Templates (`.tmpl`) | `warnf "[prefix] message"` — writes to stderr during rendering (do NOT add `\n`, chezmoi appends its own newline) |
| Shell scripts (`.sh`) | `echo "[prefix] message" >&2` |
| PowerShell (`.ps1`) | `Write-Host "[prefix] message"` |
| Modify-templates (JSON `modify_*`) | `warnf "[prefix] message"`, only when the file actually changes |

Each script or template uses one prefix of its own; grep for `[<prefix>]` before choosing a new one (the full list is under "Logging Convention" in `AGENTS.md`).

## Security
- No ciphertext in the repository: every secret is a 1Password field that a template reads when it renders; age keys encrypt only the backups and aifiles, which live outside it (see "No Ciphertext in the Repository" and "Age Keys" in `AGENTS.md`)
- 1Password integration: Uses `op` CLI; Linux/WSL wraps `op.exe` via `~/.local/bin/op`; Android wraps the ARM64 binary (`op_linux_arm64`) via `termux-etc-seccomp` running natively (no proot boundary)
- SSH commit signing: `ssh-keygen` with the agent on WSL (through the SSH agent bridge) and Android; 1Password's `op-ssh-sign.exe` on Windows, found on `PATH` (the Microsoft Store build's alias) before the Program Files default; `op-ssh-sign` on bare-metal Linux
- Git signing keys: Read per-device from 1Password "Device: \<deviceName\>" note (`ssh:` entries), matched by device hostname
- **Never commit**: Raw sensitive files or ciphertext — always 1Password references

### Expected Successful Operation

**A successful dotfiles installation should result in**:

1. **Shell Experience**:
   - Powerlevel10k themed terminal prompt (Linux/Android) or Oh My Posh (Windows)
   - Enhanced `ls` command using `eza` with colors and icons
   - Custom aliases: `ll`, `la`, `lp`, `lt`, `t` (eza variants), `k` (kubectl), etc.
   - Properly configured PATH with `~/.local/bin` and all version manager bins

2. **Configuration Files**:
   - `~/.zshrc` (Linux/Android) or PowerShell profile (Windows) with custom settings
   - `~/.zshenv` (Linux/Android) for IDE-compatible PATH setup
   - `~/.gitconfig` with per-device SSH signing via 1Password
   - `~/.claude.json` (Linux/Android), plus `~/.config/mcphub/servers.json` on Android, with MCP servers

3. **Development Environment**:
   - kubectl, terraform, terragrunt available in PATH
   - Go (GVM), Node.js (NVM), Python (pyenv), Java (SDKMAN), Rust (Cargo) via version managers
   - Version managers auto-switch based on project files (`go.mod`, `.nvmrc`, `pyproject.toml`)
   - Docker via dev-toolkit (`dev docker ips`, `dev docker reset`) and Kubernetes shortcuts configured

4. **Security Setup**:
   - `~/.aws` and `~/.azure` on Windows and `~/.npmrc` on Linux rendered from the items the device note lists, and no `~/.ssh/chezmoi`
   - 1Password CLI integration for secrets management
   - SSH keys deployed from 1Password per device

**Failure Indicators**:
- Plain, unstyled terminal prompts
- Missing command aliases or PATH issues
- Chezmoi errors about 1Password not signed in
- Tools like kubectl, terraform not found in PATH
- SSH signing failures or `op` wrapper not found

<!-- chlog:start -->
## Changelog (chlog) — MANDATORY

If the repository you are working in uses chlog (a `.chlog.yaml` or `.chlog.yml`
config file, or a `.changes/` directory, exists at the project root), the
following is binding and ALWAYS applies: whenever you make ANY change, you MUST
create a changelog fragment as part of the same change — automatically, without
being asked, before committing.

- Do NOT edit CHANGELOG.md directly; it is generated from fragments.
- Create the fragment with:
  `chlog new --kind <Kind> --body '<past-tense description>'`
- Write an apostrophe inside the single-quoted body as `'\''`.
- Valid kinds: Added, Changed, Deprecated, Removed, Fixed, Security
- Choose the kind that best matches the change (e.g., new feature → Added,
  bug fix → Fixed, behavior change → Changed, removal → Removed, security fix → Security).
- If the change is backward-INCOMPATIBLE with the public API (a breaking
  change), you MUST add the `--breaking` flag:
  `chlog new --kind <Kind> --breaking --body '<past-tense description>'`.
  This is the ONLY thing that triggers a major version bump — the kind alone
  never does (per SemVer, major = incompatible change). When unsure whether a
  change breaks compatibility, ask the user instead of guessing.
- Fragments are YAML files in `.changes/unreleased/`; stage them with your commit.
- `chlog check` fails the build when a fragment is missing — never skip it.
<!-- chlog:end -->
