# AGENTS.md

This file provides guidance to AI coding agents (Claude Code, Codex, Cursor, GitHub Copilot) when working with code in this repository.

## What This Repository Is

Cross-platform dotfiles managed with **chezmoi** targeting three platforms: **Linux (Kali on WSL)**, **Windows 11**, and **Android (Termux)**. Secrets live in **1Password** and reach files through templates that read it with the **1Password CLI**; the repository holds no ciphertext (see "No Ciphertext in the Repository").

The "build" is `chezmoi apply`. A CI pipeline validates templates, scripts, and platform logic.

## History Before 2026-12-16

The repository held age-encrypted files -- six at the end, and until late October 2026 also the
folder watcher's archives of `~/.kube`, `~/.john` and `~/.sqlmap` and a copy of `~/.histdb` -- and
whatever a public repository commits stays fetchable: a copy encrypted to a classic X25519 key can
be recorded today and decrypted once a quantum computer exists (harvest now, decrypt later). So the
history restarted twice, each time from one commit that holds the files of the previous `main`
unchanged:

- **2026-12-15.** The first restart left behind the history whose copies were encrypted to classic
  keys -- the SSH key that signs commits, then the classic `chezmoi.age` (see "Age Keys") -- and
  kept the six files re-encrypted to the post-quantum `chezmoi-pq.age` (ML-KEM-768 + X25519).
- **2026-12-16, 03:05 UTC, from `6a32f12`.** Once four of those files had become templates that
  read 1Password at render time and chezmoi had stopped managing the other two (see "No Ciphertext
  in the Repository"), the second restart left the post-quantum copies behind too, with the 13
  commits of the history between the two (the 3.0.0 section of `CHANGELOG.md` says what they
  changed, together with the four changes merged after 2.2.1 and before the first restart). The
  public history holds no ciphertext at all, so no future break of any cipher can expose it.

The history before 2026-12-16 03:05 UTC, its pull requests, issues, releases and tags included, is
no longer public.

1. **Pull request and issue numbers restarted at #1, and the old commit hashes resolve to nothing.**
   The documents, comments and tombstones therefore explain a change from before in place -- what
   changed, when and why -- instead of citing its number or hash: write about one the same way.
2. **Never push from a clone made before 2026-12-16 03:05 UTC while it holds the old history.** Any
   branch it keeps from before carries every old commit, and the encrypted copies in them, back
   where anyone can fetch them. Clone afresh, or move the clone over:
   - Before anything fetches, record the tip its `main` was last synced with:
     `old_tip=$(git rev-parse origin/main)`. `git merge-base "$old_tip" main` must succeed; when it
     fails, something fetched first (an IDE, say), and the old tip is `origin/main@{1}` or `@{2}`
     -- `git reflog origin/main` may not list it, since `git clone` records no reflog there.
   - `git fetch --prune --prune-tags --force origin`, which deletes the old tags too.
   - `git rebase --autostash --onto origin/main "$old_tip" main` replays only the commits never
     pushed, which `git log --oneline "$old_tip"..main` lists beforehand. A branch with work of its
     own takes the same rebase; delete every other branch from before.
   - Before the first push, `git rev-list --max-parents=0 <branch>` must print
     `6a32f122d27de71d401f509a246a99e247acbaa9` alone.
   - Deleting the old objects afterwards is optional, since a push sends only what its branch
     reaches, and `git reflog expire --expire=now --all` would delete every stash too, which all
     the worktrees of a clone share.

   A chezmoi source that only pulls needs none of this: `chezmoi update` moves its `main` onto the
   new commit (rehearsed for both restarts).
3. **aifiles restarted too, on 2026-12-16 at 00:05 UTC.** An old clone at `~/.config/aisync/repo`
   cannot follow, since `aisync pull` runs a plain `git pull`, which stops at a history that shares
   no commit with its own: move it aside, and the next `chezmoi apply` clones the new history (see
   "AI Rules Sync", 2).
4. **A `.gitleaksignore` fingerprint for anything `6a32f12` carries names that commit**, with the
   line in the file, since the commit adds every file whole.

## Quality Commands

```bash
make lint                       # every linter: shellcheck, Go template syntax, Python, PowerShell, YAML/JSON
make lint ONLY=shellcheck       # the named linters only: shellcheck, templates, python, powershell, syntax
make test                       # every test in .github/ci/scripts: test-<name>.sh with bash, test-<name>.ps1 with pwsh
make test ONLY="yq chlog"       # the named tests only
make sast                       # gitleaks + semgrep secret/code scanning
```

Both runners keep going after a failure and fail at the end if anything did. Without pwsh the
PowerShell linter and the `.ps1` tests are skipped on a workstation and fail on CI, where a skip
would pass a job that checked nothing. A new test is a new script; nothing else lists the tests.

The suite passes on the phone too, where `/usr` does not exist, `/bin` is Android's toybox (no
bash, git, jq or zsh), and `#!/bin/bash` works only through Termux's termux-exec preload. Keep it
that way:

| When a test... | Do this |
|---|---|
| Runs a script with nothing of the developer's on `PATH` | Put `$SYSTEM_PATH` behind the stubs, not `/usr/bin:/bin`. `.github/ci/scripts/lib-system-path.sh` sets it: the running bash's directory, then `/usr/bin:/bin` |
| Runs a stub under `env -i` | Write the stub's shebang from `$BASH`, the running bash's full path. `env -i` drops the preload |
| Needs a sample file | Write the file in the test. Android has no `/etc/hostname`, and Termux has no `iconv` |
| Runs code that checks the host | Stub the check (`uname -m`) or point it at a test path (Termux's prefix), so the machine running the suite decides nothing |

| Test (`make test ONLY=<name>`) | What it covers |
|---|---|
| `template-render` | template rendering with mock 1Password, and the Windows installer on the UPS's device and any other; `~/.npmrc` and the AWS and Azure CLI files byte for byte from the device note's `npm:`, `aws:` and `azure-sp:` items, and for a device that lists none, whose apply removes the AWS and Azure files; `~/.aws/config`'s merge with the profiles a home already holds, and no file created where a device lists none and had none; a Docker registry named by its item's title, of either shape; the Windows key writers' one `Save-KeyFile` line per key, each on a line of its own, and the file the PEM writer saves each key to, with no other path it builds |
| `chezmoiignore` | platform file inclusion logic, and what `.chezmoiremove` deletes: the retired chezmoi key, never the files chezmoi stopped managing |
| `script-order` | script dependency ordering |
| `kube-config-order` | the `KUBECONFIG` merge order: `~/.kube/config` first, then `~/.kube/config-files` sorted by name, in bash and zsh |
| `modify-scripts` | modify script (merge) behavior |
| `remove-dependencies` | dependency removal library (tombstones, $HOME safety rail) |
| `remove-dependencies-windows` | Windows removal script, failed removals reported (needs pwsh) |
| `install-dependencies-windows` | Windows installer: detection by exact ID, failed installs reported, Armoury Crate's package check and switch, PowerPanel Business's pinned silent install and its service (needs pwsh) |
| `configure-dependencies-windows` | moving WSL's disks off the system drive: the drive chosen, the question, Docker's data disk copied before its setting and deleted after, each failure (needs pwsh) |
| `prune-tmp-modcache` | $TMPDIR Go module cache pruning ($TMPDIR safety rail) |
| `musl-loader` | the musl loader's `LD_PRELOAD` patch: the one byte changed, the next apply a no-op, the layouts left alone, the check against the newest Claude version (by semver, with the parked preload, a stale entry dropped) and the restore when it fails |
| `shell-credentials` | 1Password credential/workspace loading and removal |
| `clipboard-shim` | Claude Code clipboard shim (Ctrl+V image paste) |
| `nvm-resolution` | NVM default-alias resolution in dot_zshenv |
| `gvm-resolution` | the Go dot_zshenv puts first: gvm's inherited selection and pkgset, else the newest; an inherited `GOROOT` for another root unset; interactive shells on gvm's default; none on Android |
| `install-nvm` | install_nvm: npm upgraded after the LTS, before the first global install; a new LTS's global packages carried one at a time, what is never carried, a failure retried once and then only warned about, the old version named |
| `claude-install` | Claude Code's native build: the launcher check, both failures, the verify and the npm tombstone |
| `aisync-install` | install_aisync: the install when missing, the self-update on every run (as terra's), its failure only warning, none on Android |
| `autobump-install` | install_autobump: the install when missing, the self-update on every run (as aisync's), its failure only warning, none on Android |
| `zshrc-functions` | top-size, sentry-ds and rebuild-ocode in dot_zshrc: arguments, sudo, the work store, completion, the resolved build script |
| `docker-completion` | Docker's zsh completion in dot_zshrc: a zinit completion, never sourced, before Oh My Zsh's compinit with no docker guard, none on Termux; compinit against a dangling `_docker` |
| `sentry-setup` | the Sentry CLI setup scripts: the version floor sentry-ds needs, the upgrade, failing until it holds |
| `local-llm` | the local model server: its settings, the window its unit allocates, the installer's gate |
| `opencode` | OpenCode V2: the render on both platforms, the provider, the MCP shape, the reference |
| `chrome-devtools-launch` | the Chrome DevTools MCP launcher: `--headless` only without a display, every argument passed through, nothing on stdout |
| `tailscale` | tailscale-up on bare metal and on WSL (Windows' client): the quiet pass, the login, sharing the model's server, the ocode web UI and the Atuin server |
| `atuin` | Atuin: the pinned install, the client config per device, zsh after Oh My Zsh, the server's pin and port, zsh-histdb's removal, the login (Termux's key file first) and the one-time history import on apply |
| `shell-history` | what keeps a credential out of the shell history: the list in `.chezmoidata/shell-history.yaml` as Atuin's `history_filter` and `.zshrc`'s `zshaddhistory` hook render it on both platforms, `secrets_filter` on, `HIST_IGNORE_SPACE` set after Oh My Zsh; commands that carry a credential refused and ordinary ones kept, through the hook in a bare zsh, an interactive zsh's history file and the pinned Atuin itself, with `secrets_filter` and without it (CI installs Atuin; a workstation without it skips that part) |
| `wsl-systemd` | systemd on WSL: the /etc/wsl.conf merge, the restart messages, installers that wait for it |
| `statusline` | Claude Code status line: with and without a login, no refresh without one, the token off argv |
| `claude-lsp` | language servers and their plugins: pins, the npm servers' prefix and links, a new NVM default, order, the regular profile, the first apply |
| `omniroute-backup` | the OmniRoute stack's encrypted backups: the self-contained archive, retention, the personal OneDrive mirror, the empty-gateway guard, the installer's gate |
| `omniroute-restore` | omniroute-restore: the archive allowlist, integrity and schema checks, .env from the archive or 1Password, the key check, the volume, an archive from before a key rotation |
| `omniroute-stack` | the OmniRoute start on apply: every state it finds, never creating the database, the render gate |
| `omniroute-image` | the custom OmniRoute image pin: the switch from upstream, --check, --tag, and failed lookups leaving the pin untouched |
| `secrets-backup` | the home-secrets backups: the archive and its round trip, the source allowlist, retention, the personal OneDrive mirror, the installer's gate |
| `secrets-restore` | secrets-restore: a planted archive refused (outside the sources, an absolute path), the no-overwrite default, --force, per-source extraction, --device, an archive from before a key rotation |
| `secrets-sync` | secrets-sync between two devices: the join, changes, deletes, conflicts kept, current-context kept local, both guards, a planted snapshot refused, the MAC against openssl, the hub, a new key republishing every snapshot, the installer's gate |
| `ocode` | the ocode fork build: skip paths, rebuilds, the running-ocode prompt, the dependency install, the pinned bun (cache, verified download, fallbacks), the ~/.bun/bin fallback, the bun installer and its PATH block |
| `terra-update` | terra update in both installers carries TERRA_ASSUME_YES=true |
| `yq` | mikefarah's yq: the pin, the Python yq it replaces, the skip, the failures, the wiring |
| `chlog` | chlog from upstream's pinned tag: the go install, the skip, the replacement, the failures, the wiring |
| `doctl` | DigitalOcean's CLI: the pin, the skip, the replacement, the failures, a `doctl version` that never returns (its GitHub lookup has no timeout), the completion plugin, the wiring |
| `tflint` | TFLint, pinned to CI's version: the install with another TFLint on PATH, the skip, the replacement, version checks with the GitHub lookup off, the failures, the wiring |
| `aifiles-sync` | the aisync hook: the first sync's backup, pull only, the unchanged no-op, failures only warning, both platforms, Termux building aisync, another key kept |
| `export-keys` | the age keys fetched before every apply on Linux: the match, the fetch, failures only warning, the WSL-only backup keys, aisync's, a replaced backup or aisync key kept, no chezmoi key |
| `no-ciphertext` | no ciphertext in the repository: no tracked path named as ciphertext, no tracked file that starts with age's header or holds its armored form, every recipient in `age-keys.yaml` post-quantum; each check against scratch repositories that break it first |
| `age-pqc-required` | every device refusing classic age keys: `~/.zshenv`'s `AGE_PQC_REQUIRED=YES` on Linux and Android (exported, an inherited value kept), each systemd unit whose script runs age, found from its `ExecStart`, setting the same, and age itself under that value: a classic recipient and a classic file refused, a post-quantum round trip, a kept classic key beside it harmless, `ALLOW_ONLY_DECRYPT` opening a classic file and still refusing to encrypt to one |
| `age-pqc-required-windows` | the user's `AGE_PQC_REQUIRED` on Windows: set to `YES` when missing, empty, `yes` or weaker, with the value it replaces named, left alone when `YES`, each failure only warning (needs pwsh) |
| `op-wrapper` | how chezmoi reaches op: the WSL wrapper's retry, a terminal's op untouched, each platform's config, no account list on Windows |
| `install-fonts-windows` | the Windows fonts, per user: what is missing, what is installed, a failed download (needs pwsh) |
| `powershell-profile-windows` | PowerShell 7's profile from Windows Terminal: its command line, Oh My Posh's init and scope, no Oh My Posh, Win32-OpenSSH first on the session's PATH, once, and only where it is installed (needs pwsh) |
| `powershell-path-windows` | PowerShell 7's folder on the user's PATH: nothing written while a PATH folder holds `pwsh.exe` (the Store build's alias too), the installer's folder (stable before preview, newest first) or Program Files', the user's entries, variables and kind kept, a `REG_SZ` PATH left unexpanded, each failure only warning (needs pwsh) |
| `windows-module-path` | Windows PowerShell's own module path, set first by every PowerShell script: the same block byte for byte in each `run_*.ps1` and `run_*.ps1.tmpl` script, found by its name, with nothing before it that runs (code, a template action that prints or shares its line, a command in a `param()` default in any case), `run_once_` scripts included; and the check itself against scripts that break each rule |
| `openssh` | post-quantum SSH: the `KexAlgorithms` removal list on the GitHub, GitLab and Bitbucket hosts and on no Azure DevOps or PEM host, what the system `ssh -G` keeps of it, the client git runs on each platform (a user folder with a space and an apostrophe through real git), the installer's state line, and WSL's links against stubbed `cmd.exe` and `wslpath`, which chezmoi neither manages nor removes |
| `install-openssh-windows` | the Win32-OpenSSH install: the pinned ZIP and the signatures checked first, an install with the pinned `ssh.exe` left alone, the whole-folder swap, an install in use left whole, the rollback, each failure leaving nothing behind and stopping the apply, nothing of the ZIP's run and no service touched (needs pwsh) |
| `ssh-known-hosts-windows` | the git hosts' keys added to `~\.ssh\known_hosts` on Windows, which WSL's `ssh.exe` reads and writes too: a file that holds keys left byte for byte, CRLF and all, a missing folder and file created, the five git hosts and three port-443 endpoints scanned with `accept-new` and public-key authentication off, a key ssh refused named with the `ssh-keygen -R` that removes it, nothing scanned when dot-sourced (needs pwsh) |
| `ssh-config` | the SSH config Windows and Android render, from two SSH keys and two PEM hosts whose titles hold spaces, an SSH key and two PEM hosts with standard titles, one still of the old shape ending in `.PEM`, titled the new way and the old way, a PEM host whose title holds a single quote and a command substitution, an SSH key and a PEM host whose titles hold a `%` and whose keys hold what PowerShell would expand, and keys no writer saves (a `:` or a `/` in a name, an empty key, a key holding its here-document's end): the PEM header and each PEM host's `Host` on lines of their own, no host and a warning for a key no writer saves, no key with the extension twice, a `:` in its path or a `%` not written `%%`, both shapes naming the key files main named, what the system `ssh -G` reads of the file (each PEM host's hostname, user and key, a key path with a space whole) and the files OpenSSH opens, read from `ssh -v`; the Windows writers' `Save-KeyFile` lines, each a literal name without a `:` and a base64 key, and both writers in a sandbox home (under pwsh, which a workstation without it skips and CI fails): exactly the files OpenSSH opens, each the key and one LF newline byte for byte, a second run that writes and prints nothing, a changed key written again, a folder where a key goes refused with nothing left behind; both Android writers under bash in a sandbox home: the files OpenSSH opens and each SSH key's public key, private keys and PEM keys 600 and public keys 644 in a 700 `~/.ssh`, each the key and one newline, one message per file written, a second run that writes and prints nothing, a changed key written again, a key or `~/.ssh` opened or closed to others put right without a rewrite, a folder where a key goes refused with nothing left behind; no key in any output, no PEM writer at all for a note with no PEM key it can save; and every SSH and PEM key writer skipping, with a warning, a key whose file name would hold a `:` or a `/` |
| `ssh-agent-config` | the 1Password SSH agent's config Windows renders from the device note's `ssh:` lines: its SSH Key items by ID, in the note's order, each once, byte for byte, with a Secure Note and an SSH Key item without an ID under `ssh:` left out, and the PEM and GPG lines; each key offered and each item left out named; every line a comment, a blank line, `[[ssh-keys]]` or its one item; the same file, with CRLF line endings and no other CR, from a checkout under `core.autocrlf`; nothing at all, with a warning, for a note that lists no key the agent can offer; and a real apply in a sandbox home writing the file, then deleting it once the note lists no such key |
| `item-names` | how a device note names its items ("Item names"): the parser's reading of each line, the old shape's in any case; the file each title gives, never with its type; the names no key file may have, holding a `:`, a `/` or a `\`, a character no Windows file name may hold or a `${`, and a `%` and a `$` allowed; the warnings about the old shape and about `gpg:` lines, once a line, from their script alone (a real apply in a sandbox), the new title the first names keeping the item's files; every template that reads the note rendering the same bytes for the same items titled either way; no template asking 1Password for the item a `gpg:` line names or saying anything about the line; and the Android SSH writer's file names |
| `home-agents` | the home guide (~/AGENTS.md): each platform's guide, its own writer, the writers in a sandbox home (Windows' under pwsh, skipped without it), no ~/CLAUDE.md |
| `ggshield-hook` | the global pre-commit hook (Linux): ggshield's part kept whole; gitleaks scanning the staged lines only while no GitGuardian calls are left, any other failure refused; with the real gitleaks (CI installs it), a secret refused and never printed in a first commit, a worktree, under `git commit -a` and a git told to colour its diff, and a commit whose diff git cannot give refused |
| `git-identities` | each workspace's git identity and the key its remotes on a provider's own SSH host connect through: the identities and workspaces read from the device note, its lines of either shape, the unusable ones skipped, the includes per platform (none on Windows, no rewrites on bare-metal Linux), the rewrites in step with the SSH config's hosts, the writers in a sandbox home, and real commits and remotes inside, between and outside nested workspaces, a clone included |

The seven tests that make age keys (`aifiles-sync`, `export-keys`, `omniroute-backup`,
`omniroute-restore`, `secrets-backup`, `secrets-restore` and `secrets-sync`) run every case with
post-quantum keys and again with classic ones, through `lib-age-keys.sh` (see "Age Keys", 5): the
post-quantum run under `AGE_PQC_REQUIRED=YES`, as every device runs, and the classic one under
`ALLOW_INSECURE`, whatever the shell that started them exports.

## The CI Pipeline (Linear Stages)

`.github/workflows/validate.yaml` is the one pipeline, on every pull request and every push to
`main`. Its stages run in order, and every job of a stage `needs:` every job of the stage before
it, so a stage starts only once the previous one has passed:

| Stage | Jobs |
|-------|------|
| code-check | `checks / code-check > quality:basic-checks` (pull requests only), `code-check > style:lint` (`make lint`) |
| security | `security > sast:gitleaks` |
| tests | `tests > test:all` (`make test`) |
| delivery | `release / delivery > release` (pushes to `main`; it cuts a release only for a bump commit) |

**Keep these:**

1. **One target and one script per task.** `make lint` runs `.github/ci/scripts/lint.sh`, one
   function per linter, and `make test` runs `.github/ci/scripts/test.sh`, which finds every
   `test-<name>.sh` and `test-<name>.ps1` beside it. A new test is a new script and a new linter a
   new function; never a new `make` target or a list to keep in step.
2. **One job per stage's work, not per linter or test.** Every test takes seconds -- all of them
   ran in about 40 s in a row on a workstation -- while a job pays for a runner, a checkout and its
   installs again; the 47 jobs this replaced all started at once, 19 of them running together.
   Lint and tests run on ubuntu-24.04, the image Microsoft publishes a PowerShell package for, so
   pwsh needs no job of its own.
3. **Every later stage is gated on `!cancelled() && !failure()`.** The basic checks run on pull
   requests only, and GitHub skips every job downstream of a skipped one, transitively, unless its
   `if:` calls a status function. Never `!failure()` alone (a cancelled run would go on) and never
   `always()` (a failed one would).

## Platform Targeting

Platform-specific logic is handled in two ways:

1. **`.chezmoiignore`** — Uses inline Go templates to exclude files per OS (`eq .chezmoi.os "linux"`, `"windows"`, `"android"`)
2. **`.tmpl` files** — Go template conditionals inside configuration files

Platform-specific scripts in `.chezmoiscripts/` are prefixed: `linux-*`, `windows-*`, `android-*`.

### Platform Matrix

| Aspect     | Linux (WSL)                  | Windows                 | Android (Termux)                 |
|------------|------------------------------|-------------------------|----------------------------------|
| Shell      | Zsh + Oh My Zsh + p10k       | PowerShell + Oh My Posh | Zsh + Oh My Zsh + p10k           |
| Scripts    | `.sh`                        | `.ps1`                  | `.sh`                            |
| Docker     | Native                       | Docker Desktop          | `termux-etc-seccomp` wrapper     |
| MCP config | `modify_dot_claude.json` (Context7 over HTTP, Chrome DevTools through npx) | N/A (no Claude Code) | `modify_dot_claude.json` and `dot_config/mcphub/` (Context7 over HTTP) |
| 1Password  | `.local/bin/op` → `op.exe`, retried (see "1Password CLI Retry") | Native `op` CLI, run by chezmoi itself with `OP_ACCOUNT` | `termux-etc-seccomp` wrapper at `.local/bin/op` |

## Key Files

- **`.chezmoi.yaml.tmpl`** — Chezmoi config: 1Password settings and the data every template reads; no encryption (see "No Ciphertext in the Repository")
- **`dot_gitconfig.tmpl`** — Git config with 1Password SSH signing, per-device SSH keys, platform-specific paths
- **`dot_zshrc.tmpl`** — Shell config: ZINIT plugins, version managers (GVM/NVM/Pyenv/SDKMAN/Cargo), Docker aliases, Kubernetes tools
- **`dot_zshenv.tmpl`** — PATH setup for version managers (critical for IDE integration)
- **`.chezmoiignore`** — Platform-conditional file exclusion rules
- **`.chezmoitemplates/`** — Shared template fragments (shared install functions, font installer, dependency removal, the Sentry CLI version floor, MCP server merge logic, username, the home `AGENTS.md`, a device note's line, the items a device note lists, a key's file name, a PEM key's file name, the names no key file may have, the key file every SSH and PEM writer and the SSH config agree on, and the key writers Windows and Android share)
- **`AGENTS.md`** — This file, for agents working on the repository; never deployed. `~/AGENTS.md` on each machine is another file, the home guide, which OpenCode and Claude Code both read (see "The Home AGENTS.md")

## Template Variables

- `.chezmoi.kernel` — Used to detect WSL (`microsoft` in kernel name); `.chezmoi.os` alone does not separate WSL from bare metal
- `onepassword` — Fetch full item by name/UUID from 1Password (preferred — returns `.title` + `.fields`)
- `onepasswordRead` — Fetch a single scalar field by `op://` URI (use only for simple direct reads)

## Config Data Comes From `chezmoi init`, Never From Apply

`.chezmoi.yaml.tmpl` is rendered into `~/.config/chezmoi/chezmoi.yaml` by `chezmoi init`
only -- `chezmoi apply` and `chezmoi update` never re-render it -- so a key added under its
`data:` (like `deviceName`) does not exist on a machine until init runs there again. chezmoi
prints `config file template has changed, run chezmoi init to regenerate config file` at the
top of each apply, which is easy to lose above a long installer run, and
`chezmoi apply --force` silences it without regenerating anything. A Windows config written
in January from the template before `deviceName` existed stayed that way for months, hidden
behind the `.claude.json` failure that aborted every apply earlier in the same run.

`.chezmoiscripts/run_before_000-verify-chezmoi-config.tmpl` makes that gap loud. It renders
to nothing when every data key is present, so chezmoi never executes it, and otherwise
fails the apply before any installer with an instruction to run `chezmoi init`. **When adding
a key under `data:` in `.chezmoi.yaml.tmpl`, add it to that guard's list too.**
`make test ONLY=template-render` covers both directions. On Windows the guard also fails a config that
sets no `OP_ACCOUNT` or runs the old `op-retry.cmd` shim (see "1Password CLI Retry").

## 1Password Template Pattern

Each device has a single **"Device: \<deviceName\>"** Secure Note in the `personal` vault. The note combines two storage mechanisms:

- **`notesPlain`**: lists external items (SSH keys, PEM certs, Docker and npm registries, AWS profiles, Azure service principals), one per line, each line the item's title, `<type>:<name>`, as "Item names" below says
- **Custom fields**: store credential and workspace values directly on the device note, with `type:name` labels (e.g., `cred:GH_TOKEN`, `ws:mine`)

Templates fetch this note (cached by chezmoi across all template files), read each line through
`.chezmoitemplates/lib-note-line.tmpl`, and filter by its type.

**Type prefixes:**

| Prefix | Storage | Consumer |
|--------|---------|----------|
| `ssh`  | `notesPlain` entry referencing SSH Key item in `Private` vault | Chezmoi templates, among them, on Windows, the 1Password SSH agent's own config, which offers these keys alone (see "The 1Password Agent Offers the Device's Keys Alone (Windows)") |
| `pem`    | `notesPlain` entry referencing Secure Note in `Private` vault | Chezmoi templates |
| `docker` | `notesPlain` entry referencing a Docker registry item in `Private` vault: `username` and `credential`, or `identitytoken` alone, and optionally `registry name`, which defaults to the registry the item's title gives | `dot_docker/config.json.tmpl` |
| `npm`    | `notesPlain` entry referencing an npm registry item in `Private` vault: `registry`, `credential`, and optionally `scope`, `username` and `email` | `private_dot_npmrc.tmpl` (Linux) |
| `aws`    | `notesPlain` entry referencing an AWS profile item in `Private` vault: `profile`, `access key id`, `secret access key`, and optionally `region` and `output` | `dot_aws/private_credentials.tmpl` and `dot_aws/modify_config` (Windows) |
| `azure-sp` | `notesPlain` entry referencing an Azure service principal item in `Private` vault: `tenant`, `client id` and `client secret` | `dot_azure/private_service_principal_entries.json.tmpl` (Windows) |
| `cred`   | Field on device note (`cred:NAME` label, concealed value) | Runtime `op-loader` |
| `ws`     | Field on device note (`ws:NAME` label, text value) | Runtime `op-loader`; chezmoi templates, for each workspace's git identity (see "Git Identities per Workspace") |

**No GPG keys.** The dotfiles import no GPG key and sign nothing with one: every device signs
commits with an SSH key (`gpg.format ssh`). A `gpg:` line names nothing any more, and
`run_after_zz-warn-old-item-names.tmpl` warns about it on every apply until the line goes (see "The
old shape still works, with a warning"). A key an earlier apply imported stays in the device's GPG
keyring until it is deleted by hand, `gpg --delete-secret-and-public-key <fingerprint>`. An older
import also wrote each key to `~/.gpg`, readable by every user of the device, and left it there
when a run failed: shred what a `~/.gpg` still holds (`shred -u ~/.gpg/*`) and delete it.

**Item names.** Each item a note lists is titled `<type>:<context>@<target>`, and the note's line
is that title as it is, so a note is the list of its items' titles. The type in front is the one the
item is listed under, which keeps titles of different types apart, as the same type at the end of
the name used to: `ssh:laptop@mine` and `pem:laptop@mine` are two items. `<context>` is `mine` for
a personal account, or the short name of the organisation the item belongs to, the one its
`ws:<context>` field uses. SSH keys name their holder instead, since each device holds SSH keys of
its own:

| Type | Title | Example |
|------|-------|---------|
| `ssh` | `ssh:<device>@<context>`, with a service's name in place of the device for a key no device holds | `ssh:laptop@mine` |
| `pem` | `pem:<context>@<key name>` | `pem:acme@deploy` |
| `docker` | `docker:<context>@<registry host>` | `docker:mine@ghcr.io` |
| `npm` | `npm:<context>@<feed>` | `npm:acme@frontend` |
| `aws` | `aws:<context>@<profile>` | `aws:acme@prod` |
| `azure-sp` | `azure-sp:<context>@<tenant>` | `azure-sp:acme@acmecorp` |

A title never reaches the repository (see "No Ciphertext in the Repository", 5), so every example
here is generic, but it does reach the machine, and every title shows in the apply's messages.

**No file name holds the type.** A title becomes file names: an SSH key's the public key
`~/.ssh/<name>.ssh.pub`, and on Android its private key, `~/.ssh/<name>.ssh`; a PEM key's the file
the Windows and Android writers save, `~/.ssh/<name>.pem`. Windows reads `<file>:<stream>` as an
alternate data stream of `<file>` (NTFS), so a path holding the title `ssh:laptop@mine` would write
the key into a hidden stream of a file named `ssh`, and the file the SSH config names would not
exist. `.chezmoitemplates/lib-item-file-name.tmpl` therefore turns a title `<type>:<name>` into the
file `<name>.<type>` -- the name the file had when the item was titled `<name>.<type>`, so renaming
an item moves no file -- and `lib-pem-file-name.tmpl` builds on it for PEM keys, adding `.pem` only
when the name does not already end in it, in any case.

**One decision for every key file.** `.chezmoitemplates/lib-key-file.tmpl` gives an `ssh:` or
`pem:` item's file name, through those two helpers, its keys, and why no platform saves it. The SSH
config and every SSH and PEM key writer read it, so the config names exactly the files the writers
write, the same on every platform: the config once added `.pem` to every title and the Windows
writer to none, and named the files of keys every writer skipped. Each writer skips such a key with
a warning of its own, and the config leaves out its hosts with an `[ssh-config] WARN`, when:

- its file name is one `lib-unsafe-file-name.tmpl` refuses: a `:` left once the type is gone
  (`ssh:laptop@host:22` gives `laptop@host:22.ssh`), a `/` or a `\`, which would put the key in a
  folder of `~/.ssh`, a character no Windows file name may hold (`"`, `*`, `<`, `>`, `?`, `|`, a
  control character), or a `${`, which OpenSSH reads in an `IdentityFile` as an environment variable
  and nothing escapes. Rename the item;
- it holds no key: an empty code block, a missing or empty field;
- a line of it is the line that ends its here-document in the Android writers,
  `CHEZMOI_SSH_KEY_END` or `CHEZMOI_PEM_KEY_END`.

OpenSSH expands `%` tokens in an `IdentityFile`, so the config writes each `%` of a name as `%%`.
`ssh -G` prints a path before that expansion, so `make test ONLY=ssh-config` reads the files OpenSSH
opens from `ssh -v`, through a `ProxyCommand` that connects nowhere.

**How the key writers write.** A PEM key is its item's notes without the backticks of the Markdown
code block it sits in or the blank lines inside them, since OpenSSH loads no key of its own format
whose first line is not the key's. Every writer writes a file only when it holds something else, and
says so, never prints a key, and renders no script when it has no key to save, so chezmoi never runs
it:

| Writer | How |
|--------|-----|
| Windows: `run_after_windows-001-create-ssh-public-keys.ps1.tmpl` and `run_after_windows-002-create-ssh-pems.ps1.tmpl`, through `.chezmoitemplates/lib-key-writer.ps1` | A file's bytes, the key and one LF newline as UTF-8, reach PowerShell as base64 decoded at run time, so nothing in a key is ever code: a double-quoted string expands `$` and the backtick's escapes, and a here-string ends at any line that starts with its terminator. Written through .NET, with no BOM and no CRLF, since Windows PowerShell 5.1 may run them, staged beside the file and replaced into place, which keeps its ACL |
| Android: `run_after_android-001-create-ssh-keys.sh.tmpl` and `run_after_android-013-create-ssh-pems.sh.tmpl`, through `.chezmoitemplates/lib-key-writer.sh` | Each key in a quoted here-document and each file name single-quoted, under `umask 077`, through a temporary file renamed into place with `mv -T`: private keys and PEM keys 600, public keys 644, in a 700 `~/.ssh`, and a mode opened or closed to others put right without a rewrite |

On either platform a key whose item leaves the note stays until it is deleted by hand.

**The old shape still works, with a warning.** `.chezmoitemplates/lib-note-line.tmpl` reads every
line for every template: the type is the text before the first `:`, and the title the whole line,
unless the line is of the old shape, `<type>:<name>.<type>`, its name ending in its own type again,
in any case (`ssh:laptop@mine.ssh`, `pem:acme@bastion.PEM`). That line names the item `<name>.<type>`
(`laptop@mine.ssh`), as every item was titled before the type moved to the front, so a note keeps
working until its items and lines are renamed. **Any other line is read as the new shape**, a name
with spaces among them: `ssh:Laptop key` names the item `ssh:Laptop key`, whose file gains the
type, `Laptop key.ssh.pub`, since a name that does not end in its type has no old shape to keep;
`make test ONLY=ssh-config` keeps SSH keys and PEM hosts named that way. A Docker item without a
`registry name` takes its registry from its title: what follows the `@` of
`docker:<context>@<host>`, or the rest of a `docker:` title without one, and of a title of the old
shape, the host in `<context>@<host>.docker`, or the whole title otherwise. Docker Hub is the
exception: the Docker CLI keeps its login under `https://index.docker.io/v1/`, never under
`docker.io`, so a Hub item sets `registry name` to that.

`.chezmoiscripts/run_after_zz-warn-old-item-names.tmpl` warns about each line of the old shape once
an apply, with the title to rename the item and the line to:
`[item-names] WARN: "Device: laptop" lists "ssh:laptop@mine.ssh", an item name of the old shape:
rename the 1Password item "laptop@mine.ssh" to "ssh:laptop@mine", and the line to "ssh:laptop@mine"`.
It warns about each `gpg:` line too, of either shape, as a line to remove rather than to rename,
since no template reads it any more (see "No GPG keys"):
`[item-names] WARN: "Device: laptop" lists "gpg:me@example.com", a GPG key, which the dotfiles no
longer import: remove the line`.
It is the only place that warns: the parser says nothing, so a line that ten templates read is warned
about once. The script renders to nothing, so chezmoi never runs it, and its name sorts after every
platform's scripts, so its warnings close the apply's output.

**Moving a note over** takes one line at a time, so a note can hold both shapes meanwhile. For each
line the warning names, rename the item in 1Password and the line on every note that lists it to
the same title, together: an item renamed while a line still names its old title, or a line renamed
before its item, fails every apply that reads it, since the line then names no item. Then run
`chezmoi update` on each device whose note lists it. No file moves, but one: a PEM key whose title
ended in `.PEM` in capitals, `acme@bastion.PEM`, is renamed `pem:acme@bastion`, which names the file
`acme@bastion.pem`; Windows reads that as the same file, while Android's writer saves the key under
the new name and leaves the old file until it is deleted by hand.

**Device-note pattern with type filtering** (every call takes its account from
`lib-onepassword.tmpl`, never `"my"`: see "1Password CLI Retry"):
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

Never split a line by hand, and never build a path from a title: the parser and the file-name
helper are what keep a line of either shape and every file name right.

**`.chezmoitemplates/lib-device-items.tmpl` returns the items of one type** as JSON, each with
its title and its fields by label, trimmed, in the note's order, reading each line through
`lib-note-line.tmpl`:
`{{- $items := (includeTemplate "lib-device-items.tmpl" (dict "type" "npm" "ctx" .) | fromJson).items -}}`.
The npm, AWS and Azure templates read their lists through it.

**Always guard with `hasKey . "value"`** — some 1Password fields lack a `value` property; accessing it without a guard causes `map has no entry for key "value"`.

**When the loop emits code, keep a newline on both sides of each block.** A trailing `-}}`
eats every newline up to the next character, so an action right before a block's first line
glues that line onto whatever the previous iteration emitted last. In the Windows key
scripts, a `-}}` after the `warnf` turned a second `ssh:` entry into
`Set-Content … -Force# read the SSH public key…`, which PowerShell reads as a parameter named
`Force#` — only the last key was written. In the SSH config, one before each PEM host's block put
the first `Host` on the `###### PEM` comment line and every later one after the previous host's
`IdentitiesOnly yes`, which OpenSSH refused, and with it the whole file. The fixture device note
therefore carries **two** entries of every type (its two PEM hosts differ in every field), and
`make test ONLY=template-render` checks those scripts line by line, and
`make test ONLY=ssh-config` the SSH config, through OpenSSH.

**Do not use `onepasswordItemFields`** — it only returns section-level fields and misses built-in properties like `"public key"` and `"private key"` on SSH Key items. The `onepassword` + `dict`/`set` pattern accesses all fields and chezmoi caches the underlying `op item get` call across all template files automatically.

## Runtime Credential Lifecycle (Removal Needs a Manifest)

`cred:` and `ws:` fields are loaded at shell startup by `dot_scripts/linux-engineering-{shell-credentials,workspace-aliases}.sh` and cached in `~/.cache/op-{credentials,workspaces}.env` (mode `600`, 24h TTL). `reload-credentials` re-reads both.

**A rewritten cache cannot remove anything.** Once `export GH_TOKEN` has run, the value lives in the environment, not in the file — so deleting the field from the device note drops it from the cache while the variable survives in that shell and in every shell forked from it (tmux panes, IDE terminals, MCP subshells inherit the environment, never the cache).

Each successful load therefore writes the names it returned into `_OP_CRED_NAMES` / `_OP_WS_NAMES`, both in the cache file and in the environment:

| Half | Mechanism |
|------|-----------|
| The shell that reloads | `_op_prune_removed` in the loader scripts diffs the inherited manifest (plus the names the on-disk cache still assigns) against the fresh load, and unsets the difference |
| Shells that inherited the value | `dot_zshenv.tmpl` runs the same diff after sourcing the caches, which is what makes a newly opened terminal drop a credential deleted elsewhere |

**When touching this code, keep three invariants:**

1. **Never prune on a failed fetch.** A locked vault, a missing `op`/`jq`, and a deleted field all look identical — "not in the response". `_op_load_references` returns non-zero when it never reached 1Password, and callers must leave the environment alone; pruning there would wipe every credential during a brief outage.
2. **Never delete the caches to force a reload.** `reload-credentials` sets `_OP_RELOAD=1` to bypass the TTL instead, because the fetch reads the outgoing cache to recognise credentials exported by revisions that wrote no manifest.
3. **Keep the `.zshenv` prune off the hot path.** It runs on every shell, so it is guarded on a manifest that was both inherited *and* changed, and `_op_read_cache_names` returns through a global rather than command substitution — the Termux phantom-process budget makes avoidable forks expensive.

`make test ONLY=shell-credentials` covers all of this against a mock `op`.

## 1Password CLI Retry (the Desktop App's Pipe Gap)

`op` reaches the Windows 1Password app through the named pipe
`\\.\pipe\1Password-<session>-1Password-BrowserSupport`. After an `op account list` the app
removes that pipe and recreates it about 0.9 s later (measured on 2026-10-29 with the Microsoft
Store build of 1Password for Windows 8.12.42 and op 2.41.0). An `op` started in that gap finds no
pipe and exits within 50 ms with `connecting to desktop app: cannot connect to 1Password app, make
sure it is running`, though the app is running, and never retries; the app logs nothing about it.
chezmoi's first 1Password template runs `op account list --format=json` and then `op signin` back
to back, so every apply failed there, on Windows and on WSL alike. Calls after an approved one meet
no gap: five back to back from one process all went through.

The approval is the other half. On Windows 1Password ties it to "the PID of the process that
invokes 1Password CLI, plus the start time", and "commands executed in a sub-shell require separate
authorization" ([its security model](https://www.1password.dev/cli/app-integration-security)), so
one approval covers an apply only while one process runs every `op` call. A batch shim put in front
of `op.exe` on Windows on 2026-10-29, to retry past the gap, made every item ask for an approval of
its own.

| Platform | What chezmoi runs | Past the gap |
|----------|-------------------|--------------|
| WSL | `~/.local/bin/op`, which runs `op.exe`, written by `run_once_before_linux-001-create-op-wrapper.sh` | The wrapper retries the turned-away call a second later |
| Windows | `op.exe` itself, so one approval covers the apply | No `account list` at all: the templates name no account there, and `OP_ACCOUNT` in chezmoi's `env` names it for op |

**Keep these:**

1. **Every 1Password call takes its account from `lib-onepassword.tmpl`** (`$op.account`), never
   `"my"`: the account on Linux and Android, none on Windows, since any account argument makes
   chezmoi run `account list` first. `onepasswordRead` is given it only when there is one: an
   empty argument still goes through `account list`, which then matches no account.
2. **On Windows chezmoi runs `op.exe` itself, never a wrapper.** A wrapper is a new process, and so
   a new approval, for every call. `OP_ACCOUNT` comes from `env:` in `.chezmoi.yaml.tmpl`, which
   chezmoi sets in its own process, so `op` in PowerShell keeps its own default account.
3. **WSL's wrapper retries only that message**, at most three times, a second or two apart, and
   only when stdout is captured. Any other failure is passed on at once with its own exit code and
   message, and only the last attempt's stderr reaches the caller. A terminal's `op` is `exec`ed
   untouched, so `op run` and anything interactive keep live streams. bash is no Windows process, so
   the wrapper costs no approvals.
4. **A Windows config without `OP_ACCOUNT`, or one that runs `op-retry.cmd`, needs `chezmoi init`**
   (see "Config Data Comes From `chezmoi init`"), and `run_before_000-verify-chezmoi-config.tmpl`
   fails the apply until it runs. `.chezmoiremove` deletes the shim.

The retry and the missing account can go once 1Password keeps the pipe listening after
`account list`: two `op account list` calls back to back in one PowerShell both succeeding is the
sign.

`make test ONLY=op-wrapper` covers the WSL wrapper against stubbed `op.exe` and `sleep`, the config each
platform renders, the `op` calls the templates deployed on Windows make on each platform (no
`account list` and no `--account` on Windows), and that no template names the account itself;
`make test ONLY=template-render` covers the guard.

## No Submodule Recursion on `chezmoi update`

The repository has no submodules, and `.chezmoi.yaml.tmpl` sets `update.recurseSubmodules: false`.
With chezmoi's default of `true`, every `chezmoi update` that pulled commits ran
`git pull --recurse-submodules`, and git then ran `git submodule update`: a `#!/bin/sh` script in
Git for Windows, whose first fork failed there with `child_copy: cygheap read copy failed ... Win32
error 299` and `fork: retry: Resource temporarily unavailable` before bash's retry went through.
Turn it back on together with the first submodule.

## Logging Convention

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

Existing prefixes: `gitconfig`, `ssh-config`, `ssh-agent-config`, `allowed-signers`, `authorized-keys`, `docker-config`, `wakatime`, `npmrc`, `aws`, `azure`, `android-ssh-keys`, `android-pem-keys`, `windows-ssh-keys`, `windows-pem-keys`, `wrapper`, `op-wrapper`, `gh-wrapper`, `acli-wrapper`, `golangci-lint-wrapper`, `claude-wrapper`, `export-key`, `clone-tools`, `configure-deps`, `ssh-known-hosts`, `copy-appdata`, `termux-config`, `fonts`, `kube-config`, `mcp-servers`, `claude-trust`, `claude-settings`, `claude-code-patch`, `ggshield-auth`, `ggshield-hook`, `jetbrains-themes`, `acli`, `send`, `credentials`, `workspaces`, `dev-toolkit`, `aws-cli`, `azure-cli`, `golangci-lint`, `sync-repo`, `install-deps`, `remove-deps`, `tmp-modcache`, `sentry-setup`, `claude-exec-shim`, `musl-loader`, `clipshot`, `ssh-agent-bridge`, `rustdesk`, `chezmoi-config`, `ollama`, `tailscale`, `chrome`, `claude-lsp`, `wsl-systemd`, `omniroute-backup`, `omniroute-restore`, `omniroute-stack`, `top-size`, `ocode`, `rebuild-ocode`, `wslconfig`, `aifiles`, `atuin`, `docker-settings`, `secrets-backup`, `secrets-restore`, `secrets-sync`, `home-agents`, `wsl-move`, `git-identities`, `armoury-crate`, `powerpanel`, `pwsh-path`, `openssh`, `openssh-link`, `item-names`, `age-pqc`

## Dependency Lifecycle (Removal Is Explicit)

This repository is a **sync**, not a bootstrapper. Deleting an `install_*()` function from a dependency installer only stops *new* machines from getting the tool — machines that already ran it keep it forever. chezmoi has no history of the source state and no concept of packages, so **both halves of a removal must be declared explicitly**.

| Half | Mechanism |
|------|-----------|
| Files orphaned in `$HOME` | `.chezmoiremove` (deleted on every apply; patterns are home-relative, `#` starts a comment) |
| Installed packages | `.chezmoiscripts/run_onchange_after_<platform>-*-remove-dependencies.*` tombstones |

**When removing a dependency, always do all three:**

1. Delete the `install_*()` function (or package-list entry) from the platform installer.
2. Add a `"<strategy>:<target>"` tombstone to the removal script of **every** platform that installed it, with a comment referencing the pull request that removed it. Not a commit hash from the feature branch: a rebase before merge rewrites it, which is how the `keychain` entries once came to cite a commit that never reached `main`.
3. Add any orphaned config directory to `.chezmoiremove`.

Strategies live in `.chezmoitemplates/lib-remove-dependencies.sh`, shared by Linux and Android (`apt`, `gh_extension`, `npm_global`, `path`, `pipx`), and inline in the Windows removal script (`npm_global`, `path`, `winget`). Every handler is idempotent and silent when the target is already absent.

`npm_global` removes the package from the active npm's tree and from the tree of every Node.js NVM installed, each with that Node's own `node` and npm. A package sits in whichever Node was NVM's default when this repository installed it, and an older Node stays installed for the projects that pin it, where `nvm use` puts its copy back on PATH: alien-a51 keeps Node v24 for the projects that pin it, and its tree still held the `pyright` and `typescript-language-server` copies left behind when Claude Code's language servers moved out of NVM's per-version trees on 2026-11-21 (see "Claude Code Language Servers"), while the active tree was v26's.

A removal that leaves its target behind is reported (`WARN: failed to remove ...`), never counted as removed. The Windows handlers decide that by checking whether the package or path is still there, not by the uninstaller's exit code, which can be 0 when nothing was removed. The scripts still exit 0, so a failed removal is not retried until the tombstone list changes.

`remove_path` refuses any target outside `$HOME` — these scripts run unattended, so never widen that guard. `make test ONLY=remove-dependencies` covers it and `npm_global` across NVM's Node versions, and `make test ONLY=remove-dependencies-windows` covers the Windows script (it needs `pwsh`, which CI installs).

See `.docs/dependency-lifecycle.md` for the rationale, including why Nix/home-manager was evaluated and rejected (it cannot cover Windows-native or Termux).

## JSON Patching (Modify-Templates, Not Scripts)

`~/.claude.json`, `~/.claude/.claude.json`, `~/.claude/settings.json` and mcphub's
`servers.json` are merged into, never overwritten, by `modify_` files that are chezmoi
**modify-templates**: chezmoi evaluates them itself, with the file's current content in
`.chezmoi.stdin`, and writes back what they output. They used to be bash scripts that
ran embedded Python, and on Windows they could never start: chezmoi picks an interpreter
from the file extension (`.json` has none), Windows has no `#!`, and the apply aborted at
`fork/exec …..claude.json: %1 is not a valid Win32 application`.

| Rule | Why |
|------|-----|
| The file carries `chezmoi:modify-template` and has **no** `.tmpl` suffix | With `.tmpl`, chezmoi renders it as an ordinary template first, where `.chezmoi.stdin` does not exist |
| Shared logic is pulled in with `includeTemplate`, not `template` | `.chezmoitemplates/` is not associated with a modify-template, so `{{ template … }}` fails with `not defined`. `.chezmoi.targetFile` is missing there too, which is why the MCP library takes the file name as an argument |
| Output `.chezmoi.stdin` unchanged when nothing managed is missing | Go maps keep no order, so `toPrettyJson` emits sorted keys. Passing the content through keeps the layout Claude Code wrote, and a real change is the only time a file is re-serialised |
| Compare with `toJson`, never `eq` on decoded values | A missing key decodes to `""`, and `eq` between a string and a bool is an error rather than `false` |
| Invalid JSON fails the template | The old scripts started from `{}` and replaced the file; failing leaves it for a person to repair |

`modify_dot_wslconfig` applies the same rules to an INI file, line by line (see "WSL Settings"),
`AppData/Roaming/Docker/modify_settings-store.json` to Docker Desktop's settings on Windows (see
"Docker Desktop Settings"), and `dot_aws/modify_config` to the AWS CLI's `~/.aws/config` on Windows,
which `make test ONLY=template-render` covers, since it reads 1Password (see "No Ciphertext in the
Repository", 8).

`make test ONLY=modify-scripts` runs each one through `chezmoi cat` in a sandbox, and fails when
any `modify_` file that chezmoi resolves for Windows is not a modify-template.

## MCP Servers

`.chezmoitemplates/lib-modify-mcp-servers.tmpl` declares the user-scope MCP servers once, and
`modify_dot_claude.json` and mcp-hub's `dot_config/mcphub/modify_servers.json` merge them in.
They come in groups, and `$groupsByOs` names the groups each platform gets:

| Group | Servers | Linux | Android |
|-------|---------|-------|---------|
| `remote` | `context7` (HTTP) | yes | yes |
| `browser` | `chrome-devtools` (npx) | yes | |

Windows gets no `~/.claude.json` at all: Claude Code is no longer installed there.

**Keep these:**

1. **A placeholder is a bare `${NAME}`.** Claude Code also expands `${NAME:-default}`, but
   mcp-hub reads the same list and looks that form up as a variable named `NAME:-default`, which
   in its default strict mode keeps the server from starting even when `NAME` is set. An unset
   `${NAME}` reaches the server as literal text, and `claude mcp list` reports `Missing
   environment variables`. For Context7 that means `Invalid API key` on every call until the
   `cred:CONTEXT7_API_KEY` field exists -- never a silent fall back to the anonymous tier, which
   is where Upstash appended instructions to install its CLI to query results in May 2026
   (upstash/context7#2663).
2. **No placeholder on a command line.** A value in `command` or `args` is readable by any local
   user in `/proc/<pid>/cmdline`, so tokens go in `env` (stdio) or `headers` (HTTP), which Claude
   Code fills in itself. Context7's README puts its key in `--api-key`; its local server reads
   `CONTEXT7_API_KEY` from the environment too.
3. **Prefer a vendor's remote server.** It starts no process -- a stdio server is spawned per
   Claude Code session, and on Termux each one counts against the phantom-process budget -- and
   runs no npm code on the machine. Context7's local server sends the same queries to the same
   backend, so it would buy no privacy.
4. **An npx server is pinned when its releases carry provenance.** `chrome-devtools-mcp` is
   published from GitHub Actions with SLSA provenance and bundles every dependency, so a pinned
   version is one attested tarball, while `@latest` runs whatever was published last at each
   session start. Bump the pin by hand; the next apply prints `[mcp-servers] set chrome-devtools`.
5. **Chrome DevTools runs a throwaway browser, shown wherever there is a display.** It starts
   through `dot_local/bin/executable_chrome-devtools-mcp-launch`, which adds `--headless` when
   neither `DISPLAY` nor `WAYLAND_DISPLAY` is set and passes the rest through untouched: the
   configs are rendered at apply, which cannot know whether a later session has a display. Each
   flag answers a failure or a leak:

   | Flag | Why |
   |------|-----|
   | `--isolated` | A temporary profile per session. The default profile admits one browser, so a second concurrent session would fail, and logins would carry across projects |
   | `--headless`, from the launcher only without a display | A headed Chrome cannot start without one, so tmux, SSH and the tailnet stay headless, while a WSLg desktop shows the window: a page can be watched, and signed in to by hand |
   | `--executable-path /opt/google/chrome/chrome` | Google's package, from `run_onchange_after_linux-011-setup-chrome.sh`. Left to search, Puppeteer on WSL goes on to Windows' Chrome through `cmd.exe` and cannot drive it |
   | `--redact-network-headers` | Every header outside DevTools' allowlist reads `<redacted>` -- `Authorization` and cookies, but custom `X-` headers too -- so the app's credentials stay out of the transcript. Response bodies are not redacted |
   | `--no-usage-statistics`, `--no-performance-crux`, `CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS` | Its three calls home: usage statistics to Google (on by default), page URLs to the CrUX API, and a daily npm check that a pin turns into noise |

   A session inherits its display from where it started, so a tmux server started on the desktop
   opens the window there even when attached over SSH. A display that is set but gone -- a tmux
   server on bare metal that outlived its desktop session -- keeps Chrome from starting at all,
   where `--headless` used to work: start Claude Code there with `DISPLAY` and `WAYLAND_DISPLAY`
   unset.

   OpenCode's `dot_config/opencode/opencode.json.tmpl` carries the same command, through the same
   launcher. It is Linux only: Termux has no supported Chrome, and Windows gets no MCP servers
   (`.chezmoiignore` keeps the launcher off both). It drives
   Google's package rather than Kali's `chromium`, which trailed the stable channel by five
   releases when this was written -- this is the browser Claude points at pages nobody vetted.
6. **Removing a server is explicit.** The merge never touches a server it does not manage, so a
   server deleted from its group would stay in every existing file. Its name goes into
   `$retiredByOs` for the platforms it was set on, and the next apply deletes it, printing
   `[mcp-servers] removed …`. Any entry under that name on those platforms was overwritten on
   every apply, so it is the repository's to delete; the same name elsewhere belongs to the user
   and stays. `github`, `azure-devops`, `sonarqube` and `kubernetes` were retired this way on
   2026-10-14 in favour of their CLIs, and `dot_claude/modify_settings.json` retires the
   `mcp__github__*` rule that pre-approved the first one's tools on Android.

To read the redacted headers in one project, add a server of the same name at local scope there,
keeping the rest of the flags:
`claude mcp add --scope local chrome-devtools -- chrome-devtools-mcp-launch npx -y chrome-devtools-mcp@1.10.1 --executable-path /opt/google/chrome/chrome --isolated --no-usage-statistics --no-performance-crux`.
Local scope replaces the user-scope entry whole, and it lives under the project's key in
`~/.claude.json`, which the merge never writes. `/mcp` switches a server off per project, a
choice Claude Code also keeps there, so an apply leaves it alone.

**Evaluated and left out** (2026-10-14), so that neither comes back without a new reason:

- **DBHub** (`@bytebase/dbhub`). Databases are per project, so a user-scope server fails at
  startup in every other session -- or, finding a DSN in the project's `.env`, connects
  read-write. Its read-only mode is a keyword filter over a per-transaction read-only mode, and it
  had three CVEs in 2026, two of them read-only bypasses. Let Claude use the database's own CLI as
  a read-only role, or commit a pinned server to that project's `.mcp.json`.
- **Serena** (`oraios/serena`). 2.0.0 defaults to an unsandboxed Python REPL that a repository's
  own `project.yml` can select, four code-execution fixes landed in four months (one still
  unreleased), it reports usage home at every start, and it writes `.serena/` into each
  repository; its language-server setup raises `Unknown platform` on Termux. Claude Code's LSP
  plugins (`gopls-lsp`, `pyright-lsp`, `typescript-lsp`, `jdtls-lsp`) cover the navigation it
  offers.

`make test ONLY=modify-scripts` covers what each platform gets, that mcp-hub receives the same list,
invariants 1 and 2 across every platform, the launcher in 5, and the retirements in 6;
`make test ONLY=chrome-devtools-launch` covers the launcher itself.

## Claude Code Language Servers

Claude Code's `LSP` tool -- definitions, references, hover, symbols, call hierarchy, and the type
errors it reports after each edit -- does nothing until a plugin names a language server and the
server is on `PATH`. On Linux, `.chezmoiscripts/run_onchange_after_linux-012-setup-claude-lsp.sh`
installs both halves:

| Plugin (`claude-plugins-official`) | Server it starts | Installed as |
|------------------------------------|------------------|--------------|
| `gopls-lsp` | `gopls` | `go install` into `~/.local/bin` |
| `typescript-lsp` | `typescript-language-server --stdio`, with `typescript` 6.x | `npm install -g` into `~/.local/share/claude-lsp`, linked from `~/.local/bin` |
| `pyright-lsp` | `pyright-langserver --stdio` | `npm install -g` into `~/.local/share/claude-lsp`, linked from `~/.local/bin` |

**Keep these:**

1. **The plugins are installed, not just enabled.** An `enabledPlugins` entry alone installs
   nothing -- on a fresh profile `claude plugin list` stays empty -- so the script runs
   `claude plugin install … --scope user`, which writes the entry too. A fresh profile knows only
   the built-in directory, so the script adds the `claude-plugins-official` marketplace first. The
   ids are that marketplace's because aifiles' `settings.json` and earlier project-scope installs
   use them, and two ids for one plugin would start two copies of its server.
2. **No server lives in a toolchain's per-version tree.** `dot_zshenv.tmpl` puts one Go's GVM
   pkgset on `PATH` (gvm's choice, else the newest: see "Go Resolution Must Agree With GVM") and
   NVM's default Node, so a plain `go install` would vanish at the next Go upgrade or `gvm use`,
   and a plain `npm install -g` at the next Node one. That is how both npm servers went
   missing on alien-a51: NVM's default moved from v24 to v26 on 2026-11-02, v26's tree received
   none of v24's packages, and this script, unchanged, never ran again, so Claude Code reported
   `pyright-langserver` not found. `gopls` goes into `~/.local/bin`, and the npm servers into
   `~/.local/share/claude-lsp`, reached through links in `~/.local/bin` -- the two servers only, so
   the prefix's `tsc` and `pyright` never shadow a Node's own. Both are plain JavaScript, run by
   whichever Node is on `PATH`; NVM's default npm still installs them, because another `npm` may be
   Windows' through WSL interop. The removal script tombstones the copies an earlier revision put
   into the current Node's tree: `.zshenv` puts NVM's bin ahead of `~/.local/bin`, so one left there
   would shadow the link in a shell that reads no `.zshrc`.
3. **TypeScript stays on 6.x.** typescript-language-server drives tsserver, and TypeScript 7 --
   the native port, npm's `latest` since July 2026 -- ships none. A project's own
   `node_modules/typescript` still wins; the fallback is the one in the servers' prefix, which
   typescript-language-server finds with `require.resolve` from its own path, so a TypeScript 7
   installed into NVM's tree cannot replace it.
4. **Every server is pinned** at the top of the script, so bumping one is an edit there, which is
   also what reruns the script on the next apply. npm runs with `--ignore-scripts`: none of these
   packages has an install script.
5. **No `-y` and no terminal.** None of these plugins runs a command to install; one that started
   to fails here instead of running unattended.
6. **The regular profile only.** The script unsets `CLAUDE_CONFIG_DIR`, so an apply run from inside
   a session on another profile cannot put plugins into that profile.
7. **A failure fails the apply.** A server that does not install keeps its plugin out, and the run
   exits non-zero so the next apply retries it; a machine without `claude` fails the same way.
8. **aifiles mirrors the result.** On Linux, the aisync hook that runs after this script (see "AI
   Rules Sync") takes aifiles' `settings.json` whole on a device's first sync, dropping whatever only
   the live file has, and a later change on both sides is left for someone to settle. That copy
   therefore lists the same three plugins and the marketplace: add a plugin in both places.

It is Linux only. Windows work happens inside WSL. On Termux, Claude Code starts a server itself,
not through a shell, with `LD_PRELOAD` parked (see "Android Performance"), so the two servers that
are `#!/usr/bin/env node` scripts would hit the `bad interpreter` failure described there --
unverified on a device, which is why it is not attempted. Java's `jdtls-lsp` is left out: Eclipse
JDT LS needs a Java 21 runtime and starts a JVM in every session that opens a `.java` file.

`make test ONLY=claude-lsp` covers 1 to 7 against stubbed `go`, `npm` and `claude` -- 2 including NVM's
default moving to a Node whose tree is empty, and a link left pointing elsewhere -- and the first
apply's bash, which has to find GVM's newest Go and NVM's default Node on its own.

## Shared Install Library

`.chezmoitemplates/lib-install-deps.sh` holds the install functions whose body is correct on both Linux/WSL and Android without a conditional: `command_exists`, `install_oh_my_zsh`, `install_sdkman`, `install_nvm`, `install_fly_cli`, `install_sentry_cli`, `install_neon_cli`, `install_chlog`, plus the `run_remote_installer` helper they use to download an installer script to a temp file and run it (never pipe `curl` into `bash`; without `pipefail` an HTTP error page runs silently). Both dependency installers pull it in with `{{ template "lib-install-deps.sh" }}`, which is the only reason the Linux installer is a `.sh.tmpl`.

Keep platform-specific provisioning in the platform installers: apt repositories versus binary downloads (`gh`, `kubectl`), upstream install scripts versus source builds (`terra`, `dev-toolkit`, `aisync`), pyenv versus Termux's native Python. A function moves into the library only when the same body is right on both platforms. The library is pure bash (no template directives), so `make lint ONLY=shellcheck` lints it as a plain `.sh` file, and its messages use the `[install-deps]` prefix.

`install_chlog` builds chlog with `go install` from upstream's module, `github.com/luizjhonata/chlog`, at a pinned tag, stamping the version upstream's release builds carry so that a later run tells the pinned build from an older one, into `~/.local/bin` (a GVM pkgset belongs to one Go version, and `PATH` holds one at a time). Not from the `rios0rios0/chlog` fork: it only adds a `.gitignore` change, and its `go.mod` still names upstream, so it cannot be installed under its own name. On Termux the local build is a `GOOS=android` binary, which needs no wrapper. `make test ONLY=chlog` covers it against a stubbed `go`.

Oh My Zsh is installed with `--unattended` on both platforms, so the login shell is switched explicitly right after it, and only when the install succeeded: `usermod` on Linux, Termux's `chsh -s zsh` on Android. Every remote installer in the library (Oh My Zsh, SDKMAN, NVM) goes through `run_remote_installer`, which forwards extra arguments to the script; do not reintroduce `sh -c "$(curl ...)"`, because a failed download becomes an empty command that exits 0. On Termux `install_nvm` keeps the native `nodejs` package and only enables corepack; the check is on Termux's prefix, not on where `npm` resolves from, because WSL exposes Windows' `npm` through PATH interop.

## Flutter SDK (Symlinks, Not PATH)

Both dependency installers carry an `install_flutter`, and the two bodies are different on purpose — they stay out of `lib-install-deps.sh` for the reason that file states.

| Platform | Source | Where | Reached through |
|----------|--------|-------|-----------------|
| Linux/WSL | The official Linux x64 tarball. `releases_linux.json`'s `current_release.stable` names the release, which carries the archive path and its SHA-256, so the download is pinned to what Google published rather than to a version this repository would have to bump — the same shape as `install_gvm` resolving Go from go.dev. | `~/.local/share/flutter` | `~/.local/bin/flutter` and `~/.local/bin/dart`, symlinks into the SDK |
| Android/Termux | Flutter publishes no Linux arm64 host SDK. `GeneralKaos666/flutter-for-termux` packages mumumusuc's bionic cross-build as a Termux `.deb`; it is pinned to a version and a SHA-256 that is **integrity-only — an accepted, recorded risk**: computed from the inspected file, and corroborated by the package's own identity (a git checkout at tag `3.47.5` = `6a19cca5`, engine `af7e796e16`, Dart 3.13.4 — all equal to Google's release). `Pre-Depends: x11-repo` is why the installer enables that repository first. | `$PREFIX/opt/flutter` | Two bash wrappers in `~/.local/bin` that name Termux's bash, because the SDK's own launchers are `#!/usr/bin/env` scripts and that path needs termux-exec to start |

**Expect the Android pin to need bumping: upstream replaces the asset under a fixed tag.** The first pinned digest stopped matching a day after it was committed — GitHub's API reports the `3.47.5` asset created `2026-09-20T02:02Z` against a release published `2026-09-19T02:47Z`, and the two releases before it show the same gap (`3.47.4` published 09-12, asset 09-18; `3.47.3` published 09-10, asset 09-11), where everything up to `3.47.2` had its asset within seconds of publishing. The replacement carried an identical engine revision, framework commit and Dart version, so it is a CI rebuild whose tar/xz bytes are not reproducible rather than a change of content — but the digest moves either way, so `does not match the pinned SHA-256` is the **expected** failure mode here, not a discovery. Re-run the in-package corroboration before bumping; a fresh download proves only that GitHub served what GitHub currently holds. **Nothing bounds the risk of a bad bump**: the control archive carries no maintainer scripts, so `dpkg` runs nothing, but the installer executes the payload itself moments later (`flutter --version`, `precache --web`) and puts `dart`/`flutter` on `PATH` for every later shell. The corroboration is the whole of the defence, which is why it is not optional.

**Why links in `~/.local/bin` and not a PATH entry in `dot_zshenv.tmpl`.** `~/.local/bin` is prepended by `.zshenv` *and* again by `.zshrc`, independently, so a PATH entry for the SDK would have to win against it twice — and a `dart` in `~/.local/bin` that is not the Flutter one is exactly what `flutter doctor` warns about: two Dart SDKs whose versions drift. The SDK's launchers resolve symlinks before locating the SDK (`follow_links` in `bin/flutter`), so the links are the supported shape, and an existing `~/.local/bin/dart` pointing anywhere else is repointed with a line saying so.

**The version marker is `bin/cache/flutter.version.json`, never the top-level `version` file.** 3.47 ships with `omit-legacy-version-file`, so that file does not exist, and an empty read sent every apply back through the 1.4 GB download (measured: 3m33s per re-run). The marker is dropped and rebuilt after `flutter upgrade`, because the tool rewrites it only when the git revision changed — a marker stale for any other reason would otherwise trigger the upgrade branch on every apply.

**The package cannot unpack until `$PREFIX/share/flutter` exists.** Its data archive names `usr/share/flutter/manifest.json` but carries no directory entry for that parent, and dpkg creates no implicit parents — it extracts in archive order — so the unpack aborts with `unable to create '…/manifest.json.dpkg-new' …: No such file or directory`, which apt then reports as nothing but `dpkg returned an error code (1)` with the real line scrolled off above a wall of `Unpacking …`. `install_flutter` therefore `mkdir -p`s it before handing the file to apt. The archive orphans three further parents (`$PREFIX/bin`, `$PREFIX/etc/profile.d`, `/data`), all of which a Termux install already has; the set is a property of the pinned bytes rather than of the version, so re-derive it when bumping the pin with the one-liner in the comment at that `mkdir`.

**Android is verified on a device (2026-09-20), up to `flutter --version`.** It reports framework `6a19cca564`, engine `af7e796e16` and Dart 3.13.4 — the same triple the pin was corroborated against — after a first run that builds the flutter tool from source and resolves its dependencies (~2 min, network). That run is also what writes `bin/cache/flutter.version.json`, so the version marker does not exist between the `apt install` and the first successful launch — which is why the cached `.deb` is deleted only once that launch answers, and not on the line after `apt install` where the `rm` first sat. An apply interrupted in that window, or one where `flutter --version` fails outright, re-installs from the file instead of re-fetching 615 MB. `precache --web` and the `~/.local/bin` wrappers remain unexercised. The function was written from `dpkg-deb -I`/`-c` of the package (no maintainer scripts; 21,475 files; a bionic Dart VM, so no termux-etc wrapper; the `linux-arm64` engine including `flutter_tester`, and no web SDK, which `precache --web` fetches). `flutter --version` is the hard check; `precache --web` is reported and not fatal, because an artifact the custom engine cannot fetch would fail every apply forever. Termux's own `dart` package sits in `languages` as the baseline for `dart format` whether or not the SDK starts. Flutter's bundled `dart` shadows it through `~/.local/bin` only after the SDK answered.

## yq Is mikefarah's, Not Kali's

`make lint ONLY=syntax` and CI validate YAML with `yq eval`, the syntax of
[mikefarah's yq](https://github.com/mikefarah/yq). Kali's apt package named `yq` is a different
tool -- kislyuk's Python wrapper around jq (`yq 3.x`, shipping `xq` and `tomlq` too) -- which has
no `eval`, so on a machine that took `yq` from apt every YAML file failed the lint whatever its
content.

| Half | Mechanism |
|------|-----------|
| Install the right one | `install_yq` in the Linux installer downloads the pinned release into `~/.local/bin/yq`, checks it against a SHA-256 pinned per architecture, and skips only when that file already reports the pinned version -- `command -v yq` would find the Python one and skip |
| Drop the wrong one | `"yq"` is out of the apt list, and an `apt:yq` tombstone removes the package where it is installed (it needs passwordless sudo, as every `apt:` entry does) |

**Do not put `yq` back into the Linux apt list.** Termux's `yq` package is mikefarah's, so Android
keeps it from apt, and Windows installs no yq at all. CI pins its own copy in
`.github/workflows/validate.yaml`. To bump the installer's pin, take both builds' SHA-256 from the
release's `checksums` file, whose columns `checksums_hashes_order` names. `make test ONLY=yq` covers the
install against a stubbed `curl`, with the Python yq on PATH.

## One Interpreter Per Python CLI (pipx, Not pip)

On Linux/WSL, every Python **application** this repository installs goes through
pipx, never `pip install`. `install_pipx_app` in
`run_once_before_linux-002-install-dependencies.sh.tmpl` is the entry point for every
application that has to be migrated out of the shared pyenv environment;
`install_azure_cli` and `install_oci_cli` are one line each on top of it.

`install_ggshield` is the deliberate exception, and the only one: it calls
`python -m pipx install` / `python -m pipx upgrade` directly, because it was never
`pip install`ed (there is nothing to migrate) and it re-upgrades on every apply,
which `install_pipx_app` does not express. A new Python CLI goes on
`install_pipx_app` unless it needs that upgrade-on-every-run behaviour — do not add
a third way of installing one.

The reason is that pip resolves each command against only that command's
dependency graph — it does not look at unrelated distributions already present in
the environment. Two applications in one interpreter therefore share a single
dependency namespace, and the second install silently moves a pin the first one
depends on, reporting the damage only after writing it:

```
ERROR: pip's dependency resolver does not currently take into account all the
packages that are installed. [...] msal 1.35.0b1 requires cryptography<49,>=2.5,
but you have cryptography 50.0.1 which is incompatible.
```

That was `pip install oci-cli` pulling `cryptography` past the bound azure-cli's
`msal` declares. **Do not fix a collision like that by pinning it.** The pin holds
until the next release moves, and the same environment had already produced a
second one (`websocket-client 1.9.0` against azure-cli's `~=1.8.0`). Separate
venvs remove the shared namespace that produces them.

Three things about the migration are load-bearing, each of them a way this fails
quietly rather than loudly:

| Rule | Why |
|------|-----|
| pipx install first, remove the shared-environment copy second | A failed download then leaves a working CLI behind instead of none |
| Verify the entry point resolves *into* the pipx venv, and `--force` when it does not | pipx refuses to overwrite a command it does not own and reports that as a note, not a failure — so the package installs while its command goes on resolving elsewhere. `~/.local/bin/oci` was such a squatter, left by Oracle's `install.sh` |
| An unreadable pipx layout fails verification, never skips it | Guarding the check on a non-empty `PIPX_BIN_DIR` would turn "cannot verify" into "verified", and the uninstall below would then remove the only working copy — the exact outcome the check exists to prevent, reported as success |
| A failed `pip uninstall` is fatal, not a warning | The shared environment keeps its console script and `pyenv rehash` keeps the shim, so every later shell runs the conflicted copy while the script claims isolation |
| `pyenv rehash` after the `pip uninstall` | `$PYENV_ROOT/shims` sits ahead of `~/.local/bin` on PATH, so a stale shim keeps shadowing the pipx entry point and the machine goes on running the conflicted copy |

**Remove only the distribution that owns the console scripts** (`azure-cli`,
`oci-cli`) — those are what `pyenv rehash` turns into shims. Everything else the old
route pulled in stays behind as an orphan, because uninstalling a closure risks
taking packages other tools still import. `oci` is the clearest case: it is the
Oracle SDK, importable by user code, owns no console script, and removing it would
buy nothing.

A `return 1` from any of this is invisible on its own — the installer has no
`set -e`, so execution falls through and the last command decides the exit status.
The verified installers are therefore called through `verify`, which collects
failures and exits non-zero at the end: collecting keeps one failure from skipping
the dozen installers after it, and the non-zero exit is what makes the failure
self-healing, since chezmoi records a `run_once_` script's state only on success and
retries the whole installer on the next apply.

Android still uses `pip install` for both CLIs. Its installer carries build
workarounds that live in the shared environment — a pre-built `crc32c` wheel, a
patched `psutil` source tree, `SODIUM_INSTALL=system` — none of which survive into
a fresh pipx venv unmodified. Moving Termux over is its own change.

## NVM Resolution Must Agree With NVM

`dot_zshenv.tmpl` picks the Node version for every shell by resolving NVM's
`default` alias itself, because `nvm.sh` is too slow to source on every shell
start. That resolution has to reach the same version the real `nvm` would.

**"Newest installed" is not that version.** NVM's aliases form a chain —
`default` → `lts/*` → `lts/<codename>` → `vX.Y.Z` — and a machine that ever
installed a non-LTS Current release keeps it in `versions/node`, where a version
sort ranks it above the LTS the chain points at.

The consequence is invisible, which is what makes it worth a test. Global npm
packages live inside the active version's tree, so the dependency installer (which
runs the real `nvm`) puts `sentry` and `neon` under the LTS, while a shell that
picked the higher Current release sees none of them. Every one of those
CLIs is installed correctly and missing from PATH, and nothing anywhere reports an
error — `install_codex_cli` had been running `npm install -g @openai/codex`
successfully into a tree the user's shell never looked at.

Two halves keep it fixed, and both are needed:

| Half | Mechanism |
|------|-----------|
| The shell picks what NVM picks | `dot_zshenv.tmpl` follows the alias chain to a concrete version (with a hop budget, since `nvm alias` permits cycles), honours `system` by leaving PATH alone, and falls back to the newest installed version only when resolution genuinely fails |
| An LTS bump carries the CLIs with it | `carry_npm_globals` installs every global package of the version `install_nvm` leaves into the new LTS, one `npm install -g --ignore-scripts` per package at the version it had, since a new major otherwise starts with an empty global tree. A first install has nothing to carry: `nvm current` prints `none`/`system` |

**The switch fails loudly, once, and is retried once.** nvm's own `--reinstall-packages-from` put
every package into one `npm install -g`, install scripts included, so one failure carried none of
them, and `nvm install` ignored the outcome: when alien-a51's default moved from v24 to v26 on
2026-11-02, v26's tree received none of v24's packages, and nothing said so. Now:

- Every package that does not come across is named, with the command that installs it.
- A switch that goes wrong -- the LTS that does not install, or a package that does not come
  across -- fails the run once: `install_nvm` returns non-zero and the installer calls it through
  `verify`, so the next apply retries it. When the retry goes wrong too, it only warns, and the run
  goes on. The installer takes 45-120 minutes, and a package that can never install, such as a
  version since unpublished, would otherwise re-run it on every apply.
- `$NVM_DIR/.dotfiles-lts-switch` holds the switch until it is done: `from=` the version to carry
  from, and `failed=1` once a run failed it. It is written before the LTS installs and removed when
  the switch is done or given up, because the retry finds the new LTS already current and would
  otherwise carry nothing. A package the new tree already has is skipped, so a retry installs only
  what is missing. Deleting the file gives a switch up by hand.
- npm and corepack are never carried (each Node ships its own), and neither is a package linked
  with `npm link` or one whose command is already in `~/.local/bin`; both are named. That
  directory holds this repository's builds (Claude Code's native `claude`, the language servers'
  links), and `.zshenv` puts NVM's bin ahead of it, so a carried copy, such as the npm package
  Claude Code replaced, would shadow them in every shell that reads no `.zshrc`.
- Once the carry-over is done, the old version is named with the `nvm uninstall` that removes it,
  unless NVM's default still resolves to it. It is never removed unattended: a project may pin it.

`make test ONLY=nvm-resolution` covers the resolver, including the exact shape that
produced the bug: an LTS and a newer Current release installed side by side;
`make test ONLY=install-nvm` covers the carry-over.

## Go Resolution Must Agree With GVM

`dot_zshenv.tmpl` puts a Go on `PATH` for every shell, because gvm's loader is sourced by `.zshrc`
alone, and `make`, scripts and Claude Code's Bash tool read no `.zshrc`. gvm's choice reaches those
shells anyway: `gvm use`, the `.go-version` its `cd` hook follows, and the default its loader
restores in every interactive shell all export `gvm_go_name` with `GOROOT`, `GOPATH` and a `PATH`
led by that Go, and a child inherits all of them. The block follows that choice:

| The shell inherited | The block puts first |
|---------------------|----------------------|
| `gvm_go_name` naming an installed version | that version, with the pkgset `gvm_pkgset_name` names, or the version's `global` one once that pkgset is gone |
| `gvm_go_name=system` and a `GOROOT` that holds `bin/go` | the Go that `GOROOT` names: gvm's installer leaves `gos/system` empty and records the Go it found in `environments/system` |
| no selection, or one whose version was uninstalled | the newest installed version |

**"Newest installed" is not gvm's choice.** Until 2026-12-16 the block always put the newest
installed Go first and left the inherited `GOROOT` alone. A shell started from one where gvm had
chosen another version -- a default older than the newest, a `gvm use`, or a Go installed after
the parent started -- then ran one version's `go` against the other's standard library, and every
build failed with `compile: version "go1.27.4" does not match go tool version "go1.27.5"`.

**Keep these:**

1. **Never export `GOROOT`; it is gvm's.** An inherited `GOROOT` that is not the root of the `go`
   the block puts first -- a version since uninstalled, or one that disagrees with `gvm_go_name` --
   is unset, and `go` then finds its root from its own binary.
2. **A named pkgset's `GOPATH` is gvm's list.** `gvm pkgset use` exports
   `<pkgset>:<the version's global pkgset>`, so the block writes `GOPATH` only when its first entry
   is not the selected pkgset.
3. **An interactive shell ends on gvm's default, as before.** `.zshrc` sources gvm's loader after
   this block, and the loader unsets `GOROOT`, `GOPATH` and `gvm_go_name` and exports its default
   again. One thing differs, and only in an interactive shell started from one where gvm had chosen
   a version other than the newest: the entries the block leaves on `PATH`, behind the loader's,
   are that version's rather than the newest's.
4. **Switching toolchains is no reason to avoid `GOROOT`.** The block once said an exported
   `GOROOT` broke the switch to the toolchain a `go.mod` asks for. `go` sets or clears `GOROOT`
   itself before it re-executes another toolchain (`execGoToolchain` in
   `cmd/go/internal/toolchain`); the error quoted there was the mismatch above.

`make test ONLY=gvm-resolution` runs the block, taken from the Linux render, against a stand-in
gvm -- its loader, `gvm use` and `gvm list`, and the environment files gvm 1.0.22 writes -- and
fake `go` binaries that fail a build, as the real compiler does, when `GOROOT` is not their own
root. It covers every row above, a deleted pkgset, 1, 2, interactive shells before and after
`gvm use` (3), a machine without gvm, and the Android render, which carries no block.

## npm Is the Latest, So Claude Code Is the Native Build (Linux)

`install_nvm` upgrades npm with `nvm install-latest-npm` after the LTS, whether that LTS was
already installed or not: Node ships the npm that was current at its release, and every
`npm install -g` after it printed `New major version of npm available!`. The latest npm is 12,
which blocks the install scripts of global packages by default, and that is why Claude Code on
Linux is Anthropic's native build (`claude.ai/install.sh`, behind `~/.local/bin/claude`) and not
the npm package. The package's postinstall is what copies the native binary over its
`bin/claude.exe` placeholder, so under npm 12 `claude` is a 500-byte stub that exits 1 with
`claude native binary not installed`, and Claude Code's own updater, which runs a plain
`npm install -g`, reports `native_binary_missing`. The native build updates itself without npm.

**Keep these:**

1. **Every other global npm install passes `--ignore-scripts`.** None of those CLIs needs its
   scripts, so npm 12's block costs nothing; one that does needs another route, as Claude Code
   did. An `allow-scripts` entry would not be that route here: npm 12 reads it from `~/.npmrc`
   (`private_dot_npmrc.tmpl`, rendered from the device note's `npm:` items) or the environment, and
   ignores it in npm's global config file.
2. **`install_claude_cli` checks the launcher, not `command -v claude`**, so a machine still on the
   npm package gets the native build too.
3. **The native build is installed before the npm package is removed.** `install_claude_cli` is
   called through `verify`, so a failed install fails the apply before
   `run_onchange_after_linux-006` reaches its `npm_global:@anthropic-ai/claude-code` tombstone,
   which would otherwise leave the machine without any `claude`.
4. **`~/.local/bin` is on PATH for the installer**, so `claude install` prints no note about adding
   it to an rc file: chezmoi owns `~/.zshrc`, and `dot_zshenv.tmpl` already puts it on PATH. The
   one rc-file edit `claude install` makes, removing an `alias claude=` that points at Anthropic's
   old local install, matches nothing in the managed `.zshrc`, whose `claude` is a function.

Android is unaffected: its Claude Code is the musl build behind the `claude` wrapper (see "Android
Wrapper Timing"), and its Node is Termux's `nodejs`, whose npm `install_nvm` leaves alone.

`make test ONLY=install-nvm` covers the npm upgrade on both branches and its order, before the
carry-over's first install;
`make test ONLY=claude-install` covers 2 and 3 against a stubbed installer.

## Important Timing Constraints

Dependency installation scripts (`.chezmoiscripts/run_once_before_*-install-dependencies.*`) take **45-120 minutes**. Never cancel them mid-execution. Use timeouts of 120+ minutes when running full installations.

### Android Wrapper Timing

On Android, tool wrappers (`op`, `gh`) **must be `run_once_before` scripts**, NOT chezmoi-managed files under `dot_local/bin/`. This is because `run_once_before` scripts execute before chezmoi applies managed files. The install-dependencies script (`run_once_before_android-002`) calls `op` and `gh` during installation — if these wrappers were chezmoi-managed files, they wouldn't exist yet when the install script runs, causing crashes.

The wrapper scripts follow a strict execution order:
1. `android-001-create-wrapper.sh` — generic `termux-etc-seccomp` wrapper (all tool wrappers depend on this)
2. `android-001a-create-op-wrapper.sh` — `op` wrapper (needed by chezmoi templates)
3. `android-001b-create-gh-wrapper.sh` — `gh` wrapper (backs the `gh_linux_arm64` binary installed in step 7)
4. `android-001c-create-golangci-lint-wrapper.sh` — `golangci-lint` wrapper (backs the `golangci-lint_linux_arm64` binary installed in step 7)
5. `android-001d-create-acli-wrapper.sh` — `acli` wrapper (backs the `acli_linux_arm64` binary installed in step 7)
6. `android-001e-create-claude-wrapper.sh` — `claude` wrapper for Claude Code's `linux-arm64-musl` build (handles the background `patchelf`-aware auto-updater; first-time bootstrap is still manual via `examples/claude-code.md` in `rios0rios0/termux-etc-redirect`) It parks `LD_PRELOAD` in `TERMUX_ETC_LD_PRELOAD` instead of dropping it (see below) and takes `termux-wake-lock` before the `exec`. It also writes `~/.local/bin/claude-zsh`, the `CLAUDE_CODE_SHELL` launcher that restores the parked value before each tool-call zsh starts (see below).
7. `android-002-install-dependencies.sh.tmpl` — installs binaries and extensions

The generic `termux-etc-seccomp` wrapper is the only exception — it exists as BOTH a bootstrap script (for timing) AND a chezmoi-managed file (`dot_local/bin/executable_wrapper`) to keep it updated on subsequent applies.

## Android Performance (Termux)

Android 12+ includes a **Phantom Process Killer** that enforces a system-wide limit of ~32 forked child processes. Claude Code spawns many Node.js children, so running 3+ sessions causes `[Process completed (signal 9)]` — this is SIGKILL from the phantom killer, not OOM. It trims the oldest processes first, so its first victims are the session's login shell, `ssh-agent` and the `op` daemon, not the process that crossed the limit.

**Fix (no root required):** `adb shell settings put global settings_enable_monitor_phantom_procs false`. Developer Options' `"Disable child process restrictions"` (Android 14+) turns off the same flag, but only through the `persist.sys.fflag.override.settings_enable_monitor_phantom_procs` property, which Settings resets to `true` when Developer Options is turned off; the `Settings.Global` value takes precedence over that property and outlives it. Termux can be its own ADB host: `pkg install android-tools`, turn on Wireless debugging (it needs a Wi-Fi network, not mobile data), then `adb pair 127.0.0.1:<port> <code>` with the port and code from "Pair device with pairing code", and `adb connect 127.0.0.1:<port>` with the port on the Wireless debugging screen. Termux's `adb` has no mDNS, so both ports come from those screens. Check the result with `adb shell settings get global settings_enable_monitor_phantom_procs`: from Termux itself `settings get` is refused on Android 16 (it needs `MANAGE_USERS`), and the property alone can read `true` while the killer is off.

**Supplementary:** Run `termux-wake-lock` to prevent deep sleep. Use `tmux` instead of multiple Termux tabs to consolidate process trees.

**Environment tuning** (set in `dot_zshenv.tmpl`, Android-only):
- `UV_THREADPOOL_SIZE=16` — increases Node.js libuv thread pool from default 4, critical for Claude Code I/O
- `MALLOC_ARENA_MAX=2` — reduces glibc memory arena fragmentation on mobile
- `DBUS_SESSION_BUS_ADDRESS=disabled:` — blocks D-Bus session autolaunch. Without it, tools run through `termux-etc-seccomp` (`op`, `gh`, `acli`, `claude`) leak a `dbus-daemon --session --fork` that reparents to PID 1 and is never reaped, silently consuming the ~32-process phantom budget until any new subprocess trips the killer. `op` is the likeliest source (leaked daemons appeared in the same second as its `op-daemon.pid`), but the guard covers every wrapped tool

**`LD_PRELOAD` contract with `termux-etc-mount`:** the musl Claude binary cannot load Termux's bionic preload shims, so the wrapper and `termux-etc-mount` both move `LD_PRELOAD` to `TERMUX_ETC_LD_PRELOAD` before the `exec`. Two things hand it back, and each covers a case the other cannot, because an export from inside a running shell reaches only that shell's children, never the shell itself:

| Where the shims come back | Mechanism |
|---------------------------|-----------|
| In the tool-call shell itself | The wrapper exports `CLAUDE_CODE_SHELL=~/.local/bin/claude-zsh` (both files come from `001e`). Claude Code accepts the override because the path contains `zsh` and is executable, and derives the shell type and rc file from that string; the launcher restores the variable and `exec`s the real zsh, so `termux-exec` is mapped before the shell's first `execve`. This is what lets a tool call exec `sentry` or any other npm bin directly: those keep their `#!/usr/bin/env node` shebang, and the kernel resolves it only through the caller's preload. The launcher also drops the `NODE_EXTRA_CA_CERTS` the wrapper sets for Claude's own musl Node, which bionic Node never needs and the Sentry CLI warns about on every run |
| In everything a shell spawns | The Android block of `dot_zshenv.tmpl` re-exports the parked value (falling back to `termux-exec` alone when nothing was parked). On its own this half fixed `make` targets and pipelines scripts — children of the shell — but not a script exec'd straight from the tool call, which failed with `bad interpreter: /usr/bin/env` while `zsh -c 'sentry --version'` worked. It stays for a `termux-etc-mount` run by hand, an SSH login and an older wrapper |

Keep the variable name in step with `rios0rios0/termux-etc-redirect`; a `CLAUDE_CODE_SHELL` already in the environment wins over the launcher.

**The other half of that contract — `claude-exec-shim`:** restoring `LD_PRELOAD` in the tool-call shell re-breaks the one thing that runs the musl binary *from* that shell. Claude Code appends its own `grep` and `find` functions to the shell snapshot it sources into every tool call, and both run the Claude Code binary itself under another `argv[0]` (`ARGV0=ugrep "$CLAUDE_CODE_EXECPATH" …`, `ARGV0=bfs …`), because that binary is multi-call and dispatches on `argv[0]` alone. `$CLAUDE_CODE_EXECPATH` points straight at the musl build, so with `LD_PRELOAD` back every `grep` and `find` in a tool call exits 127 with eleven `symbol not found` lines. Three properties decide the fix:

| Property | Consequence |
|----------|-------------|
| The snapshot's functions are appended *after* `~/.zshenv` is sourced | Defining `grep`/`find` in an rc file cannot win — the snapshot's definitions always override them |
| Claude Code picks the functions' body with a server-side flag (`tengu_playful_dusk` in 2.1.332). With it off they read `$CLAUDE_CODE_EXECPATH` at call time, after `~/.zshenv` has run; with it on they inline `process.execPath`, the musl binary itself, then `~/.local/bin/claude` | Repointing `$CLAUDE_CODE_EXECPATH` covers the first body only, and nothing in a shell can redirect the second, so the musl loader has to stop reading `LD_PRELOAD` itself (below) |
| The kernel replaces `argv[0]` with the interpreter path when it runs a `#!` file | A wrapper *script* cannot sit in between: `ugrep` would be lost and the binary would start as the Claude CLI. Only a real executable passes `argv` through untouched |

So `.chezmoiscripts/run_after_android-007-build-claude-exec-shim.sh` compiles a ~30-line C program to `~/.local/bin/claude-exec-shim`, and `dot_zshenv.tmpl` points `$CLAUDE_CODE_EXECPATH` at it while parking the real path in `TERMUX_CLAUDE_EXEC_TARGET`. The shim parks `LD_PRELOAD` under the same `TERMUX_ETC_LD_PRELOAD` name and `execv`s the target with `argv` untouched. It is the `claude` wrapper's job done at a level where `argv[0]` survives — the wrapper stays in charge of the CLI itself (`termux-etc-mount`, wake lock, updates), which the shim deliberately does not do, because `ugrep` and `bfs` are leaf processes that need no `/etc` redirection.

Both guards in the `.zshenv` block matter: a shell nested under a tool call inherits the repointed value and must not park the shim as its own target, and a missing shim (an apply that has not built it yet) must leave `$CLAUDE_CODE_EXECPATH` alone. `clang` is why this is a `run_after_` script rather than a `run_once_before_` wrapper — it is installed by `run_once_before_android-002`, so the build cannot happen before it.

**The fix that holds for both bodies — the loader:** every one of those calls, and the wrapper's own launch, goes through `~/.local/musl-loader/lib/ld-musl-aarch64.so.1`, so `.chezmoiscripts/run_after_android-012-patch-musl-loader.sh` makes that loader ignore `LD_PRELOAD`. musl reads its preload list with `getenv("LD_PRELOAD")`, the one copy of the string in the binary; the script turns its last byte into `=` (`LD_PRELOA=`), and musl's `getenv` returns NULL for any name holding `=`, so no environment can match it. It patches a copy, renames it over the loader (a running Claude keeps the inode it mapped), then runs the newest installed version as `ugrep --version` with Termux's preload in place, dropping entries that no longer exist, and puts the original back if that fails; anything but exactly one NUL-terminated `LD_PRELOAD` is left alone with a warning. It re-runs on every apply because the loader is seeded outside this repo (termux-etc-redirect's `examples/claude-code.md`), and seeding it again brings back an unpatched copy. Programs the musl binary starts still inherit `LD_PRELOAD`, so a bionic one (`find -exec`) keeps termux-exec, which the shim's parking took away. With the loader patched the shim and the repointed `$CLAUDE_CODE_EXECPATH` are redundant; they stay as the fallback for a loader the patch could not reach.

**Diagnosing a phantom kill:** from Termux, `ps -A -o pid,ppid,etime,args` lists only Termux's own processes, and every one of them is a phantom (the app process itself is hidden from its children), so its line count is the budget in use. An idle tab running Claude Code holds about 10: the login zsh, powerlevel10k's gitstatus wrapper, `gitstatusd` and two prompt workers per tab, plus `ssh-agent`, the `op` daemon, and the Claude wrapper and binary. At ~30 you are saturated regardless of free RAM — check `free -m` to rule out real memory pressure, then look for orphans (`ppid == 1`) that should have been reaped. The kill itself is in the system log: `adb logcat -d -b events | grep 'Trimming phantom'` (`am_kill`) or `adb logcat -d -b system | grep 'Killing PhantomProcessRecord'`, and `adb shell dumpsys activity processes | grep PhantomProcessRecord` lists every app's phantoms, which share the one budget.

**Manual Android settings:** Exclude Termux from battery optimization (`Unrestricted`), set animation scales to `0.5x`, enable RAM Plus if available.

### Never Let a Go Module Cache Land in `$TMPDIR`

Termux clears `$TMPDIR` from `TermuxService.onDestroy()`. That routine collects one stack trace per entry it fails to delete and then stringifies the whole batch, so a directory full of undeletable files turns app shutdown into an `OutOfMemoryError` — the heap growth limit is 256 MB and ~16k failures produced a 98 MB string. It runs on the UI thread, too, so far fewer failures still stall it past the 5-second input timeout: 1,684 undeletable directories made every exit an ANR (`Input dispatching timed out`, with `TermuxService.onDestroy → clearTermuxTMPDIR → Logger.logErrorExtended` waiting on the GC in each trace), and Android killed the app each time. `adb shell dumpsys activity exit-info com.termux` lists those kills, and `adb shell dumpsys dropbox --print data_app_anr` holds their traces.

Go module caches are exactly that kind of directory: entries are written as `0400` files inside `0500` directories, and unlinking a child needs its *parent* writable, so `rm -rf` fails with `EACCES` on every one. Anything cleaning `$TMPDIR` hits the same wall.

They get there because Go derives `GOMODCACHE` from `GOPATH`, and the pipelines Go scripts set `GOPATH="$(pwd)/.go"` when it is unset. Run `make test` with a cwd under `$TMPDIR` — Claude Code scratchpads live at `$TMPDIR/claude-<pid>/...` — and the cache is created there.

| Part | Mechanism |
|------|-----------|
| Prevention | `dot_zshenv.tmpl` exports `GOMODCACHE="$HOME/go/pkg/mod"`, so no `GOPATH` a script picks can move the cache |
| Writable entries | On Android, `dot_zshenv.tmpl` also exports `GOFLAGS=-modcacherw`, so the entries Go writes to the cache stay deletable, and so does any copy of them (`cp -r` keeps the modes) |
| Cleanup | `.chezmoiscripts/run_after_android-005-prune-tmp-modcache.sh` chmods and removes any `*/pkg/mod` still found under `$TMPDIR` |

All three are needed: the pin cannot retroactively remove caches left by older revisions, nor reach a tool that exports its own `GOMODCACHE`, and neither the pin nor the sweep sees module sources copied into a scratchpad (`scratchpad/deps/<module>@<version>`), which is how the 1,684 directories above got there. The flag covers only the entries Go writes after it is set: run `chmod -R u+w "$GOMODCACHE"` once for the older ones. When deleting one by hand, always `chmod -R u+w` first.

**Diagnosing it:** `find "$TMPDIR" ! -writable | wc -l`. Anything in the thousands will crash Termux on exit, and far fewer can hang it into an ANR. A telltale sign in the crash report is an *identical* allocation size across separate crashes — the file set is unchanged, so the string is deterministic.

## Clipboard Images on Termux (Ctrl+V)

Claude Code reads a clipboard image on Linux by shelling out, with `shell: true`, to exactly two
commands — there is no native clipboard binding and no `DISPLAY` gate on the read path:

```
xclip -selection clipboard -t TARGETS   -o | grep -E "image/(png|jpeg|jpg|gif|webp|bmp)"
xclip -selection clipboard -t image/png -o > $TMPDIR/claude_cli_latest_screenshot.png
```

Neither `xclip` nor `wl-paste` can ever work here: Termux has no X11 or Wayland display, and
Android's clipboard cannot hand a bitmap across the app sandbox at all. Termux:API is not a way
round it either — `termux-clipboard-get` returns text only. So Ctrl+V always reported
"No image found in clipboard".

Because the lookup is a plain `PATH` resolution inside `/bin/sh`, the fix is a **shim**, not a port:
`dot_local/bin/executable_xclip` answers those two invocations and synthesises the clipboard from
the filesystem, where Android screenshots actually land. `dot_local/bin/executable_clipshot` stages
an arbitrary image for the same path. Both are Android-only via `.chezmoiignore`.

| Behaviour | Why |
|-----------|-----|
| Serves the newest image in `~/storage/{pictures,dcim}/Screenshots` and `~/storage/downloads` | "Take a screenshot, then Ctrl+V" is the whole point; no app switch, no typing a path |
| Only if it is younger than `CLAUDE_CLIPBOARD_MAX_AGE` (default 600s) | Without a window, a Ctrl+V days later silently attaches a stale screenshot |
| Marks an image consumed once its bytes are read, so a second Ctrl+V reports empty | Makes it behave like a clipboard rather than a sticky file, and leaves Ctrl+V free to fall through to text. `CLAUDE_CLIPBOARD_REPEAT=1` opts out |
| Passes the file's raw bytes even when the target says `image/png` | Claude Code sniffs magic bytes after reading and derives the media type from them, so the JPEG that Android actually writes needs no conversion step |
| Text targets fall through to `termux-clipboard-get` | Gives Ctrl+V a working text path too, but only when the Termux:API package **and** app are installed |

`clipshot` covers what the age window deliberately excludes: `clipshot` alone stages the newest
image whatever its age, `clipshot <file>` stages a specific one, `-c` clears, `-s` shows what
Ctrl+V would attach.

**The watched folders are declared once**, in `dot_local/lib/claude-clipboard.sh`, which both
scripts source at runtime. They must agree by construction rather than by discipline: the shim
decides what Ctrl+V attaches and `clipshot -s` reports what the shim would pick, so a second copy
of the list would let the two answer differently on the same device, and `-s` would stop being a
diagnostic. Add a folder there, never in a consumer. The library returns the list through a global
rather than stdout for the same fork-budget reason as `_op_read_cache_names`.

`make test ONLY=clipboard-shim` drives the literal `xclip` command lines against a scratch
`CLAUDE_CLIPBOARD_DIRS`, covering both directions of the freshness window, the consumed marker
(including that `checkImage` must *not* consume, or the `saveImage` that always follows it would
attach nothing), and the agreement between `clipshot -s` and the shim.

**Do not "fix" this by installing an X server.** termux-x11 would give `xclip` a display, but that
display's selection is not Android's clipboard, so a screenshot still would not appear in it.

See `.docs/termux-clipboard-images.md` for how the contract was read out of the Claude Code
binary, the verification commands, and why termux-x11 and Termux:API were both rejected.

## Sentry CLI (npm, no wrapper)

`sentry` is the new Sentry CLI from [`getsentry/cli`](https://github.com/getsentry/cli), not the classic Rust `sentry-cli`. The Linux/WSL and Android installers both install it through the shared `install_sentry_cli` in `lib-install-deps.sh` with `npm install -g --ignore-scripts sentry`, and there is deliberately **no** Termux wrapper (Windows does not get it):

| Fact | Consequence |
|------|-------------|
| The official install script (`cli.sentry.dev/install`) downloads a Bun-compiled `sentry-linux-<arch>` executable linked against glibc; the `-musl` variants stopped shipping after `0.34.0` | On Termux the kernel cannot start it at all (`/lib/ld-linux-aarch64.so.1` does not exist under bionic), so the script dies with `No such file or directory` before `sentry cli setup` runs. Do not retry it there, and do not reach for `glibc-runner` or a musl loader: the npm route removes the need |
| The npm package `sentry` is the same CLI as a plain JavaScript bundle: no platform package, no lifecycle script, `engines.node >= 20` | It runs under Termux's native `nodejs` (bionic) and under NVM on Linux/WSL with one shared function body. Node 22.15+ uses the built-in `node:sqlite` for `cli.db`, kept in `$XDG_CONFIG_HOME/sentry/` (`~/.config/sentry/` by default; a legacy `~/.sentry/` that already holds one stays in use); older Node falls back to a bundled WASM driver |
| Node resolves DNS through bionic and reads Termux's CA bundle | No `termux-etc-seccomp`/`termux-etc-mount`, no `SSL_CERT_FILE`, no `LD_PRELOAD` parking. Verified on a device: `sentry cli upgrade --check` reaches the network and reports `Method: npm` |
| `sentry cli upgrade` detects the npm layout from its own path | Updates go through npm; nothing in the versions-directory style of the `claude` wrapper is needed |
| npm links `$PREFIX/bin/sentry` to the package's `dist/bin.cjs` and keeps its `#!/usr/bin/env node` shebang | The kernel resolves that path only through `termux-exec` in the calling process. Plain Termux tabs have it; Claude Code tool calls get it from the `claude-zsh` launcher (see the `LD_PRELOAD` contract above). Before that launcher every `sentry` call made directly from a tool call died with `bad interpreter: /usr/bin/env: no such file or directory` while `zsh -c 'sentry ...'` worked. Do not `termux-fix-shebang` the file as a workaround: `sentry cli upgrade` reinstalls it through npm and undoes that |

Log in with `sentry auth login`: the OAuth flow is a device code entered at a URL, so it works on the phone as-is, and `--token` accepts an API token instead.

**`sentry-ds` runs the CLI on the work (DarkSense) account.** `dot_zshrc.tmpl` defines it on both platforms, pointing `SENTRY_CONFIG_DIR` at `${XDG_CONFIG_HOME:-~/.config}/sentry-darksense`, a store of its own beside the default one, so neither login ever replaces the other. Log in once with `sentry-ds auth login`. The variable needs CLI 0.47.0 or newer, which the setup scripts below hold every machine at. Two details keep the accounts apart:

- **A token in the environment is dropped** (`SENTRY_AUTH_TOKEN`, `SENTRY_TOKEN`). The CLI prefers a stored login, but falls back to such a token whenever the store holds no valid one, so a fresh or logged-out work store would quietly run as whoever owns the token (verified: against an empty store, `sentry auth token` prints the exported one).
- **The path is built inside the function, never kept in a variable.** Claude Code's tool calls get `.zshrc`'s functions but not its variables, and an empty `SENTRY_CONFIG_DIR` selects the default store, so a variable would turn `sentry-ds` into the personal account in exactly those calls.

Its completion, `_sentry-ds`, runs Sentry's own `_sentry` with the same store: `_sentry` asks `sentry __complete` for org and project slugs, which would otherwise come from the personal account. `make test ONLY=zshrc-functions` covers all three.

**The setup scripts hold the CLI at the floor `sentry-ds` needs.** An older CLI ignores `SENTRY_CONFIG_DIR` without a word, so `sentry-ds` would run on the personal login and `sentry-ds auth login` would replace it, and the dependency installers install the CLI only where none exists, never upgrading it. Both setup scripts therefore include `.chezmoitemplates/lib-sentry-cli.sh` and, before anything else, raise a CLI older than its `SENTRY_CLI_MIN_VERSION` (`0.47.0`), or one that reports no version, with `sentry cli upgrade`:

- **`sentry cli upgrade`, not `npm install`.** It upgrades through whichever method installed the CLI. A standalone binary from the curl installer (`~/.local/bin/sentry`) sits ahead of npm's on PATH, so an npm upgrade would leave the CLI that actually runs where it was; the version is checked again afterwards for the same reason. Its own setup step passes `--no-modify-path`, so an upgrade never edits the managed `~/.zshrc`.
- **A CLI that stays older fails the script**, unlike a failed `cli setup`, so chezmoi runs it again on the next apply instead of recording it as done. A machine with no CLI at all only gets a warning: `sentry-ds` then fails outright, on no account.
- **Raising the floor is one edit.** It changes both rendered scripts, and that re-runs them on every machine. Do not move the check into `install_sentry_cli`: `lib-install-deps.sh` is rendered into both `run_once_` installers, so any edit there re-runs the whole 45-120 minute install on every machine.

`make test ONLY=sentry-setup` covers the comparison, the upgrade and both failures on both platforms, plus the Linux script finding the CLI under NVM.

npm installs ship neither shell completions nor the agent skill, so `run_onchange_after_linux-007-setup-sentry-cli.sh.tmpl` and `run_onchange_after_android-006-setup-sentry-cli.sh.tmpl` run `sentry cli setup --no-modify-path` after the managed files are applied, with `SHELL` pinned to zsh (the CLI installs completions for the shell `SHELL` names, and the first Linux apply runs under bash). Three things about that command are easy to get wrong:

- **`--no-modify-path` only skips the PATH edit.** The zsh completion step still appends `fpath=("<dir>" $fpath)` to `~/.zshrc` unless the file already contains the completion directory as a quoted absolute path. `dot_zshrc.tmpl` therefore renders `"{{ .chezmoi.homeDir }}/.local/share/zsh/site-functions"` into its own `fpath` line before Oh My Zsh runs compinit. A `$HOME`-based line would not satisfy the check, and the CLI's appended line is exactly what the next apply reverts (observed on a device: a manual run appended it, and `chezmoi diff` wanted it gone).
- **The setup runs after the files on purpose.** From `run_once_before` it would edit the previous `~/.zshrc` first, and the file application that follows would stop to ask about an externally modified target.
- **The agent skill lands in `~/.claude/skills/sentry-cli/` only when `~/.claude` exists**: always on Android, where chezmoi manages it; on Linux after Claude Code's first run, added by the next `sentry cli upgrade`, which re-runs the same setup after every upgrade (that is why the scripts are `run_onchange_` and not `run_after_`). aifiles carries the skill too, so a device's first aisync sync replaces the copy the setup wrote (see "AI Rules Sync"); after that, a copy an upgrade rewrites is a local change the hook never publishes, and one that differs from a newer copy in aifiles is a conflict it reports until someone runs `aisync sync`.

## Neon CLI (npm, no wrapper)

`neon` is the Neon CLI from [`neondatabase/neon-pkgs`](https://github.com/neondatabase/neon-pkgs), for Neon Serverless Postgres. The Linux/WSL and Android installers both install it through the shared `install_neon_cli` in `lib-install-deps.sh` with `npm install -g --ignore-scripts neon`, and there is deliberately **no** Termux wrapper (Windows does not get it, as with the CLIs above):

| Fact | Consequence |
|------|-------------|
| Fresh installs take the `neon` package, never `neonctl`: since the two-package split, `neon` holds the CLI and the `neon` executable, while `neonctl` is a compatibility shim whose only executable imports `neon/cli` in-process | One package to install; a machine that installs `neonctl` for the legacy command name is running the same CLI, so the repository never carries both. Since the rename, `neon --version` is what reports the CLI's version |
| The package is the whole CLI as a plain JavaScript ESM bundle (`bin` links `neon` to `dist/cli.js`, `#!/usr/bin/env node`), `engines.node >= 20.19.0` | It runs under Termux's native Node and under NVM on Linux/WSL with one function body. npm treats a mismatched engine as a warning, so `install_neon_cli` skips with a warning below 20.19.0 instead of installing a launcher the CLI's docs say cannot run or upgrade. The shebang needs termux-exec in the calling process — the Sentry CLI's story, with plain Termux tabs and the tool-call shells covered by `claude-zsh` |
| `@napi-rs/keyring`, the opt-in `--keyring` OS-keyring storage, publishes no android-arm64 target, and the CLI's `tryLoadKeyring` returns null when the addon cannot load | On the phone, credentials stay in the CLI's config file — which is the default anyway — and `--keyring` reports that the OS keyring is unavailable instead of crashing. Nothing here needs a wrapper |
| `esbuild` is an optional dependency serving only the bundling commands, resolved lazily at call time, with the platform binary arriving through `@esbuild/<platform>` packages | `--ignore-scripts` skips only esbuild's fallback postinstall, which exists for installers that disable optional dependencies; verified with that postinstall skipped, the JS API still bundles. If the import ever fails, the CLI names `NEON_ESBUILD_PATH` |

Log in with `neon login` (a browser flow; on WSL the `open` package launches Windows' default browser), or authenticate with an API key: `NEON_API_KEY` in the environment, `--api-key`, or `neon profile create <name> --api-key -`, which reads the key from stdin so it never reaches an argument list. On the phone the API key route is the one to rely on, and a `cred:NEON_API_KEY` field on the device note reaches every shell through the existing credential loader.

Verified on Linux (the `--ignore-scripts` install, `neon --version`, and esbuild with its postinstall skipped); the Termux half rests on the same properties as the Sentry CLI's and is not yet verified on a device.

## AI Rules Sync

AI content -- Claude Code's and OpenCode's rules, agents, commands, hooks, scripts and skills,
Claude's settings, and its project memories and conversations -- is **not** managed by chezmoi. It
lives in each harness's own directory, and [`aisync`](https://github.com/rios0rios0/aisync) syncs it
with aifiles, a private repository where every personal file is age-encrypted.
`install_aisync()` installs aisync in the Linux/WSL and Android dependency scripts (it replaced the
`run_after_*-install-ai-rules.*` scripts that curled `install-rules.sh` from `rios0rios0/guide`) and,
on Linux, updates it on every run, as `install_terra` does with terra.
`run_after_linux-014-sync-aifiles.sh.tmpl` and `run_after_android-008-sync-aifiles.sh.tmpl` pull
aifiles after every apply, through the body they share, `.chezmoitemplates/lib-aifiles-sync.sh`.
chezmoi touches only the individual files there that "JSON Patching" and "Claude Code Look" name, plus
OpenCode's `opencode.json` and `cli.json`. The home-level instructions are not aisync's at all: the
machine's environment reality (WSL facts, the interactive `cp`/`rm`/`mv` guards, quoting rules) is the
home guide chezmoi writes to `~/AGENTS.md`, which both tools read (see "The Home AGENTS.md"); aisync
syncs no `CLAUDE.md` or `AGENTS.md` at a tool's root (rios0rios0/aisync#213, and aifiles dropped its
copies on 2026-10-29);
and chezmoi deletes the copies older aisync releases left, `~/.claude/CLAUDE.md` and
`~/.config/opencode/AGENTS.md`. `rules/`, `agents/`, `commands/` and `skills/` carry the portable
content.

| Part | Where |
|------|-------|
| The key aifiles is encrypted to | `~/.config/aisync/key.txt`, from 1Password's `aisync-pq.age` (see "Age Keys"): `run_before_linux-005` on Linux, rendered into the hook on Android |
| The clone | `~/.config/aisync/repo`, of `git@github.com-mine:rios0rios0/aifiles.git`, through system git |
| What a pull fills | `~/.claude` (`settings.json`, rules, agents, commands, hooks, scripts, skills), `~/.config/opencode` (rules, agents, commands, skills, plugins), and, from the `transcripts` branch, Claude's project memories and the last 14 days of conversations; never a tool's root `CLAUDE.md` or `AGENTS.md`, which aifiles' `.aisyncignore` keeps out even for an older aisync |
| The hook's state | `~/.cache/aifiles-sync/`: the refs it last synced, the last pull's log |
| Android's exclusions | `~/.config/aisync/exclude`, from `dot_config/private_aisync/exclude` |

**Keep these:**

1. **Pull only.** The hook runs aisync's `version`, `self-update`, `init` and `pull`, and nothing else:
   never `push` or `sync`, which publish this machine's changes, and never `source add`, which
   rewrites aifiles' committed `config.yaml` -- a tracked file that differs fails every later
   `git pull`. Sources belong in that `config.yaml`, and publishing to a person running `aisync sync`
   in a terminal.
2. **`init` only for a missing clone, with `--remote-url`, into a staging directory.** A bare
   `aisync init` takes the create path: it generates a new age key and an empty repository. `init` is
   not safe to repeat either: cloning onto an existing path fails, and a failed clone retried through
   an SSH alias deletes the target first. The hook clones beside the target and renames it into
   place, so a failed clone leaves nothing behind, and puts back the `config.yaml` that `init`
   re-saves with the tools it detected.
3. **The personal key's alias, through system git.** aifiles is private. `github.com-mine`, which
   `dot_ssh/config.tmpl` renders on Windows (read by WSL's `ssh.exe`) and Android, offers only the
   personal key, where a bare `github.com` offers every key in the agent and may sign in as an
   account that cannot read aifiles. go-git, aisync's default, ignores the SSH config, so it can
   neither resolve the alias nor run `ssh.exe`: hence `--use-system-git`.
4. **No prompts.** `--force` and stdin from `/dev/null` (a prompt reads end-of-file), no git
   terminal prompt, and SSH through the git config's `sshCommand` with `BatchMode=yes` and
   `StrictHostKeyChecking=accept-new`. A `git ls-remote` bounded at 90 seconds runs first, so an
   apply whose 1Password approval nobody gives waits that long and no longer.
5. **The first sync lets aifiles win, after a backup.** A device that never synced (no
   `~/.claude/.aisync-manifest.json`, no conversation state in the clone) pulls with
   `--prefer remote`. Every local file aisync could replace -- its allowlists for both tools, and
   Claude's memories -- is archived first to a private `aifiles-first-sync.*` directory in `$TMPDIR`,
   and the hook names the files the pull replaced; a first sync an apply did not finish is finished
   as one. After that, a pull prefers no side: a change on both sides is skipped, never overwritten,
   and reported on every apply until someone runs `aisync sync` in a terminal.
6. **An unchanged aifiles costs one round trip.** After a clean pull the hook records the refs of
   `main` and `transcripts` and aisync's version, and an apply that finds them unchanged runs no
   pull: a pull only brings changes in, so local edits never need one.
7. **Never fail the apply.** Every expected failure -- offline, no approval, no key, no aisync, a pull
   that fails or times out, a build of aisync that fails -- is a WARN, and the body runs with errexit
   in a subshell of its own, so an unexpected one stops the sync and is a WARN as well. The next apply
   tries again.
8. **Another key is kept, never overwritten.** aisync's own `init` and `key generate` write
   `~/.config/aisync/key.txt`, so another key there may be one aisync generated, with something
   already encrypted to it. Once 1Password has returned aifiles' key -- the Linux export, Termux's
   hook -- that one is renamed to `key.txt.old-<UTC time>` (a suffix when the name is taken) and
   aifiles' key takes its place; a read that fails or returns another identity leaves it where it
   was, and the sync waits. A phone holding a key from an earlier manual `aisync init` stopped every
   sync until it was moved by hand, which is why the apply does it now. Termux's render reads
   1Password whenever the file lacks aifiles' `# public key:` line, so a bare copy of the right key
   costs one read per apply.
9. **The installer keeps aisync current, and the hook holds the version floor.** On Linux,
   `install_aisync` runs `aisync self-update --force` after the install, as `install_terra` does with
   terra, so every run of the dependency installer moves aisync to its latest release; a failed
   update only warns. The hook's floor covers a machine whose installer has not run since a release
   aifiles needs: `3.0.0` on both platforms since 2026-12-21, the first release that honours
   `AGE_PQC_REQUIRED`, which every device sets to `YES`, so aisync refuses classic keys as age does
   (see "Age Keys", 7). The floors before it were `2.2.0`, the first release that reads the
   post-quantum key aifiles is encrypted to since 2026-12-15, and earlier `1.6.0` on Linux
   (conversations, `--prefer` and the `sync.use_system_git` aifiles sets) and `1.7.0` on Android
   (the exclusions in 10). On Linux an older aisync runs `self-update`. On Android, where
   releases carry no binary, the hook builds a missing or older aisync from source itself, as
   `install_aisync` does: the checkout at `~/Development/github.com/rios0rios0/aisync`, cloned or
   brought up to its default branch over HTTPS (no SSH key, no approval), then `make install` into
   `~/.local/bin`, its output in `~/.cache/aifiles-sync/aisync-build.log`. A checkout with work of
   its own -- another branch, local changes -- is never touched, and only a failure names the command
   to run by hand. The floor lives in the hook because raising one in `install_aisync` would re-run
   the whole 45-120 minute installer.
10. **Android keeps its own `settings.json`.** aifiles holds one copy for every device, written for
    Linux/WSL: it starts a status line (a bash fork on every redraw, against Android's phantom-process
    budget) and two hooks by Linux paths. `~/.config/aisync/exclude` keeps it out of the phone's sync
    in both directions, so a manual `aisync sync` there cannot publish the phone's copy either.
    Instructions need no exclusion: aifiles carries none (11), and the phone's guide is the home guide
    rendered for Termux.
11. **chezmoi manages nothing in aisync's allowlists, and `.chezmoiremove` lists nothing aisync
    writes.** aifiles syncs only Claude Code and OpenCode (it dropped Cursor, Codex and Copilot on
    2026-10-28), and chezmoi manages neither tool's directory; the `.cursor` entry in `.chezmoiremove`
    is the tombstone of the Cursor CLI, retired on 2026-07-21, not a path aisync writes.
    `~/.claude/CLAUDE.md` and `~/.config/opencode/AGENTS.md` are deleted on every apply because aisync
    wrote them until the home guide took over their job, and writes them no more: no tool's allowlist
    names a root `CLAUDE.md` or `AGENTS.md` (rios0rios0/aisync#213), and aifiles neither carries them
    nor lets an older aisync sync them, through `/CLAUDE.md` and `/AGENTS.md` in its `.aisyncignore`
    (both since 2026-10-29). Deleting the copies left behind, and whatever Claude Code's `/memory`
    writes there, therefore never fights a pull. `make test ONLY=aifiles-sync` checks that those two are
    the only such entries.

The first sync on a new machine needs nothing by hand: the apply fetches the key, clones aifiles and
pulls. To leave aifiles alone for one apply, set `SKIP_AIFILES_SYNC=1`. `make test ONLY=aifiles-sync`
covers the hook on both platforms against a stubbed aisync and a local bare remote -- Termux's build
against a local source repository git reaches in place of GitHub's, with `make` and `go` stubbed --
`make test ONLY=export-keys` the key, and `make test ONLY=script-order` that the hook runs after the Sentry
CLI's skill and the LSP plugins.

## The Home AGENTS.md

The repository's `AGENTS.md` and `CLAUDE.md` are for agents working on the dotfiles. The home folder
gets something else: one guide for every agent on the machine, to which each project adds its own.

| File | For | Where it lives |
|------|-----|----------------|
| `AGENTS.md` at the repository root (this file), and the `CLAUDE.md` that imports it | agents working on the dotfiles | the checkout only: `.chezmoiignore` keeps both out of every home folder |
| `~/AGENTS.md` | every agent on the machine: OpenCode, Claude Code, and any other that reads `AGENTS.md` | rendered for each platform from `.chezmoitemplates/home-agents.md` |

Both tools read it by themselves, once per session, beside the project's own files. OpenCode V2
reads every `AGENTS.md` from its working directory up to the home folder, past the git root: the walk
in the fork's `packages/core/src/config/plugin/instruction.ts` searches the home folder itself.
Claude Code (v2.1.277 and later) reads them the same way, but by default only where no `CLAUDE.md`
sits in the working directory or above it, so `dot_claude/modify_settings.json` sets its Project
instructions to `claude-md-and-agents-md` on Linux and Termux. It then reads `CLAUDE.md` and
`AGENTS.md` together, and skips an `AGENTS.md` that a `CLAUDE.md` already imports. Codex stops at the
project root, beside its global `~/.codex/AGENTS.md`, and sees the guide only when started in the
home folder.

There is deliberately no `~/CLAUDE.md`. Under Claude Code's default, one there would sit above every
repository under `~` and stop Claude Code reading the `AGENTS.md` of each repository without a
`CLAUDE.md` of its own. A `~/CLAUDE.md` holding only `@AGENTS.md` would also be an external import in
every project, which Claude Code asks to approve once per project and disables there for good when
the approval is declined.

It is the only home-level instruction file. `.chezmoiremove` deletes aisync's `~/.claude/CLAUDE.md`
and `~/.config/opencode/AGENTS.md`, and the guide carries what they held beyond the machine facts: the
git rules (pushing over post-quantum SSH on WSL, with HTTPS as the fallback, signing there,
rebasing, the dotfiles' pull requests, editing aisync's files in place), the credential loader, Claude Code's and OpenCode's own directories, and
OpenCode's pointer to its standards, which it loads no other way. Until it was ignored, chezmoi also
deployed this file to `~/AGENTS.md` on every platform: 161 KB of repository internals in every `ocode`
session under `~`.

The guide says what an agent should know before running a command there: the `cp`/`rm`/`mv` guards
and the `-i` they keep at a terminal, `ls` being eza, zsh's global aliases, the short names no
function can take because they are aliases, `pgrep -f` matching its own shell, quoting through every
layer, globs under `NO_NOMATCH`, how zsh differs from bash, the git rules, the agent tools and
secrets; on Termux its paths, shebangs, C library and process budget; on Windows reaching WSL
(`wsl.exe --exec zsh -c`) and PowerShell's aliases, quoting, errors and encodings.

When an agent trips over this machine in a way the guide does not mention, add the lesson to the
guide, not to a project's memory, where every other project learns it again: three memories held the
`$var:x` one, and five the `pgrep -f` one, before the guide did.

**Keep these:**

1. **A script writes it, because chezmoi cannot manage it.** `.chezmoiignore` matches targets, not
   source files, so ignoring the repository's `AGENTS.md` ignores every other source of `~/AGENTS.md`
   too, and two sources for one target fail every apply with `inconsistent state`.
   `run_onchange_after_linux-019` and `run_onchange_after_android-011`, through
   `.chezmoitemplates/lib-home-agents.sh`, and `run_onchange_after_windows-006` carry the rendered
   guide in a here-doc or a here-string and write it. A `run_onchange_` script runs again exactly
   when the guide changes, so a deleted `~/AGENTS.md` comes back with the next change, not the next
   apply. Managing it as a file would take `.chezmoiroot`, which moves every source file into a
   subdirectory.
2. **Written whole, and only when it differs.** It is staged beside the target and renamed over it
   (`mv -T`, which refuses a directory there); on Windows through .NET, as UTF-8 without a BOM and
   with LF endings whatever the checkout's, because Windows PowerShell 5.1 runs it on a machine
   without pwsh.
3. **Every fact holds on the platform it renders for.** The template branches on the OS and, for
   WSL, on the kernel, as `.chezmoiignore` does. Check a new fact there before adding it: the
   PowerShell aliases, `wsl.exe` re-parsing its arguments without `--exec`, and `bash -c` missing
   the toolchains were all measured, not recalled.
4. **Keep it short.** Agents load it into their context, and `make test ONLY=home-agents` fails a
   rendering past 8 KB.
5. **One home-level file, so nothing to keep in step.** What an agent should know everywhere goes in
   `.chezmoitemplates/home-agents.md`: never into a `~/CLAUDE.md`, and never back into aisync's
   global files, which `.chezmoiremove` deletes on every apply -- with anything Claude Code's
   `/memory` writes to user memory. aisync no longer syncs either file, and aifiles ignores both for
   every aisync release, so no pull or sync brings one back (see "AI Rules Sync", 11).
6. **Claude Code needs v2.1.277 to read it, and v2.1.285 to read the setting.** An older version
   reads `CLAUDE.md` files alone, and before v2.1.285 the plugin's ID was `agents-md@builtin`, so an
   entry under `cc-plugin-agents-md@builtin` is ignored there. Both platforms update Claude Code by
   themselves: Linux's native build, and the phone's through its wrapper.

`make test ONLY=home-agents` covers each platform's guide (its facts and none of another platform's, its
size, no unrendered action, no line that would end its here-doc or here-string), each platform
running its own writer and no other, and the writers against a sandbox home: the Linux and Termux
ones under bash, and the Windows one under pwsh from both an LF and a CRLF checkout, none of them
writing a `~/CLAUDE.md`. `make test ONLY=modify-scripts` covers the Project instructions setting on both
platforms, leaving every other plugin's entry alone; `make test ONLY=chezmoiignore` that no platform
deploys the repository's `AGENTS.md` or `CLAUDE.md`; and `make test ONLY=aifiles-sync` that
`.chezmoiremove` deletes aisync's two global instruction files and nothing else of aisync's.

## Claude Code Look

Claude Code's look is declared here and merged into its settings file by a modify-template, which
sets a managed key whose value differs and leaves every other key alone. The same template also
sets, on Linux and Termux, the Project instructions setting that has Claude Code read `AGENTS.md`
beside `CLAUDE.md` (`pluginConfigs`, see "The Home AGENTS.md"), and, on Linux only,
`env.CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` at `32`, raised from Claude Code's default of 20 so that a
session leading many parallel agents is not refused its next one. It is merged into `env` key by key,
so variables of your own stay. Termux does not get it, because every agent there counts against
Android's phantom-process budget:

| Look | Declared in | Merged into |
|------|-------------|-------------|
| Claude Code: `theme` `dark-ansi`, `tui` `fullscreen`, `statusLine` | `.chezmoitemplates/lib-claude-look.tmpl` | `~/.claude/settings.json`, Linux only |
| Claude Code's status line | `dot_claude/executable_statusline-command.sh` | `~/.claude/statusline-command.sh`, Linux only |

**Change the look here, never with `/theme` or `/statusline`.** Those write the same keys, so
the next apply sets them back, with a `[claude-settings]` line naming each one.

1. **The status line follows `CLAUDE_CONFIG_DIR`.** It finds its credentials, usage cache and
   account through it, so a profile without a claude.ai login shows no plan limits. Without a
   login it also starts no usage refresh: one that cannot succeed never writes the cache, and
   would fork on every redraw.
2. **The OAuth token never reaches an argument list.** The refresh hands it to `curl` on
   stdin (`-H @-`), because any local user can read a process's arguments in
   `/proc/<pid>/cmdline`.
3. **Claude Code's look stays on Linux.** The status line forks bash and jq on every redraw,
   which on Termux counts against Android's phantom-process budget. `.chezmoiignore` therefore
   ships only `settings.json` and the script from `dot_claude/` to Linux and keeps the script off
   Android; Windows, where Claude Code is no longer installed, gets neither `~/.claude` nor
   `~/.claude.json`. `dot_claude/modify_settings.json` branches on the platform: the look on
   Linux, the permission rules and `effortLevel` on Android as before -- Linux never had them.

`make test ONLY=modify-scripts` covers every merge and the byte-for-byte passthroughs;
`make test ONLY=chezmoiignore` covers which platform gets which file; `make test ONLY=statusline`
covers the script with and without a login, including 1 and 2, against stubbed `curl` and
`mkdir`.

## Non-Interactive Shell Guards

These ship to every platform, not only Android: both blocks sit outside the chezmoi platform conditionals, because the behaviour they guard against comes from Claude Code's Bash tool, which snapshots the interactive shell's aliases and functions into its non-interactive runs on Linux/WSL exactly as on Termux.

- `dot_zshenv.tmpl` relaxes `nomatch` for non-interactive shells (`[[ -o interactive ]] || setopt NO_NOMATCH`), so a glob that matches nothing is passed through to the command instead of aborting the whole line. Interactive shells keep the prompt-time error.
- `dot_zshrc.tmpl` replaces the `common-aliases` `rm`/`cp`/`mv -i` aliases with functions, defined right after oh-my-zsh loads, that keep `-i` only when stdin is a terminal. Against a closed stdin `-i` reads EOF and skips the operation with exit 0 — a `cp` that never happened, reported as success.

## Docker's Zsh Completion (Before compinit)

Docker Desktop's WSL integration links `docker` and its completions into the distribution, among them
`/usr/share/zsh/vendor-completions/_docker`, which points into `/mnt/wsl/docker-desktop/cli-tools`, a
mount that exists only while Docker Desktop runs. compinit opens every completion file in `fpath`
when it builds its dump, and a link to nothing fails that read, so a new machine's first shell
printed `compinit:533: no such file or directory: /usr/share/zsh/vendor-completions/_docker` whenever
Docker Desktop was not up yet (alien-a51's did, in October 2026). The message was all it did: compinit
carries on, leaving docker out of that one dump, and later shells load the dump instead.

compinit keeps the first file of each name in `fpath` and never opens the others, and zinit puts its
completions directory ahead of the system ones, so `dot_zshrc.tmpl` installs docker/cli's `_docker`
there before Oh My Zsh runs compinit.

**Keep these:**

1. **A completion, never sourced.** `zinit ice as"completion"` sits right before the snippet. A bare
   `zinit snippet` sources the file, which ends by calling `_docker` -- outside the completion system
   that is `command not found: _call_function` -- and its definition replaced the completion Oh My
   Zsh's docker plugin generates for the installed CLI.
2. **Before Oh My Zsh, with no `command -v docker` guard.** The file needs no docker to install. The
   guard, and the snippet's place after Oh My Zsh, are what left the first shell without it. Oh My
   Zsh's docker plugin keeps its guard: it runs docker when it loads.
3. **Oh My Zsh's copy wins once it exists.** The plugin writes it to `$ZSH_CACHE_DIR/completions`,
   which is `~/.cache/zinit/completions` because zinit sets `ZSH_CACHE_DIR`, and Oh My Zsh puts that
   directory ahead of zinit's; docker/cli's copy only stands in until then.

`make test ONLY=docker-completion` covers 1 and 2 on the rendered `.zshrc`, and Termux getting none,
plus compinit itself against a dangling `_docker`: the failure when nothing comes before it, and no
read when a copy does.

## Claude Account Rotation (ccswitch)

Claude Code subscription tokens live in `~/.claude/.credentials.json` (not chezmoi-managed on Linux/WSL). [`ccswitch`](https://github.com/rios0rios0/ccswitch) is a Go CLI installed by `install_ccswitch()` in the Linux/WSL dependency script that monitors Claude Code usage (via the `GET /api/oauth/usage` OAuth endpoint) and rotates between enrolled backup accounts when the active account's limits are exhausted.

`dot_zshrc.tmpl` (Linux only) starts the `ccswitch monitor` daemon in interactive shells and wraps `claude` so each launch first runs `ccswitch ensure` — a no-network guard that installs the current account's credentials. Enroll each account once with `ccswitch enroll` after logging in via `claude` + `/login`; afterwards rotation is automatic, with no repeated `/login`. The `[ccswitch]` log prefix is emitted by the tool itself.

Both entrypoints run the same `_claude_ensure_account` guard before launching, so rotation applies whichever one is used: `claude` (plain) and `claudex` (`--dangerously-skip-permissions --effort max`). The guard is a no-op when `ccswitch` is absent, keeping both usable on platforms that never install it.

Keep `claudex` a **function**, not an alias: zsh refuses to define a function whose name is already an alias, and aliases are expanded only in interactive shells, so an aliased `claudex` does not exist in scripts, `zsh -c`, or `sudo zsh -c`. Keep its guard call **explicit** too — relying on a bare `claude` to pick up the wrapper works only because a bare command word resolves to a function before a binary, so changing it to `command claude` would silently drop rotation.

**Note:** if `ANTHROPIC_API_KEY` or `ANTHROPIC_AUTH_TOKEN` is set, Claude Code ignores the rotated OAuth credentials; `ccswitch` warns when it detects this.

## Local Model Server (Ollama)

Ollama serves `.chezmoidata/local-llm.yaml`'s model from each Linux machine's NVIDIA GPU. It is one of OmniRoute's providers. Setup, measurements and troubleshooting are in `.docs/local-coding-model.md`; these are the invariants:

| Part | Where |
|------|-------|
| Settings (model, window, cache, keep-alive, tailnet share, per-device overrides) | `.chezmoidata/local-llm.yaml`, read through `.chezmoitemplates/lib-local-llm.tmpl` |
| Install, restart on change, model pull, GPU-discovery check | `.chezmoiscripts/run_onchange_after_linux-009-setup-ollama.sh.tmpl` |
| Server | `dot_config/systemd/user/ollama.service.tmpl` (a user unit) |
| Share on the tailnet, for another machine's OmniRoute | `dot_local/bin/executable_tailscale-up.tmpl` |
| Gate | `.chezmoiignore`: Linux **and** `nvidia-smi` on `PATH`, not WSL |

**Keep these, each prevents a failure that was observed or measured:**

1. **One window, from one value.** `contextTokens` becomes `OLLAMA_CONTEXT_LENGTH`, what the server allocates. OmniRoute cannot read it from Ollama and advertises its 128000 fallback instead. Never hard-code the window anywhere else.
2. **The marker is a commit record.** The installer writes the release marker only after `sync`, and re-verifies every unpacked file against a digest manifest each time it runs. A WSL VM that went down after an install once left both `libcublasLt` libraries truncated under a valid marker; CUDA discovery then died with `SIGBUS` on every start, and Ollama served from the CPU without a visible error.
3. **The installer proves GPU *discovery*, and loads nothing.** It reads the server's own start-up log, filtered to the invocation it just restarted -- one `inference compute` line per backend, `library=cpu` alone meaning no accelerator answered -- and fails the apply when no other backend is there. Loading the model to inspect where Ollama placed it, which this used to do, put ~17 GB of weights in VRAM at every apply and paid a ~17 s cold start that the first real request would otherwise have re-used; the model now stays out of VRAM until something asks for it, and `keepAlive` gives the VRAM back afterwards. The failure it catches is unchanged: a damaged CUDA install (a WSL VM once went down mid-install, leaving the two `libcublasLt` libraries truncated) makes discovery crash, `cpu` becomes the only backend, and Ollama then serves every request from the CPU -- an order of magnitude slower -- with no error. What used to be an observed partial placement is now a forecast: the free VRAM the log's GPU line reports, against the model's size, warns when even the weights cannot fit.
4. **Gate on the driver and the OS, not on WSL.** Nothing here depends on Windows, so bare-metal Linux with a GPU qualifies; but `lookPath` finds `nvidia-smi.exe` on Windows too, so `.chezmoiignore` pairs the driver check with `eq .chezmoi.os "linux"`.
5. **Device overrides are laid over key by key.** sprig's `merge` and `mergeOverwrite` both count `false` as empty, so a device's `enabled: false` would lose to the default `true`; `lib-local-llm.tmpl` uses `set` per key instead.
6. **Ollama binds IPv4 loopback, and the specific address is load-bearing on WSL.** The family of the listening socket decides the family WSL's localhost forwarding publishes on the Windows side: a dual-stack `0.0.0.0` bind appears there on `::1` alone, and Docker Desktop -- which reaches this machine as `host.docker.internal`, dialing Windows' IPv4 loopback -- gets connection refused, surfacing as a 502 on every local GPU request through OmniRoute. `127.0.0.1` publishes Windows' `127.0.0.1`, so the container connects. Tailscale needs no change either way: Windows' client forwards to `localhost:11434`, which names both families. The API has no authentication, so on WSL every Windows-side process can run inference and pull or delete models; keep the tailnet share to devices you trust.

`make test ONLY=local-llm` covers 1, 3, 5, the installer's render gate and a stubbed end-to-end run of it (nothing loaded, the invocation filter, the busy-GPU warning, and both failure logs); `make test ONLY=chezmoiignore` covers the gate per platform. Ollama and its models live under `$HOME`, so removing the server means `path:` tombstones for `.local/share/ollama` and `.ollama`, disabling the user unit, and `.chezmoiremove` entries for `~/.config/systemd/user/ollama.service` and `~/.local/bin/ollama`.

## The OmniRoute Fork Image

The Compose stack in `local-services/omniroute/` runs `ghcr.io/rios0rios0/omniroute`, a build
of the `reworked` branch of the `rios0rios0/OmniRoute` fork, not the official
`diegosouzapw/omniroute` image: the gateway needs that branch's model-scoped quota endpoint.
The fork's own `.github/workflows/publish-ghcr.yml` publishes it on every push to the branch.
`local-services` is in `.chezmoiignore`, so none of this is deployed by `chezmoi apply` -- the
stack is run from the checkout, and the digest in `compose.yaml` is what decides what runs.

| Part | Where |
|------|-------|
| Image | `ghcr.io/rios0rios0/omniroute`, digest-pinned in `local-services/omniroute/compose.yaml` |
| Build | the fork's `publish-ghcr.yml`, `runner-base` for `linux/amd64`, on every push to `reworked` |
| Pin update | `local-services/omniroute/update-image.sh` (requires `gh` and `docker` buildx) |
| Guide | `.docs/omniroute-local.md`, "The custom fork image" |

**Keep these, each prevents a failure that was observed or measured:**

1. **The pin is a digest, never the branch tag.** Every build publishes `:reworked` (moves
   on each push) and `:sha-<full commit>` (immutable). `update-image.sh` asks GitHub for the newest
   successful run, resolves that commit's tag and rewrites only the `omniroute` image line. Pinning
   the branch tag would let `docker compose pull` change what runs with no commit to name it. The
   helper reads a pin back with the same matcher it writes with -- repository name, either quoting
   style -- so a mirror named by `OMNIROUTE_IMAGE` and a pin an earlier run wrote both stay
   updatable; the rewrite is verified against that matcher before it replaces the file.
2. **CI builds it, not the checkout.** The image is a Next.js build with a 12 GB heap, 27-55 minutes
   on a hosted runner (`target: runner-base`, `OMNIROUTE_USE_TURBOPACK=0`,
   `OMNIROUTE_BUILD_MEMORY_MB=12288`, `linux/amd64` -- the settings upstream's publish workflow
   validated). The fork checkout is sparse, so `docker build .` from it fails until
   `git sparse-checkout disable`, and rebuilding on every apply would cost an hour -- the `ocode`
   pattern covers a binary built in seconds, not an image.
3. **The Compose project and volume names are load-bearing.** `name: 'dotfiles'` and the
   `volumes:` block keep `dotfiles_omniroute-data` and `dotfiles_omniroute-redis-data`, so swapping
   the image reuses the database, provider credentials and Redis state; a renamed project makes
   Compose create empty volumes instead. That is also why `local-services/omniroute/` does not move.
4. **`runner-base` means no web-cookie providers.** `gemini-web`, `claude-web` and
   `claude-turnstile` need the `runner-web` target's Chromium; that target is one line in the fork's
   workflow. Everything this stack uses (Ollama, NVIDIA NIM, OpenRouter) is in base.
5. **Migrations are one-way, so a backup comes first.** The fork is based on upstream `v3.8.52`, and
   its first start migrates the v3.8.51 database. `omniroute-backup` takes a `VACUUM INTO` snapshot
   encrypted with the backup key; rolling the image reference back restores neither the schema nor
   the data, so the archive, put back with `omniroute-restore`, is the rollback.
6. **The package is public; a private one needs a login.** The fork is public, so GHCR serves the
   image anonymously. If its visibility changes, `docker login ghcr.io` with `read:packages` must
   run before `docker compose pull`, or the pull fails while the previous image keeps running. A
   stale login fails the other way: Docker sends the one `~/.docker/config.json` keeps with every
   pull from `ghcr.io`, and GHCR refuses it with `denied` even for this public image. The restore and
   the start on apply then name a refused login rather than `offline?` (`omniroute_pull_failure` in
   `lib-omniroute.sh`); on 2026-10-28 it was a device note's `docker:` entry for an expired token.

`make test ONLY=omniroute-image` covers 1 and the failures -- the first switch away from the official
image, `--check` in both directions, `--tag`, a file with no recognised digest, and every failed
lookup leaving the pin untouched -- against stubbed `gh` and `docker`.

## OmniRoute Backups, Mirror and Restore

The stack's state is one SQLite database in the `dotfiles_omniroute-data` volume, whose provider
credentials are encrypted with `.env`'s `STORAGE_ENCRYPTION_KEY`. `omniroute-backup` turns it into
an archive that restores the gateway by itself and copies that off the machine; `omniroute-restore`
brings it back on a machine that has nothing but the backup key. All of it runs on WSL alone, where
the stack runs from this checkout.

| Part | Where |
|------|-------|
| The daily archive and its copy off the machine | `dot_local/bin/executable_omniroute-backup.tmpl`, run by `omniroute-backup.timer` |
| Retention, the mirror, and the 1Password copy of `.env` | `.chezmoidata/omniroute.yaml` (`backup:`, `env:`) |
| The restore | `dot_local/bin/executable_omniroute-restore.tmpl` |
| The stack, on every apply | `.chezmoiscripts/run_after_linux-015-start-omniroute.sh.tmpl` |
| What the three agree on: the secrets' keys, the archive names, finding the personal OneDrive | `.chezmoitemplates/lib-omniroute.sh` |

An archive, `omniroute-<UTC stamp>.tar.age`, is age-encrypted to the backup key and holds:

| Member | What | Since |
|--------|------|-------|
| `storage.sqlite` | the `VACUUM INTO` snapshot, integrity-checked inside the container | format 1 |
| `server.env` | the secrets OmniRoute's bootstrap generated and persisted in the volume | format 1 |
| `compose.env` | `.env`'s secrets, read from the gateway's environment, the allowed keys only | format 2 |
| `manifest` | `format`, `created`, `device`, `image`, `schema`, `providers`, `api_keys`; read with grep, never sourced | format 2 |
| `ca-bundle.pem` | the CA bundle `OMNIROUTE_CA_BUNDLE` names, unless it is the host's own | format 2 |

**Keep these:**

1. **An archive restores by itself, and a restore never invents a secret.** `.env` holds the only
   key that opens the provider credentials, so the archive carries it (`compose.env`) and 1Password
   keeps one more copy (`env:` in `omniroute.yaml`, the `OmniRouter` item). The restore takes the
   checkout's `.env` when there is one, then the archive's, then 1Password's -- never new values,
   which start a gateway that looks healthy while every cloud provider fails. Keep the 1Password
   copy in step when `.env` changes. The note may keep it in a Markdown code block, which 1Password
   renders; the restore drops the fence lines, which Compose would refuse.
2. **The mirror is the personal OneDrive -- `%OneDriveConsumer%`, never `%OneDrive%`.** On a machine
   also signed in to a work account, `%OneDrive%` names that one, and the archives would land in the
   employer's storage. Each device gets a folder under `Backup/omniroute`, named by its `deviceName`,
   so no device rotates another's archives out. A mirror that cannot be written fails the unit, after
   the archive is kept on the machine.
3. **An empty gateway rotates nothing out and is never mirrored.** A freshly started stack holds no
   provider and no API key, and its daily archives would otherwise push the real ones out of both
   places within two weeks. Its archive is still written on the machine.
4. **Nothing unattended creates the database.** The start script starts a stack whose data volume
   exists, and otherwise only says what to run: an empty gateway started by an apply would pass for
   the real one. It never recreates a running container either -- a container on another image than
   the pin gets a warning, because recreating it runs the new image's one-way migrations -- and
   starts with `--no-recreate`.
5. **A restore checks everything before it changes anything.** The archive may hold only the five
   members above, as regular files: the age recipient is public, so a planted archive is possible.
   `server.env` and `compose.env` are cut to the allowed keys, because OmniRoute's bootstrap merges
   `server.env` into the gateway's environment, where `NODE_OPTIONS` would run code. Then come
   `PRAGMA integrity_check`, the schema against the pinned image's migrations (they only go forward),
   and the key against one stored credential, with OmniRoute's two derivations, in a throwaway
   container of that image -- the key reaches it in the environment, never on a command line. Only
   then does it snapshot a running stack, stop it and fill the volume as the container's user. It
   never runs `docker compose down -v`.
6. **The start script is `run_after_`, not `run_onchange_`.** The first applies on a fresh machine
   run before Docker Desktop is reachable, and a `run_onchange_` script that skipped then would be
   recorded as done for good. When it finds Docker down it also reads Docker Desktop's `AutoStart`
   (`%APPDATA%\Docker\settings-store.json`): while that is off, the gateway stays down after every
   reboot until Docker Desktop is started by hand.
7. **An archive from before a key rotation still restores.** The archives already written stay
   encrypted to the key a rotation replaced, which the export keeps as
   `omniroute-backup-key.old-<UTC time>` (see "Age Keys", 1). `omniroute-restore` passes `age -d`
   the key and every such file beside it that holds an age secret key, and when none opens the
   archive it says where to save the old key, naming its item while `age-keys.yaml` sets one as
   `replaced` (only while archives written to that key remain).

Restoring another device's archive makes it this machine's database: `omniroute-restore --device
<name>` reads that device's folder, and the first backup afterwards goes to this device's own.
`make test ONLY=omniroute-backup` covers the members, the allowlist, the mirror and its retention, 2 and
3, and the installer; `make test ONLY=omniroute-restore` covers 1, 5 and 7 against real `age`, `tar` and
`sqlite3`, with the key check run under the host's `node`, plus a fenced `.env` and a refused pull;
`make test ONLY=omniroute-stack` covers 4 and 6, and a refused pull.

## Home-Secrets Backups

`~/.john`, `~/.sqlmap` and `~/.kube` (`config` and `config-files`) stopped syncing through chezmoi
on 2026-10-28 -- security-tool state and cluster config, not good to commit to the repository, and the
inotify folder watcher that used to archive them was flaky. `secrets-backup` backs them up off the
machine instead, as a smaller twin of the OmniRoute backups: one age-encrypted archive per run,
kept here and copied to the personal OneDrive. Setup and usage are in `.docs/secrets-backup.md`.

| Part | Where |
|------|-------|
| What to back up, retention, the mirror | `.chezmoidata/secrets-backup.yaml` (the backup and restore read it directly) |
| The daily archive and its copy off the machine | `dot_local/bin/executable_secrets-backup.tmpl`, run by `secrets-backup.timer` |
| The restore | `dot_local/bin/executable_secrets-restore.tmpl` |
| The OneDrive finder, the archive listing, the allowlist | `.chezmoitemplates/lib-secrets-backup.sh` |
| The key | `~/.ssh/secrets-backup-key`, from the 1Password item `.chezmoidata/age-keys.yaml` names (run_before_linux-005); a key for these folders alone, which their sync uses too |
| The timer | `.chezmoiscripts/run_onchange_after_linux-018-setup-secrets-backup.sh.tmpl` enables it (WSL, systemd) |
| Gate | `.chezmoiignore`: WSL only, where the personal OneDrive is reachable |

**Keep these:**

1. **A key of its own.** The home-secrets key encrypts these folders alone -- these backups and
   their sync (see "Home-Secrets Sync"), never the OmniRoute one -- so no key's
   loss or rotation strands another's archives. Its only copy off the machine is the 1Password item,
   which `chezmoi apply` fetches; a lost key means lost backups, so a generated-new one is never
   substituted. The archives written before a rotation stay encrypted to the key it replaced, which
   the export keeps as `secrets-backup-key.old-<UTC time>` and `secrets-restore` tries; when no key
   here opens an archive, it names the old item while `age-keys.yaml` sets one as `replaced`.
2. **chezmoi never deletes unmanaged files, and this never re-adds them.** Dropping the folders from
   the source left them on each machine but out of the repository; the backup only reads them. It
   is not the watcher reborn: no inotify, no `chezmoi add`, nothing written back into the source.
3. **The archive carries only the configured sources, and the restore refuses anything else.** The
   age recipient is public (`.chezmoidata/age-keys.yaml`), so a planted archive is possible;
   `secrets_entry_allowed` runs every tar entry -- on write and again on restore -- through the
   source list and refuses an absolute path, a `..` component, or a name outside the sources before
   a file is written.
4. **The restore never clobbers live state.** A source whose folder already exists is left alone
   unless `--force`; files come back with their stored permissions, so `~/.kube/config` stays 600.
5. **Only `.kube/config` and `.kube/config-files`, not `.kube` whole**, so the regenerable discovery
   caches (`~/.kube/cache`, `~/.kube/http-cache`) stay out of the archive.
6. **The mirror is the personal OneDrive** (`%OneDriveConsumer%`, never `%OneDrive%` -- the work
   account's on a machine signed in to both), a folder per device, with the same `keep` /
   `mirrorKeep` / `mirrorMonthly` retention as the OmniRoute mirror. WSL only, so the units and the
   `~/.local/bin` scripts are gated to WSL beside the OmniRoute ones in `.chezmoiignore`.

`make test ONLY=secrets-backup` and `make test ONLY=secrets-restore` cover all of it against real `age` and a
throwaway key, with Windows and the OneDrive stubbed; `make test ONLY=chezmoiignore` covers the gate.

## Home-Secrets Sync

The backups above keep each device's history; `secrets-sync` keeps the devices themselves in step.
Every WSL device that has a tool's folder shares one copy of it -- the kubeconfigs in
`~/.kube/config-files`, John's cracked hashes in `~/.john/john.pot`, sqlmap's targets in
`~/.sqlmap/output` -- merged through the personal OneDrive without a server, and a delete on one
device reaches the others. Usage and recovery are in `.docs/secrets-sync.md`.

| Part | Where |
|------|-------|
| The tools, how each merges, the hub, the guards | `.chezmoidata/secrets-sync.yaml` |
| The merge | `dot_local/bin/executable_secrets-sync.tmpl`, run hourly by `secrets-sync.timer` |
| The hub | `%OneDriveConsumer%\Backup\sync\<tool>\<device>.tar.age`: one snapshot per tool and device |
| What each device last synced, and the conflicts it kept | `~/.local/state/secrets-sync/<tool>/` and `~/.local/state/secrets-sync/conflicts/` |
| The key | the home-secrets backup key, `~/.ssh/secrets-backup-key` |
| The timer | `.chezmoiscripts/run_onchange_after_linux-020-setup-secrets-sync.sh.tmpl` enables it (WSL, systemd) |
| Gate | `.chezmoiignore`: WSL only, beside the backups |

**Keep these:**

1. **No device writes another's file.** OneDrive has no locking: two devices rewriting one file
   before it syncs leave `<name>-<COMPUTER>` behind, a silent fork. Each device writes only
   `<tool>/<device>.tar.age` and merges on read, so the hub needs no lock and has no conflicts of its
   own. A single shared file per tool is the one layout that cannot work.
2. **A delete needs the base.** A union of snapshots brings every delete back. The base -- what this
   device last synced -- turns "in the base, gone from the folder" into a tombstone, and tells a
   device joining (no base: delete nothing) from one whose folder vanished (base full, folder gone:
   refused). Deleting a base is how a device rejoins on purpose, never a fix for a refused run.
3. **The newest change wins by modification time; a delete is dated just after the deleting device
   last synced.** A machine restored from an old archive therefore takes the newer copies instead of
   pushing its old ones out, and a delete beats every copy that existed when the device last saw the
   entry but loses to a change it never saw. A local change that loses is kept under `conflicts/`, and
   so is a concurrent change the winning device beat. Records compare by time, then live over delete,
   then digest: a total order, so every device picks the same winner and they converge. A delete
   that beat only the version it names would break that, since three records could then beat each
   other in a circle.
4. **Every manifest carries an HMAC keyed from the identity's secret half.** The recipient is public
   (`.chezmoidata/age-keys.yaml`), so encryption alone would let anyone who can write to the OneDrive
   plant a kubeconfig whose `exec` plugin runs on every device, or tombstones that empty them. A
   snapshot that fails it is skipped, nothing of it is written, and the unit fails. The HMAC is
   computed with `printf` and `sha256sum`, so the key never reaches a command line; every entry taken
   is checked against its manifest's digest.
5. **Lines a file keeps to itself never sync.** `kubectl config use-context` writes `current-context`
   into the first file in `KUBECONFIG` that has one, which the shell's loader makes a
   `config-files` file (verified: it rewrote that file, not `~/.kube/config`). Synced, a context
   switch on one device would switch every device's cluster. `localLines` keeps those lines out of
   every comparison and snapshot, and keeps a device's own when a newer copy arrives.
6. **Both guards count what this device deletes.** A tool folder that vanished, and a run publishing
   deletes of more than `maxDeletePercent` of a tool, stop until `--allow-deletes`. A delete another
   device published passed that device's guard and is applied as it is: counting it again would make
   every device repeat the flag.
7. **`~/.kube/config`, `john.log` and the rest of `~/.sqlmap` stay per device**, in the backups.
   `~/.kube/config`'s contexts sit on the machine's own loopback (Docker Desktop, kind). A tool syncs
   on a device that has its folder (`~/.kube`, `~/.john`, `~/.sqlmap`), so a machine without John
   never gets a `~/.john`. OmniRoute's database is one gateway's state and is not synced at all;
   `omniroute-restore --device` moves the gateway.
8. **The backups stay underneath.** A sync copies mistakes too; the dated archives are the way back.
   A `secrets-restore --force` on a syncing device is merged by the next run, where newer copies on
   the other devices win.
9. **Tombstones are forgotten after `tombstoneDays`** (365): a device that has not synced for longer
   can bring back what was deleted meanwhile.
10. **A new key republishes every snapshot.** The digest that decides whether a run publishes takes
    in the MAC key, so the first run after a rotation rewrites the device's snapshots with the new
    key though nothing changed. Left on the old key, a snapshot would be skipped as `encrypted to
    another key` by every device, its own included, and fail their runs until its folder changed.
    Until every device has applied the new key, each run meets someone's old snapshot, takes nothing
    from it and fails, saying so; the runs after the last device's apply go through. A device that
    never applies again keeps failing everyone's: delete its `<tool>/<device>.tar.age` from the hub.
    The sync uses the current key alone, never a kept one.

`make test ONLY=secrets-sync` covers 1 to 7, 9 and 10 with devices against one hub, real `age`, a
throwaway key and openssl's HMAC; `make test ONLY=chezmoiignore` covers the gate, and
`make test ONLY=wsl-systemd` the installer's systemd line.

## OpenCode V2 Through OmniRoute

OpenCode runs on the OmniRoute gateway: `dot_config/opencode/opencode.json.tmpl` renders to `~/.config/opencode/opencode.json`, with OmniRoute as the primary provider and `omniroute/auto/coding` as the default model. It discovers the catalog from the gateway's own `/v1/models`, which serves exactly what the API key allows, so no model list is carried here. The CLI that reads it on Linux is `ocode`, the fork build below; the official `opencode` binary is no longer installed. Setup and usage are in `.docs/opencode-local.md`.

| Part | Where |
|------|-------|
| Global config | `dot_config/opencode/opencode.json.tmpl`, applied on every platform that gets a shell |
| CLI | `ocode`, built into `~/.local/bin/ocode` by `run_after_linux-006-build-ocode.sh` (see "The Fork Build" below), Linux only |
| Look | `dot_config/opencode/cli.json` |
| Rules | `~/AGENTS.md`, the home guide chezmoi writes (see "The Home AGENTS.md"), which points at `rules/`, synced by aisync; a project's `AGENTS.md` arrives by discovery, and its `CLAUDE.md` through `instructions` |
| Key | the `cred:OMNIROUTE_API_KEY` field of the device note, exported by the credential loader and read at config load as `{env:OMNIROUTE_API_KEY}` |
| Web UI on the tailnet | `.chezmoidata/opencode.yaml` (port, share switch) read through `lib-opencode.tmpl`; `tailscale-up` forwards it as a plain-TCP `serve` entry, on loopback. Pair with `ocode pair --url http://<machine>.<tailnet>.ts.net:<webPort>`; see `.docs/opencode-local.md` |

**Keep these, each prevents a failure that was observed or measured:**

1. **`{env:VAR}` is load-time substitution; a `${VAR}` key is a silent 401.** OpenCode expands `{env:...}` and `{file:...}` anywhere in the document when it loads it, and `${...}` only inside a provider's `settings.baseURL`. Measured against the live gateway: with `${OMNIROUTE_API_KEY}` as the apiKey, discovery returns no models at all; with `{env:OMNIROUTE_API_KEY}`, the key's whole catalog.
2. **The model list is discovered, and the key policy is the source of truth.** `/v1/models` serves the ids the key's rules allow, so the repository holds no list to drift; allow a model in OmniRoute's dashboard, never here. The plugin drops `type: "image"` rows, keeps `context_length` as the window and `capabilities.tool_calling` as tool support; measured: 158 chat models of the key's 162 rows. It also turns `capabilities.effort_tiers` into the model's variants, which is why `local-services/omniroute/compose.yaml` sets `OMNIROUTE_DISABLE_THINKING_LEVEL_VARIANTS`: the `<model>-<tier>` rows OmniRoute adds by default listed every reasoning model once more per tier. A dashboard override of that flag wins over the Compose value.
3. **The MCP field is `environment`.** V2 reads `environment` on a local MCP server; an `env` key is ignored with no diagnostic, and the variable silently never reaches the server. `make test ONLY=opencode` asserts `environment` and the absence of `env` on every server.
4. **The `dotfiles` reference is absolute on purpose.** A local reference path resolves against the config document's directory unless absolute; the template renders `{{ .chezmoi.sourceDir }}`, so a session reads the actual dotfiles checkout (usually `~/.local/share/chezmoi`).
5. **Permissions are V2 ordered entries** (`{action, resource, effect}`), the same allowances as the Claude Code side; what the list does not allow, the TUI still asks for.

`make test ONLY=opencode` covers all of it without OpenCode or a gateway running: it renders the template on both platforms, parses the JSONC, and checks the provider, defaults, MCP server shape, reference, instructions and permissions. Removing the feature means `.chezmoiremove` entries for `~/.config/opencode/opencode.json` and `cli.json` -- not for the directory itself, where OpenCode keeps files of its own, including the aisync-synced rules, agents, commands and skills.

### The Fork Build (`ocode`)

`ocode` is the personal fork's build of OpenCode, carrying the custom features the official binary
lacks: the OmniRoute provider plugin and the `OPENCODE_DISABLE_CLAUDE_CODE` gate, both on branch
`reworked` of `rios0rios0/opencode`. `run_after_linux-006-build-ocode.sh` keeps it
current, checkout included: a missing one at `~/Development/github.com/rios0rios0/opencode` is cloned
from the fork straight onto that branch (the fork named `fork`, sst upstream `origin`), and an
existing one sitting on another branch is switched to it -- to its local `reworked`, or to a new one
tracking the fork's remote-tracking branch. That remote is found by its URL, not by its name: a
plain `git clone` of the fork, made by hand, calls it `origin`, and a checkout cloned that way, which
had never fetched `reworked` either, warned `has no reworked branch` on every apply. When the
fork's remote has never fetched the branch, the builder fetches it first, from the fork's public
HTTPS URL rather than the remote's own, which may be an SSH alias waiting on a 1Password approval
that nobody gives an unattended apply. The branch is not optional bookkeeping -- the build stamps the
channel onto whatever HEAD holds, so a checkout left on `main` would produce a binary labelled as
the fork and carrying none of its code. It then runs the fork's own single-platform build whenever
the checkout's HEAD moved past the last one, and
installs the result as `~/.local/bin/ocode`. The build pins the channel and version the Console
reads from the User-Agent -- `OPENCODE_CHANNEL=feat-provider-omniroute` and a build-stamped
`OPENCODE_VERSION` (`<release>-reworked.<%y%m%d%H%M>`, e.g. `2.1.4-reworked.2610241230`, with
`<release>` the checkout's `packages/cli/package.json` `version`, or 2.0.0 with a warning when that
names no release) -- because the free tier refuses client versions below 1.18.0, which a bare
branch build's `0.0.0-<branch>-<time>` preview version is; the stamp also makes each rebuild
replace the background service on the next launch. The marker
`~/.cache/ocode-built-commit` makes an unchanged apply a no-op, which is why this is a `run_after`
script that runs on every apply; `OCODE_SOURCE` names another checkout. No `bun`, a failed clone,
a failed fetch, a checkout with no remote for the fork, and a directory at the checkout's path that
is not a checkout are skips, never failures: the clone and the fetch because an apply with no
network must still finish, the missing remote because adding one is a person's call (the warning
names the command), and the directory because it may hold somebody's work. A failed build -- a
failed dependency install included -- is an error, retried by the next apply.

A running `ocode` -- the TUI or the server it spawns -- executes `~/.local/bin/ocode`, the file
the build replaces. The builder looks for the processes executing **that file** (through
`/proc/<pid>/exe`, not by name: an `ocode` started from another path holds no file of ours) and,
when it finds any, asks whether to kill them, because they are somebody's session and killing one
ends it. The answer never decides whether the build happens, though: the install stages the new
binary under a temporary name beside the target and renames it into place, and a rename replaces
the directory entry while the running process keeps the old inode. An answer of no -- and an
unattended run, where stdin answers nothing -- therefore leaves the session alone and builds
anyway, and the session keeps the binary it started with until it restarts; yes kills first, and
a process that survives SIGKILL is only warned about, never a reason to skip. An `ocode` started
*while* the build runs is safe for the same reason.

bun, the build's runtime, comes from `install_bun` (shared library, called by the Linux
installer) as `~/.bun/bin/bun`. The upstream `bun.sh/install` script would append its own PATH
line to the rc file of whichever shell `$SHELL` names -- `~/.zshrc`, which chezmoi owns and
rewrites -- so `install_bun` runs it with `SHELL` empty, which falls through to printing the
manual instruction, and `dot_zshenv.tmpl` carries the `~/.bun/bin` PATH block. The builder
resolves bun from PATH and falls back to `~/.bun/bin/bun`, so the first apply after the install
builds even though the running shell's PATH predates the export; only when neither answers is
the build skipped.

That bun is the machine's, though, and the checkout pins its own: the `packageManager` field of
its root `package.json` (`bun@X.Y.Z`), which upstream OpenCode's CI
(`.github/actions/setup-bun`) reads to install exactly that version. The two drift apart -- a
`bun upgrade`, a rebase that moves the pin -- and a newer bun is no drop-in: bun 1.4.4 refused a
patch file in the checkout (`hunk #10 does not apply to photon_rs.js`) that its 1.4.2 pin
applies. So on every build the builder runs `bun install --frozen-lockfile` in the checkout and
then the build, both with the pinned bun and with that bun's directory first on PATH, because
the root `postinstall` and the build spawn `bun` themselves. The pinned bun is the resolved one
when it is that version, and otherwise a copy under `~/.cache/ocode-bun/<version>/`, which the
first build that needs it downloads from bun's GitHub release, not through `bun.sh/install`,
which would replace `~/.bun`. The asset is the one `bun.sh/install` would pick:
`bun-linux-x64.zip`, its `-baseline` build on a CPU without AVX2, or `bun-linux-aarch64.zip`. The
zip is verified against the release's `SHASUMS256.txt` before anything is extracted, and the
binary is cached only once it reports the pinned version, so a build this CPU cannot start
never lands there. A missing or non-release pin (a range, `canary`, another package manager), an
unreadable `package.json`, an architecture bun publishes no build for and a failed download
all warn and fall back to the resolved bun, so an apply without the network still finishes.
Versions the checkout no longer pins stay in the cache until it is cleared (each is a whole bun
binary: 1.4.2 is 80 MB, 1.4.4 107 MB).

The install runs because the build takes it for granted: the fork's `--skip-install` skips only
the build's own cross-platform install of the native `@opentui/core` and `@opencode-ai/pty`
packages, and a fresh clone, which nothing had installed, failed with dozens of
`Could not resolve: "effect"`. `--frozen-lockfile` installs exactly `bun.lock`, as upstream's CI
does, and fails rather than rewrite the lockfile of somebody's checkout. Lifecycle scripts stay
on: the root `postinstall` restores the execute bit on node-pty's prebuilt `spawn-helper`. An
unchanged apply still runs neither.

`make test ONLY=ocode` covers the checkout the builder obtains itself (the clone onto the fork's
branch and the remote layout it leaves, the branch switch, the branch created from the fork's
remote-tracking one under whichever remote's URL is the fork's -- a plain clone's `origin` behind
`github.com-mine` included -- the fetch over HTTPS when that remote never fetched it, a failed
fetch, a checkout with no remote for the fork, a directory that is not a checkout, and a failed
clone that only warns), the skip without bun, the first build (including the channel and
release-grade version it carries, and the dependency install that precedes it), the no-op and
the rebuilds against stubbed `git` and `bun`, the running-`ocode` prompt with no answer, a
decline and an acceptance, the process started mid-build, the pinned bun against a stubbed
release (the resolved bun at the pin, a cached copy, a stale cached copy fetched again, the x64
and arm64 downloads, HTTPS-only, each then running the install and the build from the front of
PATH), every fallback (no network, a checksum mismatch, a binary that cannot start, an
unsupported architecture, a missing, non-release or unreadable pin), the failed install that
fails the apply, and the installer's skip, its `SHELL`-empty call, both failures, the Linux
wiring and the PATH block per platform.

`chezmoi apply` is not the only way to run the build: the `rebuild-ocode` zsh function (Linux
only) resolves the same script through `chezmoi source-path` and runs it, so a build can be
caught up after pulling the checkout, or when an apply found nothing to build, without a whole
apply. `make test ONLY=zshrc-functions` covers it.

## Tailscale

Every Linux machine joins the tailnet, through one client per machine: on WSL that client is
Windows', on bare metal `tailscaled`. `dot_local/bin/executable_tailscale-up.tmpl` and the
installer render one way or the other from the kernel, as `.chezmoiignore` does.

| Part | WSL | Bare metal |
|------|-----|------------|
| Client | Windows', `Tailscale.Tailscale` in `run_once_before_windows-001-install-dependencies.ps1.tmpl` | `tailscaled`, from Tailscale's apt repository |
| `tailscale` in a shell | `dot_local/bin/executable_tailscale`, a wrapper for `tailscale.exe` | the package's |
| Login | the Tailscale app on Windows | `tailscale-up`, which waits for the browser |
| Sharing the model's server | `tailscale-up`, through Windows' `tailscale serve` | `tailscale-up`, through `tailscale serve` |
| Sharing the ocode web UI | `tailscale-up`, the same way (`.chezmoidata/opencode.yaml`) | `tailscale-up`, the same way |
| `.chezmoiscripts/run_onchange_after_linux-010-setup-tailscale.sh.tmpl` | runs `tailscale-up --no-login`, nothing else | installs, enables `tailscaled`, logs in |
| Shell hook (`dot_zshrc.tmpl`, "Tailscale") | none | `tailscale-up --no-login` in every interactive zsh |

**Keep these:**

1. **On WSL the client is Windows', and nothing runs one inside WSL.** Tailscale's WSL guide says
   that with clients in both, WSL's traffic through the Windows one fails, because of "Tailscale
   packets not being able to fit in Tailscale packets". Windows' client also reaches what one in
   WSL cannot: Windows' own services, and Docker Desktop's containers, whose traffic leaves
   through Windows -- with the client in WSL, a container timed out on this machine's own tailnet
   address, because Windows had no route into the tailnet. The Linux removal script drops the
   Linux client from WSL machines that had it (an `apt` tombstone, which needs passwordless sudo),
   and `tailscale-up` warns while a `tailscaled` still runs there.
2. **Nothing on WSL waits for a login, needs root or runs per shell.** Windows' client is a service
   that starts with Windows and rejoins by itself, and its app owns the login. Asking it from
   every shell would launch a Windows process each time (130-330 ms measured), so WSL has no
   hook: the apply runs `tailscale-up --no-login`, which shares the model's server once Windows is
   on the tailnet and otherwise only hints. It leaves a client switched off in the app as it is;
   `tailscale-up` asked directly switches it back on with a bare `tailscale up`.
3. **WSL's share is Windows' `tailscale serve`, to `localhost:11434`.** The family of the relay's
   Windows listener follows the family of the WSL socket: Ollama binds IPv4 loopback, so the relay
   appears on Windows' `127.0.0.1`, and a dual-stack bind would put it on `::1` alone. `localhost`
   reaches whichever it is, so the share survives such a change unedited; WSL's own address would
   answer too, but it changes whenever WSL starts. A share left on the other literal is moved by the
   next apply (9). The wrapper's path is fixed; `TAILSCALE_EXE` names another.
4. **Bare metal: the shell's pass never waits and never asks for a password.** It runs in every
   interactive zsh, so a logged-out machine gets a one-line hint pointing at `tailscale-up`, not a
   login that blocks the prompt, and a failed daemon gets a hint, not `sudo systemctl`. A daemon
   that is enabled and not failed is still starting, and gets nothing at all.
5. **Bare metal: the operator is set once, through sudo, at the first login.** `--operator=$USER`
   is what lets the shell's pass bring a node back up, and `tailscale serve` run, without root.
6. **Bare metal: the shell's pass uses a bare `tailscale up`.** Only the bare form is the "just
   switch it back on" special case; any flag, even `--timeout`, makes `tailscale up` re-check every
   non-default preference and fail with `requires mentioning all non-default flags`. The direct
   call spells out both preferences for the same reason, and `tailscale set` re-applies them to a
   node logged in some other way without touching the rest.
7. **Bare metal: MagicDNS stays off (`--accept-dns=false`).** Without a DNS manager, tailscaled
   replaces `/etc/resolv.conf`, and every lookup fails while it is down. Peers are reached by
   address: `tailscale ip -4 <name>`, or `tailscale status --json`. WSL can leave MagicDNS on:
   it resolves through Windows (DNS tunneling, `nameserver 10.255.255.254`), whose client
   answers tailnet names without touching `/etc/resolv.conf`.
8. **Bare metal: the repository key is checked before apt trusts it:** exactly one key, with
   Tailscale's fingerprint. A keyring carrying a second key would make apt trust that one too.
   Upstream's `install.sh` maps every Kali release since 2021 to the Debian bullseye suite; the
   package is the same static build for every release.
9. **The installer tracks `tailscale-up`'s rendered digest**, so switching either `shareOnTailnet`
   (`local-llm.yaml`'s or `opencode.yaml`'s) or the local model on or off re-runs it, and the
   shares follow.
10. **A WSL machine serves only while its WSL runs.** `.wslconfig`'s `instanceIdleTimeout=-1`
    ("Keep WSL running", see "WSL Settings") stops Windows shutting WSL down once the last WSL
    terminal closes, so Ollama keeps serving the tailnet share. WSL still starts only when
    something launches it, though, so after a reboot or a sign-out the share forwards to a port
    nothing listens on until a WSL terminal opens once (RustDesk, on the desktop). Windows'
    client keeps the machine on the tailnet meanwhile, and `tailscale set --unattended=true`
    keeps it there after its user signs out and before the first sign-in after a reboot.
11. **The ocode web UI is a plain-TCP forward to loopback, on the port its channel implies.**
    `.chezmoidata/opencode.yaml` (through `lib-opencode.tmpl`) decides the port and whether it is
    shared, and `tailscale-up` forwards it exactly as it forwards Ollama's -- `serve --tcp`, never
    Funnel, to `localhost` on WSL and `127.0.0.1` on bare metal -- so the service keeps listening
    on loopback, and `ocode service set hostname 0.0.0.0`, which would open the port to the Wi-Fi
    network, is not needed. The fork derives the service's port from the channel the build stamps,
    so `webPort` has to follow `OPENCODE_CHANNEL` in the build script, which `make test ONLY=tailscale`
    checks. A phone pairs with `ocode pair --url http://<machine>.<tailnet>.ts.net:<webPort>`, the
    one way a reachable host gets into the one-time link and its QR code. The 30-day session that
    grants is signed with the service's password, which the service keeps across restarts, so
    `ocode service unset password` revokes every session, without putting a secret on a command
    line as `set password` would. Nothing starts the service at boot (the first `ocode`, `ocode
    pair` or `ocode service start` does), and a `serve` entry outlives the repository that set it:
    switching `shareOnTailnet` off leaves `tailscale serve --tcp=<webPort> off` to a person.

What the Linux client leaves behind on WSL is root's, so no tombstone reaches it:
`sudo apt-get purge -y tailscale` also removes `/var/lib/tailscale`, and
`sudo rm -f /etc/apt/sources.list.d/tailscale.list /usr/share/keyrings/tailscale-archive-keyring.gpg`
drops the repository. Delete that machine in the admin console too, so that Windows' node can
take its name.

`make test ONLY=tailscale` covers 1 to 7, 9 and 11 against stubs of both clients, `systemctl` and `sudo`,
and the removal on WSL alone; `make test ONLY=chezmoiignore` covers the gates.

## Shell History (Atuin)

Every interactive zsh, on Linux and Termux, records its history with Atuin, which syncs it,
end-to-end encrypted, through one server of our own on the tailnet. It replaced zsh-histdb, whose
database the repository carried as encrypted files that nothing ever committed again after March
2025. Setup, the one-time import and moving the server are in `.docs/atuin-sync.md`.

| Part | Where |
|------|-------|
| Settings: the server's device, how clients reach it, the port, per-device overrides | `.chezmoidata/atuin.yaml`, read through `.chezmoitemplates/lib-atuin.tmpl` |
| Client | `install_atuin` in the Linux installer (pinned release, SHA-256 per architecture); Termux's `atuin` package |
| Client settings | `dot_config/atuin/config.toml.tmpl`, Linux and Android only (`.chezmoiignore`) |
| Shell | `dot_zshrc.tmpl`, after Oh My Zsh |
| Server | `local-services/atuin/compose.yaml`, run by hand on the server's device, as OmniRoute is |
| Tailnet share | `tailscale-up`, on the server's device alone |
| The account's secrets | the 1Password item `account:` names (`Atuin` in `Private`), fields `password` and `key`, the key in the base64 form `atuin key --base64` prints |
| Login, on every apply | `run_after_linux-016-login-atuin.sh.tmpl`, `run_after_android-009-login-atuin.sh.tmpl` |
| zsh-histdb's history, once | `run_after_linux-017-import-atuin-history.sh.tmpl`, `run_after_android-010-import-atuin-history.sh.tmpl` |
| What the four share | `.chezmoitemplates/lib-atuin-account.sh` (`[atuin]` prefix) |
| Commands kept out of the history | `.chezmoidata/shell-history.yaml`, read by the client settings (`history_filter`) and by `dot_zshrc.tmpl` (a `zshaddhistory` hook) |

**Keep these:**

1. **One server.** Atuin servers never sync with each other, so `serverDevice` names exactly one; a
   container on a second device would hold a second, separate history. It is the laptop until a
   machine that is always on exists, and none does yet. Moving it leaves the old device's
   `tailscale serve` entry behind (Tailscale's item 11): `tailscale serve --tcp=8888 off` there.
2. **The server's own client syncs on loopback.** Under WSL the machine's own name resolves to
   `127.0.1.1` from `/etc/hosts`, not to its tailnet address, so `lib-atuin.tmpl` renders
   `127.0.0.1` for the server's device and `serverHost` for every other one.
3. **Clients find the server by its MagicDNS name, through the system resolver.** Atuin's HTTP client
   resolves names with getaddrinfo, so WSL asks Windows' Tailscale client and Termux the Tailscale
   app. Bare metal runs with `--accept-dns=false` (Tailscale's item 7), so a bare-metal device sets
   `serverHost` to the server's tailnet IP as its own override.
4. **Atuin starts after Oh My Zsh.** Oh My Zsh binds Ctrl-R and the up arrow to its own history
   search, and the last binding wins. `--disable-ai` keeps `?` an ordinary key.
5. **`update_check = false`.** It asks `api.atuin.sh` once an hour; the version is pinned here
   instead, so the client talks to nothing but our server.
6. **One release in three places:** `install_atuin`'s version, the server image's tag and digest, and
   Termux's package, which follows upstream. Bump the first two together.
7. **Registration stays closed.** `ATUIN_OPEN_REGISTRATION` defaults to `false`; it is opened only to
   register the account.
8. **Termux names itself.** It reports `localhost`, which every phone shares, so `.zshrc` exports
   `ATUIN_HOST_NAME` as the chezmoi `deviceName` there.
9. **`atuin import` is not synced by itself.** It fills the local database alone; the explicit
   `atuin sync` after it adds the imported commands to the record store and uploads them, which the
   background sync does not. Each device imports only the rows recorded under its `histdbHosts`
   (`lib-atuin.tmpl`): its hostname, both of the desktop's names, Termux's `localhost` renamed to
   the device's name. The laptop's database also held the desktop's March 2025 snapshot, which the
   desktop imports.
10. **zsh-histdb is gone; its data is not.** Its zinit checkout and its link into Oh My Zsh are
    tombstoned on Linux and Android. `~/.histdb` stays as a fallback.
11. **The login reads 1Password only when Atuin reports no session.** `atuin status` reports it from
    the local meta store before it reaches the network; logged in, it asks the server, with its
    timeouts cut to seconds so an offline apply does not wait half a minute. Linux reads the item's
    two fields through `op` at run time. Termux has no `op` a script can call, so chezmoi renders
    them into the script from its own session, the way aisync's key reaches the phone, and only when
    the render's own `atuin status` reports no session. The password reaches `atuin login` in
    `ATUIN_PASSWORD` and the key on its stdin, never on a command line or the terminal.
12. **Registration stays by hand.** The server's own device registers the account once (and is only
    warned about if it has no session); every other device logs in on its next apply.
13. **Neither script fails the apply.** No `op`, a locked 1Password, an unreachable server, a failed
    import: each is an `[atuin] WARN:` line and exit 0, and the next apply tries again. A failure
    of Atuin's own carries its report on one line: the `Error:` line and each cause under
    `Caused by:` that it does not already contain, joined by colons as eyre's one-line form joins
    them (`error sending request for url (…): client error (Connect): dns error: failed to lookup
    address information: …`). Never the last line, which is the `Location:` naming a line of
    Atuin's source, all a failed login on Termux once showed; never the error alone, which said
    only that the request failed when the phone's Tailscale was off.
14. **The import is once per Atuin database, by two markers, and only once logged in.** `atuin
    import` does not deduplicate, so `~/.atuin/data/.dotfiles-histdb-imported` -- not chezmoi's
    state, which `chezmoi state reset` and an edit of the script would undo -- records it. Only the
    explicit sync after it uploads the imported commands (9), so `.dotfiles-histdb-synced` is
    written once that sync succeeded, and every apply before then syncs again. The import waits for
    a session: a marker written before the login would leave nothing to run that sync. A device
    imported by hand needs the markers created by hand (`alien-a51` has the first, on 2026-10-28,
    and its next apply syncs and writes the second). The rows come from a private `VACUUM INTO`
    copy, so the import never reads a database zsh-histdb is still writing.
15. **A script's `atuin sync` needs `ATUIN_SESSION`.** Atuin's shell hook exports it; without it the
    sync's history-store initialisation fails with `Failed to find $ATUIN_SESSION in the
    environment`, so the import syncs as `ATUIN_SESSION="$(atuin uuid)" atuin sync`.
16. **Atuin 18.24.2 keeps its data in `~/.atuin/data/`** (`history.db`, `key`, `meta.db`), not in
    `~/.local/share/atuin` as older releases did.
17. **Termux writes Atuin's key file before `atuin login`.** Atuin creates that file by writing a
    temporary one and hard-linking it into place; Android refuses hard links in app storage with
    `EACCES`, and Atuin falls back to a plain write only when a file system reports them
    unsupported ([atuinsh/atuin#4329](https://github.com/atuinsh/atuin/issues/4329), open; still so
    in 18.24.4, Termux's package on 2026-11-01). Without the file the login fails before it reaches
    the server (`login.rs:271`), and so do search and `history end`, which load or create the key
    the same way. With it, Atuin only compares the key it is handed. The file takes the base64 form
    alone, so the item's `key` field holds `atuin key --base64`, which `atuin login` accepts as
    readily as the 24-word phrase; a phrase there gets a warning on Termux and no login. The path
    is Atuin's own (`atuin config get --resolved key_path`), and a rename puts the file there,
    which Android allows. Linux leaves the file to Atuin. Drop it once Termux's package carries a
    fix.
18. **No credential reaches either history.** A command typed with a leading space reaches neither:
    zsh drops it (`HIST_IGNORE_SPACE`, which Oh My Zsh's `lib/history.zsh` sets too, spelled out
    after it), and Atuin skips it by itself. `secrets_filter` stays on, but it knows a token only by
    its format (GitHub's, AWS's, npm's and more), never a password or a key known by where it sits.
    `.chezmoidata/shell-history.yaml` lists patterns for those -- an option such as `--password x`,
    `-p` after a registry's `login`, an `Authorization` or another credential's header, an
    assignment such as `GITHUB_TOKEN=x`, a URL's password, curl's `-u user:x`, OpenSSL's `pass:x`
    -- and Atuin's `history_filter` and a `zshaddhistory` hook in `.zshrc`, which keeps the same
    commands out of `~/.zsh_history`, both read that one list. A pattern matches a literal value
    alone: a value that starts with `$`, a backtick, `<`, `{` or `-` names where the secret is, and
    the command is kept. Two engines read every pattern, Rust's regex crate and the C library's
    POSIX expressions (bionic's on Termux), so each is written in what both read alike, as the
    file's header says, and a new one comes with commands it must refuse and commands it must keep
    in `test-shell-history.sh`. Nothing here removes what either history recorded before:
    `atuin history prune` deletes, on every device, the entries the filters refuse now
    (`--dry-run` lists them), while the server keeps their encrypted originals (see "What the
    server sees" in `.docs/atuin-sync.md`); `~/.zsh_history` and `~/.histdb` change only by hand.

`make test ONLY=atuin` covers 2 and 4 to 17, and the pinned install against a stubbed `curl`, with
the login and the import run against stubbed `atuin` and `op` and a zsh-histdb database built with
`sqlite3`; `make test ONLY=tailscale` covers the share on the server's device alone;
`make test ONLY=chezmoiignore` the platforms; `make test ONLY=script-order` that the login comes before the
import; `make test ONLY=shell-history` covers 18 through zsh and the pinned Atuin itself.

## systemd on WSL (Turned On by chezmoi)

The SSH agent bridge, Ollama, the OmniRoute and home-secrets backups and the home-secrets sync run as systemd user units, and WSL boots a
distribution with systemd only when `/etc/wsl.conf` has `systemd=true` under `[boot]`. Kali's WSL image ships no
`/etc/wsl.conf`, so PID 1 is WSL's own `init`. `systemctl --user` then fails with `Failed to connect
to user scope bus via local transport: No such file or directory` -- the socket it looks for in
`$XDG_RUNTIME_DIR`, WSLg's `/mnt/wslg/runtime-dir`, does not exist -- and none of those units can
start.

Two halves make the fix automatic, and both are needed:

| Half | Mechanism |
|------|-----------|
| Turn it on | `.chezmoiscripts/run_before_linux-000-enable-wsl-systemd.sh.tmpl` sets `systemd=true` under `[boot]` through sudo and says to restart WSL. It renders to nothing unless the kernel is WSL's and systemd is not PID 1, so it runs on every apply until WSL boots with systemd, and never after |
| Finish what waited | Each installer that calls `systemctl` -- the bridge, Ollama, the OmniRoute and home-secrets backups, the home-secrets sync, and Tailscale's bare-metal half -- renders `systemd running` or `systemd not running` into a comment. Without systemd it stopped early and exited 0, which chezmoi records as done; the line changing is what runs it again on the first apply after the restart |

On a machine that boots without systemd: `chezmoi apply` writes the file and the installers warn;
`wsl.exe --shutdown` and a new terminal start systemd; the next `chezmoi apply` sets up the bridge
and Ollama, pulling the model. Tailscale does not wait: on WSL its client is Windows' (see
"Tailscale").

**Keep these:**

1. **Every `run_once_` or `run_onchange_` script that calls `systemctl` carries the systemd line**,
   rendered from `stat "/run/systemd/system"`, the same test the script makes at run time. That
   directory exists exactly when systemd is PID 1; it is what `sd_booted()` checks.
2. **Wait for systemd with exit 0 only when it is not PID 1**, the one state the line records.
   With systemd running, a user manager the session cannot reach changes no line, so it is an
   error: only a non-zero exit makes chezmoi retry the script instead of recording it as done.
3. **The restart is the user's.** `wsl.exe --shutdown` ends every WSL process, the apply that would
   call it among them. The script tells a restart still due from one that did not take by comparing
   the file's mtime with PID 1's start, and points a WSL older than 0.67.6, which ignores the
   setting, at `wsl.exe --update`.
4. **The file is merged, never replaced.** Every other line of `/etc/wsl.conf` stays. A file that
   already asks for systemd is not rewritten, and a changed one is renamed over the old from a
   sibling, because WSL reads it at every boot.
5. **Expected failures are warnings.** A refused sudo or a distribution without systemd installed
   exits 0: this runs before every installer, where a non-zero exit would stop the whole apply.

`make test ONLY=wsl-systemd` covers the render gate, the merge, both restart messages, and the systemd
line in every installer that calls `systemctl`, which also catches a new one that lacks it.

## Claude Code Voice Input (WSL)

Voice input (push-to-talk on the spacebar) shells out to a recorder binary, probing three options in order:

1. `arecord` (ALSA) — probed first, but WSL exposes no `/dev/snd`, so this path can never succeed here
2. `sox` **and** `rec` — the working path on WSL
3. neither → voice input is reported unavailable and pauses after repeated failures

WSLg already provides the server half: it exports `PULSE_SERVER=unix:/mnt/wslg/PulseServer` and exposes a
`PulseAudioRDPSource` for the microphone. Only the client half is missing, which is why `sox` **and**
`libsox-fmt-pulse` both sit in the `utilities` array of the Linux dependency installer — plain `sox` cannot
reach the WSLg socket without the PulseAudio format handler, and the `sox` package is what provides `rec`.

The failure message ends with "If WSLg is not available (for example WSL1), run Claude Code in native Windows
instead." **That is not a diagnosis** — it is the tail of case 3 and prints whether or not WSLg is present.
Check for `sox` before concluding anything about WSLg.

`run_once_` keys its state on the SHA256 of the script's *contents*, so editing the `utilities` array changes the
hash and `chezmoi apply` re-runs the **whole** installer on machines that already ran the previous version. That is
how a newly added package reaches them — but budget for the 45-120 minute pass noted above, and do not cancel it
(the `install_*()` guards and apt idempotency make most of it a no-op). To pull in just these two packages ahead of
the next apply: `sudo apt install --no-install-recommends --yes sox libsox-fmt-pulse`.

`dot_zshrc.tmpl` must **not** alias `rec` or `play` — both are SoX binaries (`/usr/bin/rec` and `/usr/bin/play`,
from the `sox` package). asciinema previously took both names and shadowed SoX; it now uses the non-conflicting
`record` / `replay` pair. Claude Code was never affected (it spawns via `PATH`, not through an interactive
shell), but the aliases broke testing capture by hand:

```bash
rec -c 1 -r 16000 /tmp/mic-test.wav trim 0 3 && play /tmp/mic-test.wav
```

If SoX picks the wrong driver, force it with `AUDIODRIVER=pulse`.

## SSH Agent Bridge (WSL)

Every SSH key on this setup lives in 1Password on the Windows side. The `ssh` → `ssh.exe`
wrapper in `dot_local/bin/executable_ssh` carries that across the WSL boundary by **executing a
Windows binary** -- Win32-OpenSSH 10.4's, linked into `~/.local/bin` (see "Post-Quantum SSH") --
and commits are signed through the bridge below.

The wrapper does not reach a program that does SSH *itself* rather than shelling out to `ssh`. go-git
([AutoBump](https://github.com/rios0rios0/autobump)), Go's `x/crypto/ssh`, and libgit2
authenticate by dialing an `AF_UNIX` socket and speaking the agent protocol; they never
execute a binary, so `core.sshCommand` is never consulted and the wrapper is never invoked.
Go cannot dial a Windows named pipe, so for those tools the keys simply do not exist. That is
the whole shape of the bug it produces: `git push` works, and one tool reports
no usable SSH credential — which reads as that tool losing a key that demonstrably exists.

`dot_config/systemd/user/ssh-agent-bridge.socket` closes the gap. It listens on
`~/.ssh/agent.sock` and, per connection, hands the accepted socket to
`ssh-agent-bridge@.service`, which runs [npiperelay](https://github.com/jstarks/npiperelay)
to copy bytes to and from `\\.\pipe\openssh-ssh-agent`.

**`Accept=yes` is what removes the `socat` dependency.** The usual recipe for this bridge is
`socat UNIX-LISTEN:...,fork EXEC:'npiperelay.exe ...'`; systemd socket activation does the
same three things natively — listen, fork per connection, hand it over on stdio — so the
package is unnecessary, and so is a relay daemon spawned from a shell profile. Private keys
never leave 1Password, so its approval prompt still guards every signature.

Three placement decisions carry the design:

- **`.chezmoiignore` gates on the kernel, not the OS.** `"linux"` alone does not separate WSL
  from bare metal, where there is no Windows agent and the unit would point at an
  `npiperelay.exe` that is never installed. `test-chezmoiignore.sh` substitutes a literal
  kernel so both branches are assertable on any host — otherwise whichever kernel the test
  host happens to run would silently decide the result.
- **`SSH_AUTH_SOCK` is exported from `dot_zshenv.tmpl`, not `dot_zshrc.tmpl`.** The tools that
  need it are the ones a *non-interactive* shell launches (IDE terminals, MCP servers, Claude
  Code's Bash tool), and those read `.zshenv` only. Only the pointer belongs there: systemd
  binds the socket at login through `sockets.target`, and socket activation means the listener
  exists before anything connects. Spawning a relay from the profile would start one per shell.
  The path deliberately matches the Android agent's — both platforms answer `SSH_AUTH_SOCK` at
  `~/.ssh/agent.sock`, with a different provider behind it.
- **The installer is `run_onchange_after_`, not `run_once_before_`.** Existing machines already
  ran every `run_once_` script, so an installer added there would never reach them.

The relay download is pinned by version and verified against the SHA-256 upstream publishes;
a mismatch refuses to install rather than leaving a binary that fails once per connection.

Verify with the **Linux** `ssh-add` — the bare name resolves to the `ssh-add.exe` wrapper,
which would query the Windows agent directly and prove nothing about the bridge:

```bash
/usr/bin/ssh-add -l                              # should list the 1Password keys
systemctl --user status ssh-agent-bridge.socket  # should be active (listening)
```

The bridge needs systemd in WSL, which `chezmoi apply` turns on (see "systemd on WSL"). Until
WSL boots with it, the installer warns and exits 0, leaving `SSH_AUTH_SOCK` pointing at nothing,
and the first apply after the restart sets the bridge up.

**Commits are signed through the bridge too.** On WSL `dot_gitconfig.tmpl` sets
`gpg.ssh.program = ssh-keygen`: git hands it the public key from `user.signingkey`, and Linux's
`ssh-keygen -Y sign` takes the signature from the agent at `SSH_AUTH_SOCK`, the way Android signs
with its own agent at the same path; verification runs the same `ssh-keygen` against
`~/.config/git/allowed_signers`, Linux's copy of the file (Linux gets no `.ssh` from chezmoi).
Signing used to run 1Password's `op-ssh-sign-wsl` from `C:\Program Files\1Password\app\8\`, a
path only the machine-wide installer creates: the per-user installer puts it under
`%LOCALAPPDATA%\1Password`, and the Microsoft Store build exposes it as an app execution alias in
`%LOCALAPPDATA%\Microsoft\WindowsApps`, both under the *Windows* user's name, which WSL does not
know. On a machine with the Store build every commit failed with `cannot exec
'…/op-ssh-sign-wsl': No such file or directory` while `/usr/bin/ssh-add -l` listed every key
through the bridge. Signing now needs the bridge, so until WSL boots with systemd, `git commit`
fails with `Couldn't get agent socket`. Windows' own Git keeps 1Password's `op-ssh-sign.exe`,
found with `lookPath` -- the Store build's alias is on `PATH` -- and otherwise under Program Files
or in the per-user install, whichever exists. `make test ONLY=template-render` covers each
platform's signer and allowed-signers file.

## The 1Password Agent Offers the Device's Keys Alone (Windows)

Without a config of its own, 1Password's SSH agent offers every SSH Key item in the default vaults
(Personal, Private or Employee) of every account the app is signed in to, to any host that asks. The
SSH config pins one key per git host (`IdentitiesOnly`), but every other host was offered all 13
keys the agent held on 2026-12-15, seven of which no device note lists, one of them from another
account. `AppData/Local/1Password/config/ssh/agent.toml.tmpl` therefore writes the agent's own
config, `%LOCALAPPDATA%\1Password\config\ssh\agent.toml`, from the device note's `ssh:` lines, so
the agent offers that device's keys and no other, in the note's order. WSL needs nothing of its own:
its `ssh` and git run Windows' `ssh.exe`, and the bridge (see "SSH Agent Bridge (WSL)") relays the
same agent.

What 1Password's page on the file ("SSH agent config file", in its developer documentation) says the
agent does decides how the file is written:

| The agent | So |
|-----------|----|
| Reads a file that exists as the whole list, "even if the agent config file is empty" | A note that lists no key the agent can offer renders nothing, which chezmoi reads as no file: it writes none, and deletes one an earlier apply wrote. No file is the agent's default, never "offer no keys" |
| "Will stop running" on a file with an error, which it reports in the app's Developer settings alone | Every line is a comment, a blank line, `[[ssh-keys]]` or `item = "<ID>"`, and an item whose ID holds anything but letters, digits, `-` and `_` is left out with a warning, so no value ever needs escaping |
| Ignores an entry that matches no SSH Key item, an archived or a deleted one included | An `ssh:` line whose item is not an SSH Key item is left out with a warning |
| Offers its keys in the order of the `[[ssh-keys]]` sections | The note's order, each key once |
| Matches an item by name or ID, and "an item's ID only changes if you move it to a different vault" | Each key by its item's ID alone, with no vault or account: renaming an item changes nothing, no title reaches the disk, and both title shapes (see "Item names") render the same file |
| Reads a change at once, but "you may need to lock and then unlock 1Password" once the file is first created | Lock and unlock 1Password once after the apply that creates it |
| Goes back to its default once the file is deleted | That is the way back, below |

**Keep these:**

1. **Every key the device signs or connects with is an `ssh:` line of its note.** Windows' git signs
   through `op-ssh-sign.exe` and WSL's through the bridge, and every push over SSH and every SSH
   host go through this agent, so a key the note does not list is one nothing on the device can use.
   The note's lines resolve in the personal account's `Private` vault, as the SSH config's do, so a
   key from another account cannot be listed, and the agent no longer offers it.
2. **No usable key, no file.** Never render a file the agent would read as "offer no keys": a note
   whose `ssh:` lines name no SSH Key item with a usable ID keeps the agent's default, as before
   this file existed.
3. **IDs alone.** A `vault` or `account` beside the ID only narrows the match, and one that matched
   nothing -- a vault renamed, an account the app names otherwise -- would leave that key out
   without a word.
4. **Change the note, never the file.** Each apply writes it back from the note.

**Verify** after an apply, in PowerShell or in WSL: `ssh-add.exe -l` lists the note's `ssh:` keys
and no other, in its order, and the apply names each one, `[ssh-agent-config] the agent offers
"<title>"`. Should it still list every key, lock and unlock 1Password. This is unverified on the
Microsoft Store build of 1Password, whose package may see `%LOCALAPPDATA%` through a view of its
own; the winget build the Windows installer installs reads the path above.

**The way back.** Should SSH or commit signing stop finding a key, delete
`%LOCALAPPDATA%\1Password\config\ssh\agent.toml` (from WSL, under
`/mnt/c/Users/<user>/AppData/Local`): the agent offers its default keys again at once. The next
apply writes the file back, so fix the note first. A file the agent cannot read stops the agent, and
1Password names the error under Settings, Developer.

`make test ONLY=ssh-agent-config` covers the file byte for byte, its shape, the items left out, a
CRLF checkout, the empty render and a real apply in a sandbox home; `make test ONLY=chezmoiignore`
that Windows alone gets it; `make test ONLY=item-names` that both title shapes render the same
bytes; and `make test ONLY=op-wrapper` that it names no account on Windows.

## Post-Quantum SSH (Win32-OpenSSH on Windows and WSL)

Every SSH connection to GitHub, GitLab and Bitbucket exchanges its keys post-quantum, on Windows, on
WSL and on Termux, or does not happen: it never falls back to a classical exchange, whose recorded
traffic a quantum computer could decrypt later. Windows' own client,
`C:\Windows\System32\OpenSSH\ssh.exe`, is `OpenSSH_for_Windows_9.5p2`, whose `ssh -Q kex` names no
post-quantum exchange at all, so it agreed on `curve25519-sha256` with GitHub, and so did WSL's git,
whose `core.sshCommand` is `ssh.exe`. Win32-OpenSSH `10.4.0.0p1-Preview`, from its portable ZIP,
agreed on `mlkem768x25519-sha256` with `github.com`, `gist.github.com`, `gitlab.com` and
`bitbucket.org` on port 22 and with `ssh.github.com`, `altssh.gitlab.com` and `altssh.bitbucket.org`
on 443, and works with 1Password's agent pipe (measured on 2026-12-15).

| Part | Where |
|------|-------|
| The client, for the user, in `%LOCALAPPDATA%\Programs\OpenSSH` | `.chezmoiscripts/run_onchange_before_windows-005-install-openssh.ps1.tmpl` |
| Git on Windows | `core.sshCommand` in `dot_gitconfig.tmpl`: `<LOCALAPPDATA>/Programs/OpenSSH/ssh.exe`, in single quotes when the path holds a space or another character a shell would take apart |
| `ssh` and `ssh-add` in PowerShell 7 | `dot_config/powershell/profile.ps1` puts the folder first on the session's `PATH` |
| WSL's `ssh.exe` and `ssh-add.exe`, which git's `sshCommand` and the `ssh` and `ssh-add` wrappers run | links in `~/.local/bin`, from `.chezmoiscripts/run_before_linux-006-link-openssh.sh.tmpl` |
| No classical fallback | `KexAlgorithms -*curve25519*,ecdh-*,diffie-hellman-*` in the GitHub, gist, GitLab and Bitbucket blocks of `dot_ssh/config.tmpl` |

**Keep these:**

1. **`KexAlgorithms` is a removal list.** Its leading `-` takes every exchange that matches out of
   the client's defaults, which leaves the post-quantum hybrids: `mlkem768x25519-sha256` and
   `sntrup761x25519-sha512` (with its `@openssh.com` name) on 10.4 and on Linux's 10.6. Windows' 9.5
   is left with none and fails those hosts with `no matching key exchange method found`, which is
   the point. A list naming `mlkem768x25519-sha256` would stop 9.5 reading the file at all, for every
   host: `Unsupported KEX algorithm "mlkem768x25519-sha256"`, then `terminating, 1 bad configuration
   options`.
2. **Not on Azure DevOps, and not on the PEM hosts.** `ssh.dev.azure.com` and
   `vs-ssh.visualstudio.com` offer only classical exchanges (with the removal list: `no matching key
   exchange method found`), so their blocks keep the defaults, and 10.4 warns on every connection
   there that it is `not using a post-quantum key exchange algorithm` (OpenSSH 10.1's
   `WarnWeakCrypto`). The warning stays: it names the connections that are still classical. A PEM
   host is a server of its own, which may offer no post-quantum exchange either.
3. **The portable ZIP, never the MSI.** The MSI (`winget install Microsoft.OpenSSH.Preview`)
   installs and starts the `ssh-agent` service even with `ADDLOCAL=Client`, which takes
   `\\.\pipe\openssh-ssh-agent`, the pipe 1Password's agent answers on; it adds `sshd` with an
   inbound firewall rule for TCP 22, and puts itself first on the machine's `PATH`. The ZIP needs no
   administrator, service, firewall rule or `PATH` change. Nothing runs the ZIP's `install-sshd.ps1`
   or any other script of its, and nothing touches a service.
4. **The pin is checked before anything moves.** The script's header pins the release, the ZIP's
   SHA-256 and the SHA-256 of the `ssh.exe` inside it, and the extracted `ssh.exe` and `ssh-add.exe`
   must carry a valid Authenticode signature by `Microsoft Corporation`. A ZIP or a signature that
   does not match stops the run with what it found, and so does a stale `ssh.exe` pin, naming the
   digest to pin.
5. **An install whose `ssh.exe` has the pinned digest is left alone**, however it got there.
   Anything else is replaced whole: the release is expanded beside the folder, on the same volume,
   the folder is renamed aside, the release renamed in and the old one deleted, and a release that
   cannot move in puts the old one back. Windows refuses to rename a folder while a program in it
   runs -- `ssh.exe` behind a fetch, a push or a session, from Windows or from WSL -- so an upgrade
   then fails with the old install whole, never half replaced.
6. **A failure stops the apply, and the next apply tries again.** The script is
   `run_onchange_before_`: it runs before chezmoi writes the `.gitconfig` and `.ssh\config` that need
   the client, and exits 1 on any failure, which stops the apply there and records nothing. It runs
   again when its pins change, and when `ssh.exe` appears or goes: the line in its header renders
   `installed: yes` or `no`, so an install deleted by hand comes back.
7. **WSL links the install, on every apply.** The linker reads `%LOCALAPPDATA%` through `cmd.exe`
   and `wslpath`, and links `~/.local/bin/ssh.exe` and `ssh-add.exe` to the install, ahead of
   Windows' `System32\OpenSSH` on `PATH`; through interop a link runs the Windows program. It runs
   before the files and the after-scripts, so aisync's pull already takes it. Until Windows has the
   install it warns and links nothing, and the hosts in 1 refuse Windows' own client, since WSL's
   `ssh.exe` reads the Windows SSH config: apply on Windows, then on WSL. A link already right is left
   alone without a word, a stale one replaced by a rename, and a file that is not a link kept, with a
   warning. chezmoi manages neither link and `.chezmoiremove` names neither, so no apply removes them.
8. **Git finds the links through `PATH`.** WSL's `core.sshCommand` stays `ssh.exe`, so a process
   whose `PATH` lacks `~/.local/bin` runs System32's client and fails those hosts. That is the first
   apply on a new machine, which runs before `~/.local/bin` is on `PATH`: aisync's first clone warns,
   and the next apply, from zsh, clones it.
9. **Termux gets the same lines.** Its OpenSSH is 10.x, and every provider's port 22 and 443
   endpoints agreed on `mlkem768x25519-sha256` with OpenSSH 10.6p2 (measured on 2026-12-15).
10. **HTTPS to GitHub stays classical.** github.com's TLS 1.3 agrees on X25519 (OpenSSL 3.6.5:
    `Peer Temp Key: X25519, 253 bits`), and a handshake offering only `X25519MLKEM768` fails, so SSH
    is the post-quantum route there. The home guide makes it the default on WSL, with HTTPS through
    gh's credential helper for when the 1Password agent does not answer (see "The Home AGENTS.md").

To bump the pin, take the release's version and the `digest` of its `OpenSSH-Win64.zip` from
GitHub's API, and the SHA-256 of the `ssh.exe` inside it: the comment above the pin has the
commands. The change re-runs the script on every Windows machine on its next apply, and an `ssh.exe`
in use then stops that apply until it is closed.

`make test ONLY=openssh` covers 1 and 2 on the SSH config rendered for Windows and Android and
through the system `ssh -G`, the client git runs on each platform -- a user folder with a space and
an apostrophe included, through real git -- 6's state line, and 7 against stubbed `cmd.exe` and
`wslpath`; `make test ONLY=install-openssh-windows` covers 3 to 6 under pwsh, with the download,
the signature check and the renames stubbed; `make test ONLY=powershell-profile-windows` the `PATH`;
and `make test ONLY=script-order` that both scripts run before the files.

## Git Identities per Workspace

Every repository in a workspace commits and signs as the identity the workspace is named after. The
device note holds both halves: a `ws:<name>` field is a workspace, the directory the shell's
`<name>` alias cds into, and each `ssh:` entry names an SSH Key item whose `ssh alias`,
`ssh username`, `ssh email` and `public key` are an identity. A workspace whose name is an
identity's alias -- `ws:work` beside an item whose alias is `work` -- commits as that identity, and a
repository outside every workspace as `[user]`, the first `ssh:` entry's. Before, `[user]` applied
everywhere: every commit in a work repository carried the personal name and email and the personal
key's signature, unless someone had run `git ssh<alias>` in that repository first. A remote that
goes through one of the SSH config's `<host>-<alias>` hosts gets its key there, but one that names
the provider's own host (`git@ssh.dev.azure.com:…`) matches no Host block, so ssh offered it every
key in 1Password, the personal one included: on 2026-12-15 a bulk `git fetch` across a work
workspace failed on the one repository whose remote named the host itself. On WSL and Android such
a remote now connects through the workspace identity's key too.

| Part | Where |
|------|-------|
| The identities, their remote rewrites and the workspaces, read from the note | `.chezmoitemplates/lib-git-identities.tmpl` |
| An `[includeIf "gitdir:<workspace>/"]` per workspace of its identity, shallowest first; on WSL and Android one more of its remote rewrites, deepest first | `dot_gitconfig.tmpl`, Linux and Android |
| `~/.config/git/identities/<alias>`: `user.name`, `user.email`, `user.signingkey`, `gpg.format`; `~/.config/git/remotes/<alias>`: a `url.<base>.insteadOf` per provider's host, WSL and Android only | `run_after_linux-003-write-git-identities.sh.tmpl` and `run_after_android-002-write-git-identities.sh.tmpl`, through `.chezmoitemplates/lib-git-identities.sh` |

**Keep these:**

1. **The note is the only source.** The repository is public, so no alias, name, email or path is
   written in it: a new identity or workspace is an entry or a field on the note, which the next
   apply picks up. The `ws:` name has to equal the `ssh alias` exactly; a workspace named after no
   identity only gets its shell alias.
2. **The condition is the directory, not the remote.** A `gitdir:` include covers every repository
   below the workspace however it was cloned, a worktree wherever it is placed (its git directory
   sits inside the main repository's) and a submodule. A workspace inside another wins over it,
   because its include comes later. A repository outside every workspace keeps `[user]`; a
   `git config include.path ~/.config/git/identities/<alias>` in it, or an `includeIf` in
   `~/.gitconfig.local`, gives it an identity that follows 1Password, where `git ssh<alias>` copies
   the values once; including `~/.config/git/remotes/<alias>` the same way routes its remotes too.
3. **The includes come after `[user]` and before `~/.gitconfig.local`.** A workspace wins over the
   default and the machine's own file over both; a repository's own config wins over everything.
   The remote rewrites are the exception (8).
4. **A script writes the identities, because chezmoi cannot.** A target's name cannot come from
   1Password, and the aliases must stay out of the repository. Each file is staged beside its
   target and renamed over it, a file already in place is left alone, so an apply with nothing to
   change says nothing, and only files that start with the writer's marker line and whose alias
   left the note are deleted: a file without the marker is somebody's own. The script is
   `run_after_`, so an identity deleted by hand comes back on the next apply instead of its
   workspace committing as the default identity without a word.
5. **An unusable entry is skipped with a warning, never rendered.** An alias that is not a plain file
   name (it would become a path), a second item with an alias already taken, an item missing one of
   the three fields, a line break in one of them, and a workspace that is neither under `~` nor
   absolute. Names, emails and keys are escaped for git's quoted values.
6. **Not on Windows.** Its projects live in WSL, so `dot_gitconfig.tmpl` renders no include there
   and no writer runs.
7. **A remote on a provider's own SSH host connects through the workspace's key.**
   `~/.config/git/remotes/<alias>` rewrites `git@<host>:` and `ssh://git@<host>/` to
   `git@<host>-<alias>:` for the five hosts `dot_ssh/config.tmpl` gives every `ssh:` entry an alias
   of: `github.com`, `gist.github.com`, `gitlab.com`, `ssh.dev.azure.com` (whose alias is
   `dev.azure.com-<alias>`) and `bitbucket.org`. `<org>@vs-ssh.visualstudio.com:` stays as it is:
   its user is the organization, so no prefix catches it. A remote that already names an alias is
   never rewritten, which is how one repository connects through another key. It is a rewrite in git,
   not a `core.sshCommand`, because `GIT_SSH_COMMAND` replaces `core.sshCommand` -- the bulk
   operations set it -- but never the URL; and the `gitdir:` include holds for a `git clone` into a
   workspace as well, though its repository does not exist yet when the clone starts.
8. **The rewrites come deepest first, the identities shallowest first.** For `url.<base>.insteadOf`
   git takes the first of two equally long matches, where for `user.name` it takes the last value,
   and every identity rewrites the same hosts: in the identities' order, a work workspace inside a
   personal one would send its remotes through the personal key. The same rule keeps
   `~/.gitconfig.local` and a repository's own config from overriding a workspace's rewrite with a
   prefix of the same length; a longer prefix (`git@ssh.dev.azure.com:v3/<org>/`) or an alias in the
   remote's URL does.
9. **WSL and Android only, in step with the SSH config.** The aliases exist only there: WSL's
   `ssh.exe` reads the SSH config rendered on Windows, Android renders its own, and bare-metal Linux
   gets no `~/.ssh` from chezmoi (`.chezmoiignore`), where a rewrite would turn a remote that works
   into a host that does not resolve; the writer deletes any rewrites it finds there. The hosts are
   listed in `lib-git-identities.tmpl`, and `make test ONLY=git-identities` fails when that list and
   the Host blocks of the rendered SSH config part ways, in either direction.

`make test ONLY=git-identities` covers 1 to 9 against a mock 1Password: the library, the includes on
each platform, the rewrites against the rendered SSH config, the writers in a sandbox home, real
commits inside, between and outside nested workspaces, in a worktree placed elsewhere and in a
repository with an email of its own, and the URL git connects to in those repositories, in both URL
forms and in a clone, through a stand-in for ssh.

## The Pre-Commit Secret Scan

On Linux, `core.hooksPath` in `dot_gitconfig.tmpl` points every repository at one pre-commit hook,
which ggshield writes: GitGuardian scans the staged lines, and a commit that holds a secret is
refused. So is every commit ggshield cannot scan, and a workspace has a limited number of calls a
month. In December 2026 they ran out: no commit went through on the machine but with `--no-verify`,
which nothing scans. `run_after_linux-004-install-ggshield-hook.sh` now adds a part of our own after
ggshield's, and gitleaks scans the staged lines while no calls are left.

**Keep these:**

1. **gitleaks steps in for one failure only.** ggshield has to exit 128 and `ggshield quota --json`
   has to say that no calls remain: 128 is its code for every failure without one of its own. A
   finding (1), a refused token (3), a server that does not answer (4) and a quota that cannot be
   read refuse the commit, as before.
2. **A clean scan exits 0 and prints nothing, and the hook checks both.** gitleaks 8.30.1 exits 0
   when git cannot give it the diff (a `textconv` filter that fails), having only printed git's
   error. Under `--log-level error` it prints findings and errors alone, so any output refuses the
   commit. A file git treats as binary (`-diff` in `.gitattributes`) is scanned by neither tool.
3. **Git's colours are off for that scan.** gitleaks reads what `git diff` prints, and finds nothing
   in it under `color.ui=always` or `color.diff=always`. The hook adds `color.diff=false` to
   `GIT_CONFIG_PARAMETERS`, where `git -c` puts its settings, because git reads it last: a
   `git -c color.diff=always commit` wins over `GIT_CONFIG_COUNT`, and a secret would go through.
4. **The rule sets are CI's two.** gitleaks' own, or the repository's `.gitleaks.toml`, and then the
   one in the `rios0rios0/pipelines` checkout, where there is one. A false positive goes into the
   repository's `.gitleaksignore` as the fingerprint the hook prints, `<file>:<rule>:<line>`, which
   CI's scan of the history honours too.
5. **Nothing here installs gitleaks.** The shared pipelines' `make sast` installs the release it
   pins into `~/.local/bin` and replaces any other, so an install here would fight it. Without
   gitleaks the commit is refused, and the hook says that nothing scanned it.

`make test ONLY=ggshield-hook` makes real commits through the hook in a sandbox home, with a
stand-in for ggshield, so that no call is spent, and the real gitleaks, which CI installs.

## Windows PowerShell's Module Path (Every Windows Script)

Every PowerShell script chezmoi runs on Windows starts, after its `param()` block, by giving Windows
PowerShell 5.1 its own module path. chezmoi runs a `.ps1` script with Windows PowerShell unless it
finds PowerShell 7 on `PATH`: chezmoi before 2.69.4 never looks, and 2.69.4 and later accept only a
`pwsh.exe` that is a file, as PowerShell 7's installer puts in `C:\Program Files\PowerShell\7`. The
Microsoft Store's PowerShell 7 puts an app execution alias on `PATH` instead, which Go reports as an
irregular file. PowerShell 7 puts a folder holding its `pwsh.exe` first on its own `PATH` when it
starts, and everything it starts inherits it: the installer's build its own folder, so chezmoi run
from a prompt of that build always finds a file, and the Store's build its package's alias folder,
so chezmoi run from a prompt of that build runs every script with Windows PowerShell unless the
installer's build is on `PATH` too. Started from a PowerShell 7 prompt, chezmoi hands the Windows
PowerShell it starts PowerShell 7's `PSModulePath`, which lists PowerShell 7's folders first, and
Windows PowerShell then loads PowerShell 7's copies of its own modules:
`Microsoft.PowerShell.Utility` without `Get-FileHash` and `New-TemporaryFile`,
`Microsoft.PowerShell.Security` not at all (`Get-Acl`, `Set-Acl`, `Get-AuthenticodeSignature`), and
an `Expand-Archive` that calls a .NET method Windows PowerShell does not have. PowerShell 7 resets
the variable when it starts `powershell.exe` itself, never when another program stands between them.
In December 2026, `chezmoi update` from a prompt of the Store's build, on a machine whose `PATH`
held no other PowerShell 7, stopped at the OpenSSH install with `The term 'Get-FileHash' is not
recognized as the name of a cmdlet`, and nothing after it ran, before and after its chezmoi was
upgraded to 2.75.0.

| Rule | Why |
|------|-----|
| The block runs first, and no `param()` default calls a command (`[System.IO.Path]::Combine`, never `Join-Path`) | A module stays loaded from wherever it was first found, and PowerShell evaluates parameter defaults before the script's first line: one command from those modules before the path is set loads PowerShell 7's copy for the rest of the script |
| Only .NET and `Where-Object` inside it | `Where-Object` belongs to `Microsoft.PowerShell.Core`, which loads from no folder; `Join-Path` or `Select-Object` would load `Microsoft.PowerShell.Management` or `Microsoft.PowerShell.Utility` from PowerShell 7's |
| The path is rebuilt, never filtered | It is what a Windows PowerShell started from Explorer gets: the user's `Documents\WindowsPowerShell\Modules`, the user's and the machine's `PSModulePath` from the registry, and the folders under Program Files and `$PSHOME`. Filtering PowerShell 7's folders out of the inherited value would have to know where every build of it installs, the Microsoft Store's under `WindowsApps` among them |
| Only under the `Desktop` edition | PowerShell 7 has its own path already, and the tests dot-source the scripts under it |
| In a key writer, inside its `{{ if }}` | A device note that lists no key must still render an empty script, which chezmoi does not run |
| The same block, byte for byte, in every other script | `make test ONLY=windows-module-path` finds every `run_*.ps1` and `run_*.ps1.tmpl` script by its name and fails one without the block or with anything that runs before it: code, a template action other than a comment, an assignment, `if`, `else`, `end`, `range` or `warnf`, or one that shares its line, and a command in a `param()` default, in any case. An alias there is PSScriptAnalyzer's `PSAvoidUsingCmdletAliases` to catch, in `make lint` |
| `run_once_` scripts too | A `run_once_` script that only warns about a failed step is recorded as done and never runs again: the dependency installer warns about each download that fails, so one the inherited path broke, RustDesk's or PowerPanel Business's, stayed missing for good. Adding the block to the installer, the WSL setup and the known-hosts scan made each run once more on every Windows device, which installed whatever was missing and may have asked again about moving WSL's disks |

Measured on Windows 11 with Windows PowerShell 5.1.26100 and PowerShell 7.7.1, with a script calling
`Get-FileHash`, `New-TemporaryFile`, `Compress-Archive`, `Expand-Archive`,
`Get-AuthenticodeSignature`, `Get-Acl` and `Set-Acl`. Run by chezmoi 2.69.3 from PowerShell 7, each
of them failed without the block and passed with it; run by chezmoi 2.69.3 from Windows PowerShell,
they passed either way. With only the Store build's aliases on `PATH`, in `WindowsApps` or its
package's folder there, chezmoi 2.74.2's `dump-config` picks `powershell` for `.ps1` scripts, and
`pwsh` once `C:\Program Files\PowerShell\7` is there too; 2.75.0 checks `PATH` with the same code.
PowerShell 7.6.11 from its installer, started from Windows PowerShell with neither its folder nor
`WindowsApps` on `PATH`, put `C:\Program Files\PowerShell\7` first on its own, and chezmoi 2.74.2
run from it picked `pwsh`. Where it picks `pwsh`, the block does nothing. Without the block, an
apply started from Windows PowerShell (`powershell -NoProfile -Command "chezmoi apply"`) works too,
since PowerShell 7 resets the variable for the `powershell.exe` it starts.

## Windows Package Detection (winget list, Not export)

`Install-PackageList` in `run_once_before_windows-001-install-dependencies.ps1.tmpl` decides what is
already installed with `winget list --id <id> --exact --source <source>`, one call per entry
(about 1.3 s each). It used to read `winget export` once, which looked cheaper and was wrong:
export leaves out packages that are installed -- on the machine this was found on it omitted
GIMP, Codex, yq, ShellCheck, the Copilot CLI and the EA app -- so every run installed them again.

| Rule | Why |
|------|-----|
| Every entry is an **exact** ID in its source | Detection and install both pass `--exact`. Without it `winget install` accepts a partial match, which is how `PerformanceTest` quietly meant `PassMark.PerformanceTest` while never counting as installed. Check a new entry with `winget show --id <id> --exact --source <source>` |
| `msstore:<id>` names a Microsoft Store app | Spotify is `msstore:9NCBCSZSJRSB`: the Store edition is what the machine had, and the `Spotify.Spotify` installer refuses to run beside it (exit code 29, logged as `A Windows Store install of Spotify is already on the system`). winget matches a Store app to its ID only when asked in the `msstore` source |
| A failed install is a `WARN`, never "installed successfully" | The script prints winget's exit code and ends with the list of everything that failed, RustDesk included. It still exits 0, because a failing `run_once_before_` script aborts the apply before any file is written; the cost is that a failed package is retried only when the script changes |

`make test ONLY=install-dependencies-windows` runs `Install-PackageList` against a stubbed `winget`.
A package winget can install but never find stays out of these lists: see "Armoury Crate on
Windows".

## Windows Fonts (Per User, Before Every Apply)

`run_before_windows-003-install-fonts.ps1` installs MesloLGS NF -- the face Windows Terminal's
profiles name -- and the FiraCode and Meslo Nerd Fonts for the current user: into
`%LOCALAPPDATA%\Microsoft\Windows\Fonts`, registered under `HKCU`, which Windows 10 1809 and
later load without administrator rights.

| Rule | Why |
|------|-----|
| Per user, never `$env:WINDIR\Fonts` | The machine-wide copy needed an elevated shell. The `run_once_` version warned and exited 0 without one, chezmoi recorded it as done, and Windows Terminal opened with "MesloLGS NF" not found for good |
| `run_before_`, reporting each family as already installed or installing it | A family missing from both the user's and the machine's fonts folder is installed on the next apply, whatever happened before; a family a machine-wide install already provides is left alone |
| A failed download warns and exits 0 | The next apply retries it anyway, so it never stops an apply |
| Never `New-Item -Force` on the `HKCU` fonts key | On an existing registry key it recreates the key, dropping every other font registered there |

`make test ONLY=install-fonts-windows` covers it under pwsh, with the downloads and the registry stubbed.

## PowerShell Profile (Oh My Posh)

PowerShell 7 starts with Oh My Posh and the `~/.oh-my-posh.json` theme through
`dot_config/powershell/profile.ps1`, a profile chezmoi keeps in the user folder
(`~\.config\powershell\profile.ps1`, Windows only). PowerShell does not read it by itself: the
PowerShell profile in Windows Terminal's
`AppData/Local/Packages/Microsoft.WindowsTerminal_+/LocalState/settings.json`, which
`run_after_windows-003-copy-app-data-files.ps1.tmpl` copies on every apply, starts it with
`pwsh.exe -NoExit -Command ". $HOME/.config/powershell/profile.ps1"`.

| Rule | Why |
|------|-----|
| The profile lives in the user folder, never in Documents | PowerShell reads its own profile only from the Documents folder Windows reports, which OneDrive moves -- on alien-a51 to `OneDrive - <organization>\Documents`, with no `C:\Users\<user>\Documents` left at all -- and which Controlled Folder Access guards. Defender blocked the script that used to write the profile there (event 1123), and because `Set-Content` failed without stopping, that script reported success |
| Dot-sourced with `.`, after `-NoExit` | `-Command` runs at the session's global scope, so the prompt Oh My Posh sets up, and anything else the profile defines, stays in the session; `-File` would run it in a script scope whose definitions are gone when the prompt appears |
| `pwsh.exe`, by name | Setting `commandline` replaces the one Windows Terminal generates for the profile, so it has to name PowerShell itself; `pwsh.exe` resolves through `PATH` -- for the Store build, its app execution alias in `%LOCALAPPDATA%\Microsoft\WindowsApps` -- whichever version is installed, and every apply makes sure a folder on `PATH` holds it (see "PowerShell 7 on PATH") |
| PowerShell 7 only | Windows PowerShell 5.1 runs no profile under its default execution policy (`Restricted`) -- `oh-my-posh init` failed there with `UnauthorizedAccess` -- and loosening that policy is the user's decision, not an apply's |
| Win32-OpenSSH's folder first on the session's `PATH`, once, where its `ssh.exe` exists | The machine's `PATH` puts Windows' own client, `System32\OpenSSH`, ahead of every user entry, so `ssh` and `ssh-add` would run 9.5, which the SSH config's GitHub, GitLab and Bitbucket hosts refuse (see "Post-Quantum SSH"). The session's `PATH` only, never the registry's: a `PATH` the profile does not run under keeps Windows' order, which Git does not depend on, since its `core.sshCommand` names the file. In a script block, so its variables stay out of the session |

A PowerShell 7 started outside Windows Terminal -- VS Code's terminal, `pwsh` typed in another
shell -- reads only the Documents profile and starts without Oh My Posh; give that launcher the
same arguments.

`make test ONLY=powershell-profile-windows` runs the command line from `settings.json` in a child pwsh
against a scratch home: Oh My Posh's init gets the theme's path and its output lands in the session,
a machine without Oh My Posh starts with no error, and Win32-OpenSSH's folder comes first on `PATH`
once, with no variable left in the session, only where its `ssh.exe` exists.

## PowerShell 7 on PATH (Every Apply)

`run_after_windows-004-add-powershell-to-path.ps1` adds PowerShell 7's folder to the end of the
user's `PATH` when no folder on the machine's or the user's `PATH` holds `pwsh.exe`. Windows
Terminal's PowerShell profile starts `pwsh.exe` by name (see "PowerShell Profile"), and with the
folder on neither `PATH` it does not open, failing with `[error 2147942402 (0x80070002) when
launching ...] The system cannot find the file specified` while PowerShell 7 is installed. The
profile Windows Terminal generates by itself names the full path it finds, which is why nothing
showed this until the profile named `pwsh.exe`: in November 2026 a machine had PowerShell 7.6.10 in
`C:\Program Files\PowerShell\7`, installed through its EXE bundle, with that folder on neither
`PATH`.

| Rule | Why |
|------|-----|
| The user's `PATH`, under `HKCU`, never the machine's | It needs no administrator rights, as the fonts' `HKCU` entries need none (see "Windows Fonts") |
| Any folder on either `PATH` that holds `pwsh.exe` counts | The installer's folder on the machine's `PATH`, or the Store build's alias in `%LOCALAPPDATA%\Microsoft\WindowsApps` on the user's, already lets Windows Terminal start it; nothing is written then |
| Variables expanded only in a `REG_EXPAND_SZ` value | Windows expands no other kind, so a `%VAR%` in a `REG_SZ` `PATH` leads nowhere and must not count |
| The folder the installer recorded, a stable version's before a preview's, the newest first, then `%ProgramFiles%\PowerShell\7` | `HKLM\SOFTWARE\Microsoft\PowerShellCore\InstalledVersions` names each version's folder, so a preview never takes `pwsh.exe` away from the stable build the profile is for; only a folder that holds `pwsh.exe` is taken |
| Appended, with every other entry, its variables and the value's kind kept | `[Environment]::SetEnvironmentVariable` would write `REG_SZ` with `%USERPROFILE%` and the like expanded for good, so the value is read with `DoNotExpandEnvironmentNames` and written back as the kind it was |
| `WM_SETTINGCHANGE` after the write | Explorer, which starts Windows Terminal, takes the new `PATH` without a sign-out; a Windows Terminal already open keeps the `PATH` it started with until it restarts |
| `run_after_`, every apply | An installer or an update that rewrites `PATH` without the folder is put right by the next apply |
| No PowerShell 7, a failed write and a failed broadcast only warn | The Windows installer installs `Microsoft.PowerShell`, and the next apply tries again; an apply never stops over it |

`make test ONLY=powershell-path-windows` covers it under pwsh, with the registry and the broadcast
stubbed.

## WSL Settings (.wslconfig)

`modify_dot_wslconfig` keeps the WSL settings `.chezmoidata/wsl.yaml` names in Windows'
`%UserProfile%\.wslconfig`, the file the WSL Settings app writes:

| Section | Key | Value | The app calls it |
|---------|-----|-------|------------------|
| `[experimental]` | `autoMemoryReclaim` | `Gradual` | Auto memory reclaim |
| `[experimental]` | `sparseVhd` | `true` | Enable sparse VHD by default |
| `[general]` | `instanceIdleTimeout` | `-1` | Keep WSL running |

**Keep these:**

1. **Merged, never written whole.** The app rewrites the same file, and another key -- a memory
   limit, a networking mode -- may be set there or by hand per machine. A managed key whose value
   differs is set back in place, a missing one joins the end of its section, and every other line
   stays; when nothing differs the file passes through byte for byte.
2. **Keys and values compare case-insensitively**, as WSL reads them: the app writes `Gradual`,
   the documentation `gradual`, and neither should rewrite the other.
3. **The file's own line endings and encoding stay.** The app writes CRLF with no final newline; a
   rewrite keeps whichever the file had, and a new file gets CRLF. A UTF-8 BOM, which Windows
   PowerShell 5.1's `Set-Content -Encoding UTF8` writes, stays in front and is read past: left in,
   it would hide the first section, and the merge would add a second one. A UTF-16 file, which its
   `>` and `Out-File` write, is passed through with a warning, because no line of it can be read
   and ASCII lines written into it would corrupt it.
4. **Nothing restarts WSL.** WSL reads the file only when its VM starts, and `wsl.exe --shutdown`
   would end every WSL process, the apply's own among them; the apply's line says so instead.
   `sparseVhd` applies to distributions created afterwards; an existing one is made sparse with
   `wsl.exe --manage <distro> --set-sparse true` while WSL is stopped.

`make test ONLY=modify-scripts` covers the merge (a new file, the app's file passing through, a value
set back with every other line kept, a BOM kept, a UTF-16 file left alone); `make test ONLY=chezmoiignore`
covers that only Windows gets it.

## Docker Desktop Settings (Windows)

`AppData/Roaming/Docker/modify_settings-store.json` keeps the Docker Desktop settings
`.chezmoidata/docker-desktop.yaml` names in Windows' `%APPDATA%\Docker\settings-store.json`:

| Setting | Value | Docker Desktop calls it |
|---------|-------|-------------------------|
| `IntegratedWslDistros` | gains `kali-linux` | Resources → WSL integration, per distribution |
| `EnableIntegrationWithDefaultWslDistro` | `true` | Enable integration with my default WSL distro |
| `AutoStart` | `true` | Start Docker Desktop when you sign in to your computer |

The WSL integration is what puts `docker` in WSL, which the OmniRoute start on apply and every
`docker compose` command in the docs run, and makes the containers' published ports reach WSL.
`AutoStart` is what brings the Atuin sync server and the OmniRoute stack back after a reboot; while it
was off, the OmniRoute start script could only print a hint. Both were off on `alien-a51` after its
reinstall in October 2026.

**Keep these:**

1. **Merged, never written whole.** Every other key is Docker Desktop's. A managed setting whose
   value differs is set back, a distribution joins `IntegratedWslDistros` after the ones listed and
   never replaces them, and when nothing differs the file passes through byte for byte. Invalid JSON
   fails the template, as every JSON merge here does (see "JSON Patching").
2. **It takes effect at Docker Desktop's next start.** Docker Desktop reads the file when it starts
   and writes it back from memory whenever a setting changes in its UI, so a change made there while
   it runs can drop the merge; the next apply merges again, with a `[docker-settings]` line naming
   what it set.
3. **A missing file is created with just these keys.** Docker Desktop is in the Windows installer's
   list, so a first apply may run before its first start; that start reads the file and fills in
   its defaults around it.
4. **Windows only, through `AppData`.** `.chezmoiignore` ignores `AppData` on every other platform
   and keeps it on Windows, where Windows Terminal's settings deploy from it too, so the file needs
   no rule of its own.

`make test ONLY=modify-scripts` covers the merge (a new file, a file passing through byte for byte, the
other keys and distributions kept, invalid JSON failing); `make test ONLY=chezmoiignore` resolves the
whole source state per platform with `chezmoi managed` and finds the file on Windows alone.

## WSL Disks Off the System Drive (Windows)

After installing Kali or updating WSL, `run_once_before_windows-002-configure-dependencies.ps1`
asks whether to move what WSL keeps on the system drive to another internal drive, and moves it on
a yes:

| What | From | To | How |
|------|------|----|-----|
| `kali-linux` | where `wsl --install` put it | `<drive>:\wsl\kali-linux` | `wsl --manage kali-linux --move`, then `wsl --set-default kali-linux` |
| Docker Desktop's data disk, `docker_data.vhdx`: every image, container and volume | `%LOCALAPPDATA%\Docker\wsl\disk` | `<drive>:\wsl\docker-desktop\disk` | copied, `CustomWslDistroDir` in `%APPDATA%\Docker\settings-store.json` pointed at it, the original deleted |
| The `docker-desktop` distribution, about 100 MB | `%LOCALAPPDATA%\Docker\wsl\main` | `<drive>:\wsl\docker-desktop\main` | `wsl --manage docker-desktop --move` |

A Docker Desktop that never started has no disks yet and gets only `CustomWslDistroDir`, so that its
first start creates them on that drive. The drive is a lettered NTFS or ReFS volume other than the
system drive, on a disk that cannot be unplugged, with room for what moves plus 10 GB; of those, the
one with the most free space.

**Keep these:**

1. **Docker's data moves through Docker's setting, never through `wsl --manage` alone.**
   `docker_data.vhdx` is no WSL distribution, so no `wsl` command moves it, and the `docker-desktop`
   distribution beside it is a 100 MB disk (the data disk was 28 GB on alien-a51): moving only the
   distribution frees nothing. Docker Desktop attaches the data disk from `<CustomWslDistroDir>\disk`
   at every start (its log: `WSL2 disk exists`, then `setting up data disk`), and the distribution
   goes into `main\` beside it, as in Docker Desktop's own folder.
2. **Copied, pointed at, then deleted.** The copy is flushed to its drive before the setting is
   written, and the original goes only after it: whatever step fails, Docker Desktop has a whole disk
   where its setting points, and a failed copy or setting deletes the copy. The copy is refused while
   anything writes to the disk (its guard handle shares it with readers only), and its owner is set to
   the user, as WSL does for every disk it writes: a file an elevated apply writes belongs to
   `BUILTIN\Administrators`, and WSL grants its VM access to a disk while impersonating the user.
3. **Docker Desktop and WSL stop first.** `docker desktop stop`, then `wsl --shutdown`, which releases
   the data disk however Docker attached it, and `docker desktop start` after when it was running.
   `wsl --manage --move` refuses a running distribution, so only `kali-linux` is stopped when only it
   moves. A Docker Desktop that does not stop keeps its disks; a WSL that does not shut down moves
   nothing.
4. **Never over a disk already there.** After Windows is reinstalled, `<drive>:\wsl` may hold the
   previous install's disks; a part whose target already holds one stays, with a WARN.
5. **The drive need not have more free space than the system drive.** Getting WSL off it is the
   point: alien-a51's `D:`, which holds `kali-linux` by choice, had less free space than `C:` (650 GB
   against 664 GB), so the question shows both. A USB disk's volume reports its drive type as fixed
   (alien-a51's external disk does), so the disk's bus is checked instead.
6. **Asked once, never failing the apply.** A `run_once_` script asks on a fresh machine's first
   apply, and again only when it changes. Without a terminal (chezmoi hands its scripts its own
   stdin) it asks nothing, and a "no" moves nothing; both print the commands to run later. Every
   failure is a WARN.
7. **`CustomWslDistroDir` stays out of `.chezmoidata/docker-desktop.yaml`.** It is per machine and
   written once: managed, every apply would set it back, away from a disk moved later through Docker
   Desktop's own settings.

`make test ONLY=configure-dependencies-windows` covers the drive chosen (alien-a51's drives, an
unpluggable one with more room, FAT and exFAT, the headroom), a disk already in a target folder, the
question and its absence, and the move with every step failing in turn, against stubbed `wsl` and
`docker`, with the copy made in a scratch folder.

## RustDesk on Windows (GitHub Release, Not winget)

RustDesk is the remote-access tool, and it must **not** go back into the `$utilities` winget
list: its publisher had every `RustDesk.RustDesk` version removed from winget in March 2026,
after Microsoft's scan falsely flagged it as malware and it could not be allowlisted again
([microsoft/winget-pkgs#352094](https://github.com/microsoft/winget-pkgs/issues/352094)).
`winget install RustDesk.RustDesk` now fails with `No package found`.

`Install-RustDesk` in `run_once_before_windows-001-install-dependencies.ps1.tmpl` installs the
release MSI instead, through `Save-VerifiedDownload`:

| Check | Why |
|-------|-----|
| SHA-256 pinned to one MSI | Pins the exact bytes. RustDesk publishes no checksum file, so the pin is GitHub's asset `digest`, which on its own proves only that GitHub served what GitHub holds |
| Authenticode signature `Valid`, signer `PURSLANE` | The provenance the pin lacks: a pin bumped from a tampered release still installs nothing RustDesk did not sign. Verified 2026-09-29: the `1.4.9` MSI and the working manual install share signer thumbprint `4230334F8A7DD84E50D0273EF379E8B4A82F5DA5` |
| Skipped when an Uninstall entry is named `RustDesk` | The `.exe` installer registers the key `RustDesk`, the MSI its product code, and both use that display name, so a manual install is left alone instead of getting a second copy beside it |

The MSI is per-machine (`ALLUSERS=1`) and registers the `RustDesk` service, so it runs with
`/passive`, not `/qn`: a non-elevated apply then raises a UAC prompt instead of failing
silently. To bump the pin, take the new MSI's `digest` from the release API; the signer check
needs no change unless RustDesk changes certificates.

## Armoury Crate on Windows (winget Runs It, Never Finds It)

Every Windows device here has ROG gear, so `Install-ArmouryCrate`, in
`run_once_before_windows-001-install-dependencies.ps1.tmpl`, runs on all of them. A PC that is not
ASUS's still gets the peripherals' settings ([ASUS's FAQ](https://www.asus.com/support/faq/1041654/),
1-1-4). It is a function and not an entry in `$hardware` because `Asus.ArmouryCrate` is not an
installer winget can manage: it is ASUS's install tool in a ZIP, and both halves of `Install-PackageList`
fail on it.

| Fact | Consequence |
|------|-------------|
| The manifest names no product code or package family, so nothing ties what the tool installs to the package | `winget list --id Asus.ArmouryCrate` never finds it, and the list would start the tool on every run, which is what `TODO: it's never found. Always asking to install` was. The app's MSIX decides instead: `B9ECED6F.ArmouryCrate`, what the tool itself looks for with `Get-AppxPackage`, and the package of Store product `9PM9DFQRDH3F` |
| The tool parses its argument only when the first character is `-` (read out of `ArmouryCrateInstaller.exe` 3.3.6.0); anything else lands on `Parameter = default, Default Manually Download & Install Mode` | The manifest's `/SILENT` opens the interactive installer, which stops the script until someone clicks through it. `--override "-silent"` replaces it. The dash is what matters: the comparison itself ignores case |
| `-silent` hands over to ASUS's `AsusROGLSLService`, which runs the installer's window hidden | `winget` can return before the app is registered, so exit code 0 is reported as a hand-over, never as installed. The next run of the script is what checks. It runs last in the script, because an installer that starts beside a running one can fail on it |
| ASUS documents the install tool, and names the Store only for updates | The tool also installs the services the app needs, so the Store product is not the route here, however easily `msstore:` could find it |
| `ArmouryCrateInstallTool.zip` sits behind an unversioned URL that the manifest pins by SHA-256 | When ASUS replaces the file, `winget install` fails on the hash until the manifest follows: a `WARN` in the final list, retried when the script next changes |

**Not yet run end to end on a device.** Everything above comes from the manifest and the tool's own
code, and the script is tested against stubs. Whether `-silent` finishes the install unattended on a
machine that is not ASUS's is what the first apply shows: `Get-AppxPackage B9ECED6F.ArmouryCrate`
lists the app when it did. If it never appears, run `ArmouryCrateInstaller.exe` by hand; the check
above then sees that install too.

`make test ONLY=install-dependencies-windows` covers the check, the switch and the failures, and
`make test ONLY=template-render` that every device installs it, last.

## PowerPanel Business on the UPS's Device

The UPS, a CyberPower OL1500RTXL2U, reaches one machine over USB, and `.chezmoidata/ups.yaml` names
it: `ups.device`, read the way `atuin.serverDevice` is. That key is the only reason the Windows
installer is a template, and on that device alone the script calls `Install-PowerPanelBusiness`.

| Fact | Consequence |
|------|-------------|
| CyberPower's [page for this UPS](https://www.cyberpowersystems.com/product/ups/smart-app-online/ol1500rtxl2u/) lists PowerPanel Business, and its [software selector](https://www.cyberpower.com/global/en/tools/selector/software) maps all 44 OL and OLS models it knows to Business, `OL1500ERTXL2U`, this model's 230 V twin, among them | Not `CyberPowerSystems.PowerPanel.Personal`, which the script carried commented out: Personal is the selector's answer for the home range. Its page does say "any CyberPower UPS", so it may well run here, but it is not what the vendor recommends for this series |
| Business has three modules: Local reads a UPS over USB or serial, Remote a network card, and Management watches other machines. Local and Remote cannot share a computer | Local is the one needed, and it ships with Remote in `PPB_Windows_v<version>.exe`. `CyberPowerSystems.PowerPanel.Business.Management`, the only Business package in winget, is the wrong module |
| The installer comes from CyberPower's CDN through `Save-VerifiedDownload` | SHA-256 pinned to one file, signer `Cyber Power Systems, Inc.`. To bump it, take the version from the UPS's page and hash that file |
| It is install4j, and its launcher runs as its invoker. CyberPower's [silent install guide](https://wiki.cyberpowersystems.de/WIKI%20Stuff/Guides_BestPractise_PDF/Quick%20Guides%20Software/PPBAllgemein/Silent%20installation/PowerPanel%20Business%20Silent%20Installation-Windows.pdf) runs it with `-q`, as Administrator, beside a file of the same name ending in `.varfile` that holds `installModule=local` | The script writes that file and elevates. The file is a Java properties file, so it is written in ASCII: a byte order mark would hide the key |
| The guide's window closes after about three seconds, and it checks the install by the service | `PowerPanel Business Service` decides, for up to five minutes after the launcher returns; the same check skips a machine that has it. A service that never appears is a `WARN` in the final list |
| `Start-Process -Wait` also waits for the process's descendants when it can put them in a job, which an elevated apply can | `Invoke-ElevatedInstaller` waits for the installer's own process instead, within five minutes, so nothing the installer leaves running can hold up the apply |
| [CVE-2023-25131](https://nvd.nist.gov/vuln/detail/cve-2023-25131): through 4.8.6, nothing ever asked anyone to replace the default `admin` password. The remedy is 4.9.0 or later and logging in once to change it | An unattended install leaves that login to a person, so the success line points at `http://localhost:3052/local`. Do it right after the apply |

**Keep these:**

1. **The device comes from `.chezmoidata/ups.yaml`, read with `get`.** `.deviceName` would abort the
   render on a config that predates it, before `run_before_000-verify-chezmoi-config` could report
   it (see "Config Data Comes From `chezmoi init`").
2. **The pin lives in the function, like RustDesk's, and only a new install follows it.** A machine
   with the service is skipped whatever its version, so bumping the pin upgrades nothing: PowerPanel
   updates itself, or by hand. `ups.device` changes only the rendered copies of the two devices
   involved.
3. **Moving the UPS leaves the old device alone.** It keeps PowerPanel until someone removes it: no
   tombstone can name a device.

**Not yet run on a device.** The download and its signature were checked on the 4.12.4 file without
running it, and the script is tested against stubs. `-q` and `installModule` are taken from
CyberPower's guide for 4.11.0, because install4j keeps its settings where they cannot be read without
running it. After the first apply, `http://localhost:3052/local` showing `LOCAL` in its header proves
the module.

`make test ONLY=install-dependencies-windows` covers the install, its wait and each failure, and
`make test ONLY=template-render` that only the UPS's device renders the call.

## No Ciphertext in the Repository

The repository is public, and it holds no ciphertext. Whatever it commits encrypted stays
fetchable after the key is retired or the file deleted -- from the history, from every clone and
from every pull request's ref, which no rewrite of the history takes back -- so a copy encrypted
to a classic key is open to whoever can one day break X25519, and any copy to whoever obtains the
key. Every token therefore lives in 1Password, and the repository holds only the files' layout.

**A new secret never goes through `chezmoi add --encrypt`.** Every token lives in 1Password as
fields, and the repository holds only the files' layouts:

1. **A credential a config file needs is one item per registry, profile or account**, listed by
   its title, `<type>:<context>@<target>`, on the note of each device that needs it, and the
   file's template iterates over them at render time: `docker:`, `npm:`, `aws:` and `azure-sp:`
   (see "1Password Template Pattern" for each type's fields and "Item names" for its titles, and
   `lib-device-items.tmpl`). The template skips an item that
   lacks a field it needs, with a warning; a file that holds a secret has a `private_` source, so
   it lands `0600`, and `.chezmoiignore` keeps it to the platforms that use it.
2. **A value only a shell needs is a `cred:NAME` field on the device note**, which the credential
   loader exports at runtime (see "Runtime Credential Lifecycle").
3. **Never a whole file in 1Password.** 1Password holds the values; the template holds the layout.
4. **Identifying values are item fields, never repository content.** A profile name, a feed's URL
   or an organisation's name would name an employer or a client: `~/.aws/config` takes its
   profiles' names from the `aws:` items, and `~/.npmrc` its registries from the `npm:` ones.
5. **Item titles appear only on device notes**, since a title can name an employer too. The
   repository, its fixtures and its documents use generic names.
6. **A device gets these files only when its note lists the items.** One that lists none gets a
   `~/.npmrc` holding npmjs alone, no AWS credentials and no Azure file, and a `~/.aws/config` only
   when it holds profiles of its own (8): a template that renders empty makes chezmoi remove its
   target, and so does a modify-template that outputs nothing, so an apply there deletes the copies
   an earlier one wrote. `make test ONLY=template-render` checks that, with what `chezmoi status`
   reports for such a home.
7. **The mock 1Password serves every item a template reads** (`.github/ci/fixtures/mock-op.sh`),
   with plain placeholders -- `fixture-<what>-placeholder` -- never a realistic key format or a PEM
   header, which gitleaks flags whatever the context. The fixture device note lists at least two
   items of each type and an incomplete one, and `make test ONLY=template-render` checks the renders
   byte for byte, for it and for a device that lists none.
8. **`~/.aws/config` is shared with the AWS CLI; `~/.aws/credentials` is not.** `aws login`,
   `aws configure sso` and `aws configure set` write profiles of their own into the config, which
   hold no secret and belong to the device, so `dot_aws/modify_config` merges instead of rendering
   the file. Each section an item writes carries a comment line of its own under its header,
   `# written by chezmoi from an aws: item on this device's note; edit the item, not this section`,
   which names no item (5). An apply drops every marked section, and any unmarked one of a listed
   item's profile, which the item's replaces; keeps everything else, comments, CRLF line endings
   and a BOM included, as it is and in its order; and appends the items' sections, marked, in the
   note's order. A file left with nothing is deleted, and none is created on a device with no
   profiles: chezmoi takes an empty output the way it takes an empty template, whether or not the
   file exists. An unmarked section cannot be told from a hand-made one, so a section the template
   wrote before it marked its sections stays once its item leaves the note: apply while the item is
   still listed, which marks the section, or delete it by hand. `~/.aws/credentials` is
   `private_credentials.tmpl`'s alone and rewritten whole on every apply: a key goes into an item,
   never into the file, where the next apply would drop it.

Until 2026-12-15 six files were age-encrypted here, to the chezmoi key:

| File | Since 2026-12-15 | Where |
|------|------------------|-------|
| `~/.aws/credentials` | `dot_aws/private_credentials.tmpl`: a profile for each `aws:` item, and nothing else | Windows |
| `~/.aws/config` | `dot_aws/modify_config`: the same profiles, `[default]` for the one named `default`, with each item's region and output, each section marked, merged with the profiles the AWS CLI writes (8) | Windows |
| `~/.azure/service_principal_entries.json` | `dot_azure/private_service_principal_entries.json.tmpl`: a login for each `azure-sp:` item, in the CLI's own layout | Windows |
| `~/.npmrc` | `private_dot_npmrc.tmpl`: a registry for each `npm:` item; one without a scope replaces npmjs | Linux |
| `~/.azure/azureProfile.json` | not managed: the Azure CLI rewrites it itself, so a new machine runs `az login` once (see `.docs/fresh-machine-setup.md`) | nowhere |
| `~/.npmrc.2` | not managed | nowhere |

On the devices whose notes list the items, the four templates render the bytes the encrypted files
held, but for the marker lines in `~/.aws/config` (8). The two files chezmoi no longer manages stay
on the machines that have them: `.chezmoiremove` names neither. chezmoi's `encryption` setting, the
chezmoi key and its recipients file went with the ciphertext: `.chezmoiremove` deletes
`~/.ssh/chezmoi` and `~/.age_recipients` from every machine, and a config rendered before keeps an
`encryption: age` that nothing uses until the next `chezmoi init`. The copies encrypted to the
chezmoi key left the public history when it restarted on 2026-12-16 (see "History Before
2026-12-16").

The backups still write age-encrypted archives (see "Age Keys"), but outside the repository: on the
machine and in the personal OneDrive. `make test ONLY=no-ciphertext` fails when a tracked path
carries chezmoi's `encrypted_` attribute or age's `.age` suffix, when a tracked file starts with
age's binary header or holds its armored form anywhere -- a template could hand that to chezmoi's
`decrypt` -- and when `.chezmoidata/age-keys.yaml` names a recipient that is not post-quantum. Each
check runs first against scratch repositories that break it, so one that stopped finding anything
fails instead of passing everything.

## Age Keys (One Per Purpose)

Every age key `chezmoi apply` puts on a machine has one job, and lives in 1Password's `Private`
vault as a Secure Note whose `private key` field holds the whole identity file `age-keygen -o`
writes. `.chezmoidata/age-keys.yaml` names each item and each key's public half. None decrypts
anything the apply deploys: the repository holds no ciphertext (see "No Ciphertext in the
Repository").

| Key | File | Item | Kind | Where |
|-----|------|------|------|-------|
| OmniRoute backups | `~/.ssh/omniroute-backup-key` | `omniroute-backup-pq.age` | post-quantum | WSL alone, where `omniroute-backup` runs |
| aisync | `~/.config/aisync/key.txt` | `aisync-pq.age` | post-quantum | Linux/WSL and Android: decrypts aifiles, which the aisync hook pulls (see "AI Rules Sync") |
| Home-secrets backups | `~/.ssh/secrets-backup-key` | `secrets-backup-pq.age` | post-quantum | WSL alone, where `secrets-backup` and `secrets-sync` run (see "Home-Secrets Backups" and "Home-Secrets Sync") |

None is the SSH key that signs commits. The backup keys moved to post-quantum ones on 2026-12-15,
each replacing a classic key. aisync's moved the same day, from the classic `aisync.age`, when
`aisync key rekey` re-encrypted aifiles to it: aisync `2.2.0` is the first release that reads a
post-quantum key, and `3.0.0` the first that refuses classic ones under `AGE_PQC_REQUIRED` (7),
which is why the aisync hook holds every device at `3.0.0` (see "AI Rules Sync", 9).
On 2026-12-17, once the backups written since were post-quantum, the archives written to the
classic backup keys were deleted, on the machines and in the personal OneDrive, and the three
classic items were archived in 1Password. They were deleted from it on 2026-12-21, when
`age-keys.yaml` stopped naming the backup keys' ones as `replaced`. Every device refuses classic
keys since (7).

The chezmoi key is retired. It decrypted the files the repository held encrypted -- as the SSH key
that signs commits until 2026-10-27, then the classic `chezmoi.age`, and from 2026-12-15
`chezmoi-pq.age` -- until the repository stopped holding them the same day, and no machine keeps the
key file (see "No Ciphertext in the Repository"). The classic `chezmoi.age` was archived in
1Password on 2026-12-17 and deleted from it on 2026-12-21; `chezmoi-pq.age` stays.

**Keep these:**

1. **The export script runs before every apply, and touches 1Password only when a key differs.**
   `run_before_linux-005-export-private-key.sh.tmpl` compares each file with the `# public key:`
   comment `age-keygen` writes into it -- no age binary needed -- and fetches the item when it is
   missing or holds another key; a key already in place gets a line saying so. Another key there is
   renamed to `<file>.old-<UTC time>` and kept, never overwritten: the backups written before a
   rotation are encrypted to the old backup key, which the restores try (6), and something may be
   encrypted to an aisync key (see "AI Rules Sync", 8). Android has no export script: its hook
   carries the aisync key, rendered from chezmoi's own 1Password session only on an apply that
   finds none, or another one. Windows holds no age key since the chezmoi key's retirement, and its
   export script went with it. As `run_once_` scripts the exports could not recover: the Windows one
   called `op read` without `--account my`, which fails with two accounts in the CLI, and reported
   that as success, because a native command's failure does not fail a PowerShell script; chezmoi
   recorded it as done, and every apply after that died at `.aws/config` with
   `age: error: reading ".../.ssh/chezmoi"`.
2. **A key is written only once it is the right one.** It is staged beside the target, checked
   for the line holding its secret half (`AGE-SECRET-KEY-PQ-1` for a post-quantum key,
   `AGE-SECRET-KEY-1` for a classic one) and the expected public key, and renamed over the
   target, so a failed or wrong read leaves the previous file as it was.
3. **A missing key only warns.** The apply needs none of them, and each is retried on the next
   apply, as after a failed sign-in.
4. **Nothing deletes `~/.ssh`.** The Linux script used to `rm -rf` it before writing the key; on
   WSL that directory also holds the SSH agent bridge's socket and the backup keys.
   `.chezmoiremove` deletes one file there, the retired chezmoi key.
5. **Every script takes both kinds of age key.** age `1.3.0` added post-quantum hybrid keys
   (ML-KEM-768 + X25519: `age1pq1` recipients of about 1,960 characters, `AGE-SECRET-KEY-PQ-1`
   identities). Since `1.4.0` (2026-12-01; Kali rolling, Termux and winget carry it),
   `age-keygen` makes them by default, and `age` warns on every use of a classic X25519 key,
   unless told to refuse it, as every device tells it (7). The export script, the aisync hook and
   `secrets-sync`'s MAC key read either kind, and every test that makes age keys runs once with
   each (`.github/ci/scripts/lib-age-keys.sh`): the post-quantum run under `AGE_PQC_REQUIRED=YES`,
   as every device runs, and the classic one under `ALLOW_INSECURE`, so that neither depends on the
   shell that started it. On CI that means age `1.4.0`, pinned in
   `validate.yaml`, because Ubuntu 24.04's `1.1.1` makes no post-quantum keys. A machine whose
   age predates `1.3.0` skips the post-quantum run, and CI fails it. The recipients in
   `age-keys.yaml` are post-quantum only: `make test ONLY=no-ciphertext` fails a classic one.
6. **The restores try every kept backup key.** `omniroute-restore` and `secrets-restore` pass
   `age -d` the key and each `<key>.old-*` beside it that holds an age secret key -- age gives up on
   an identity file it cannot read -- so an archive written before a rotation opens on a machine
   that kept the old key; on any other, the failure names the old item and where to save it.
   age refuses classic files, never classic identities, so a classic key kept that way keeps no
   post-quantum archive from opening, and the archive it wrote opens only on purpose, with
   `AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT` in front of the restore (7), which the failure says too.
   `secrets-sync` uses the current key alone, and republishes every snapshot when it changes (see
   "Home-Secrets Sync", 10).
7. **Every device refuses classic age keys.** age `1.4.0` refuses every key that is not
   post-quantum when `AGE_PQC_REQUIRED` is `YES`: it encrypts to no classic recipient (an X25519
   `age1` one, an SSH key) and decrypts no file encrypted to one. With the variable unset it does
   both and only warns. No one place reaches every program that runs age, so three set it:

   | Where | How |
   |-------|-----|
   | Every zsh on Linux, WSL and Android | `dot_zshenv.tmpl` exports `YES` unless the shell inherited a value, which stays |
   | The systemd user units that run age: `omniroute-backup`, `secrets-backup` and `secrets-sync` | `Environment=AGE_PQC_REQUIRED=YES`, since a unit reads no `~/.zshenv`; their setup scripts reload systemd when a unit changes |
   | Windows | `run_after_windows-007-require-post-quantum-age.ps1` sets the user's variable on every apply when it is not `YES`, compared case-sensitively -- age takes no other spelling, and fails every command on any other value -- and tells the running programs, as the PowerShell PATH script does |

   The `age` command reads the variable, and so does aisync from `3.0.0`, the floor the aisync hook
   holds every device at (see "AI Rules Sync", 9), wherever it encrypts, decrypts, makes or adds a
   key; neither `age-keygen` nor the age library does. To open a file written to a classic key on
   purpose, with that key, run
   `AGE_PQC_REQUIRED=ALLOW_ONLY_DECRYPT age -d -i <classic key> <file>` (on Windows, set
   `$env:AGE_PQC_REQUIRED = "ALLOW_ONLY_DECRYPT"` in that session first), which goes on refusing to
   encrypt to one.

**Rotating a key:** create the new item the same way (`age-keygen`, then `op item create` from a
JSON template on stdin, so the private key never reaches an argument list), and put its reference
and public key in `age-keys.yaml` -- for a backup key, the old item's reference as `replaced`, which
the restore names when no key opens an archive; drop it, and the old item, once no archive written
to the old key remains. The next apply on each machine replaces the key file by itself, keeping its
predecessor beside it.

aifiles' key moves with `aisync key rekey --new-key <file>`, run once, on one device whose clone is
clean and current, with `--dry-run` first. It re-encrypts everything in aifiles to the new key,
renames what is named from the key (bundles and conversations), lists the new recipient in aifiles'
`config.yaml`, pushes both branches, and switches that device's `key.txt`, keeping the old one as
`key.txt.old-<UTC time>`. Merge the `age-keys.yaml` change right after it: until a device's apply
has the new reference, the apply takes `key.txt` for another key, moves it aside and puts the old
one back. Until then, no device still on the old key should push or run `aisync sync`.

Moving a key to a post-quantum one needs four more things:

- **One kind of recipient per file.** age refuses to encrypt a file to a mix of post-quantum and
  classic recipients, so every recipient of a file moves at once.
- **age `1.3.0` or later on every machine that holds the key, before the move.** The backups, the
  restores and `secrets-sync` run the `age` on `PATH`.
- **aisync `2.2.0` or later on every device, for aifiles' key.** Earlier releases read no
  post-quantum key, so a device on one can pull nothing from a re-keyed aifiles; the aisync hook's
  floor brings every device past it, to `3.0.0` since 2026-12-21 (see "AI Rules Sync", 9).
- **The old key kept, for the backups already written to it** (1 and 6).

`make test ONLY=export-keys` covers the Linux script against a stubbed `op.exe`, with either kind of
key; `make test ONLY=omniroute-restore` and `make test ONLY=secrets-restore` cover 6, and
`make test ONLY=secrets-sync` the republishing. `make test ONLY=age-pqc-required` covers 7 on Linux
and Android and age's own behaviour under it, and finds the units from their `ExecStart` lines, so
a new unit that runs age without the line fails; `make test ONLY=age-pqc-required-windows` covers
Windows.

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
