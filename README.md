# Dotfiles for macOS

Zsh setup managed with [antidote](https://getantidote.github.io/) (plugins) and [GNU stow](https://www.gnu.org/software/stow/) (symlinking).

## Install

1. Install iTerm2
2. Clone this repo
3. Run `install.sh`

`install.sh` is idempotent and re-runnable. It installs the Homebrew formulae and casks this
setup uses, grouped by purpose so you can comment out a group, then clones tpm (the only
thing with no Homebrew package), then stows the `dotfiles` package into `$HOME`. It derives
the repo location from its own path, so the checkout can live anywhere.

Everything that has a Homebrew package comes from Homebrew, with three deliberate exceptions:

- **Python** — managed by `uv` (`uv python install`), not Homebrew. uv's interpreters live in
  `~/.local/share/uv/python` and are reached through `~/.local/bin`.
- **Terraform / OpenTofu** — provided by a per-project `nix-shell`. The `tf` alias and the
  completions resolve to whichever of the two that shell provides, so nothing here pins a
  version.
- **incus** — also from a `nix-shell`, so the client is only on `PATH` inside one. The prompt
  segment below reads incus's config file rather than the binary, so it still works outside.
- **nvm** — upstream does not support installing nvm through Homebrew. `node` comes from the
  `node` formula; `.zshenv` still sources nvm from `$NVM_DIR` if you install it yourself.

## Layout

- `dotfiles/.zshenv` — env vars, PATH, XDG dirs, editor, DOCKER_HOST, nvm init
- `dotfiles/.zshrc` — interactive shell setup (sources `.zfunctions`, `.zshrc.d`, plugins)
- `dotfiles/.zsh_plugins.txt` — antidote plugin list (p10k, fzf-tab, syntax highlighting, autosuggestions, OMZ plugins for aws/git/kubectl/terraform/direnv/etc.)
- `dotfiles/.zfunctions/` — autoloaded helper functions (`source-zshrcd`, `source-helpers`, `load-secrets`, `is-macos`, `manual-autocompletion`)
- `dotfiles/.zshrc.d/` — sourced on every shell: `aliases.zsh`, `completions.zsh`, `history.zsh`
- `dotfiles/.p10k.zsh` — Powerlevel10k prompt config
- `dotfiles/.tmux.conf` — tmux config (uses tpm)
- `dotfiles/.config/nvim` — Neovim config
- `dotfiles/.config/secretspec/secretspec.toml` — secret *declarations* (no values; see [Secrets](#secrets))
- `dotfiles/.config/opencode/` — OpenCode global config (see [OpenCode](#opencode))
- `catppuccin-mocha.itermcolors` — iTerm2 color scheme
- `~/.zshenv.local`, `~/.zshrc.local` — per-machine overrides, not in this repo (see
  [Per-machine differences](#per-machine-differences))

## Secrets

Managed with [SecretSpec](https://secretspec.dev). `brew install secretspec`.

### How it works

Three things that used to be one thing are now separate:

1. **Declaration** — *which* secrets exist, what each is for, which ones a given tool needs.
   This lives in `dotfiles/.config/secretspec/secretspec.toml`, stowed to `$SECRETS_SPEC`
   (`~/.config/secretspec/secretspec.toml`). It contains **no values**, so it is committed
   to this repo like any other config.
2. **Storage** — the values themselves, in the **macOS login keychain**, encrypted at rest
   and guarded by the OS. Nothing on disk in this repo, no dotfile, no `.env`.
3. **Delivery** — values are fetched *per command*, at the moment they are needed, and
   handed only to the process that needs them.

That third point is the real change. Previously every secret was exported into every shell,
which meant every editor, every language server, every `npm install` and every AI agent
launched from that terminal inherited every production token — and a stray `env` or crash
dump could print them. Now a plain shell holds none of them:

```console
$ echo $PROXMOX_VE_API_TOKEN      # nothing: not in the environment

$ with-secrets -s terraform tofu plan     # tofu gets exactly the terraform scope
```

A **scope** is a named subset of the manifest, so a tool is handed only its own credentials.
`with-secrets -s <scope>` also *strips* every other declared secret from the child process,
even one the parent shell happens to have exported. The defined scopes are `terraform`,
`sops`, `bws` and `aws`; they are at the bottom of the manifest.

Keychain entries are addressed as `secretspec/shared/{profile}/{key}` — deliberately without
a project segment, so a project repo's own `secretspec.toml` can declare the same names with
`providers = ["keyring"]` and resolve these same entries instead of storing a second copy.

### Where the values live

`keyring` — the macOS login keychain — is the default for everything today, and is defined in
the committed manifest. Bitwarden Secrets Manager is the intended source of truth: producer
systems write tokens straight into BWS, so a rotation propagates to both Macs on its own
instead of being re-entered per machine.

There are three BWS projects and they are not interchangeable:

| Project | Alias | Role |
| --- | --- | --- |
| `homelab` | `bws_homelab` | personal infrastructure; the only project written to from here |
| `MSL` | `bws_msl` | work secrets — the entries whose keychain items are named `msl-*` |
| `homelab-k8s` | *(none)* | cluster-generated, migrating to OpenBao, read-only |

Both are reached from the personal laptop; the MSL *project* holds work secrets, but the
*work laptop* does not use BWS at all.

`homelab-k8s` is deliberately given no alias. Those secrets are consumed by workloads in the
cluster rather than a shell, and `secretspec set` writes to the first provider in a chain — so
the reliable way not to update it by hand is to leave it unwired.

**BWS is set up on the personal laptop only.** The work laptop resolves everything from its
own keychain. Both machines share this manifest, so it follows that **no Bitwarden alias may
be named in the committed manifest** — a `providers = ["bws_homelab"]` here would fail on the
work laptop, which has no such alias. The `# project:` comments next to each secret record
which BWS project *owns* it; they are ownership, not routing.

**The Bitwarden aliases are defined in `~/.config/secretspec/config.toml`, not in this repo.**
That file is per-machine and uncommitted, which is what lets the two laptops use different
backends. It also keeps the project UUIDs out of a public repo: a UUID is an identifier rather
than a credential — useless without a machine-account token — but it is an exact handle on
infrastructure, and one of the projects belongs to an employer.

To route this machine through BWS without touching the manifest, point a neutral alias at it
in `~/.config/secretspec/config.toml` and select that alias with `--provider`, or bind the
manifest's default to a neutral name that each machine defines for itself. The piece worth
knowing before you build on it: `refs` keyed to the `keyring` leaf **still apply** when the
keychain is reached through a cached wrapper alias, so adopting the kebab-case entries keeps
working underneath a Bitwarden-first route. Verified against a throwaway manifest.

Each alias is a cached route — BWS authoritative, keychain as a 1-hour cache (`keyring_cache`,
its own prefix because a cache must address a different store than the provider it caches) —
so a prompt or a terraform run never waits on the network. `sspec cache clear [NAME]` forces a
refresh inside that window. A cached alias must be the only entry in a `providers` list.

Enabling it needs the `bws` CLI, which is **not in Homebrew** — install it from Bitwarden —
then store the machine-account token:

```sh
sspec config provider login bws_homelab_remote
```

Two things that are easy to get wrong here. Use **`sspec`, not bare `secretspec`**: `config`
subcommands run "in a project" and find the manifest by walking up from the working
directory, so outside a project repo they fail with *No secretspec.toml found* — `sspec`
passes `--file`. And it is the **leaf** alias that owns the credential, not the cached
wrapper.

Never add the token to the keychain by hand; `login` writes it to the exact location
resolution reads back from. A token belongs to a *machine account*, not a project — so if one
machine account reaches both projects, store it once and point both aliases at the same
keychain item. Each alias is pinned to its own item here (`bws-homelab-access-token`,
`bws-msl-access-token`) so that separate accounts work, which is required if work and
personal are different Bitwarden organizations.

The Password Manager provider (`bw://`) is deliberately unused. Producers write to Secrets
Manager, and on secretspec 0.21 the `bw` provider requires `BW_SESSION` exported into the
shell — exactly the exposure this setup exists to remove. (The credential that keeps the
session in the keychain arrived in 0.22.)

`BWS_ACCESS_TOKEN` is pinned to `providers = ["keyring"]`: it unlocks Secrets Manager, so it
can never resolve *from* Secrets Manager. Once `bitwarden_sm` is live it stops being an
application secret at all — it becomes a provider credential that secretspec passes only to
its own `bws` subprocess, and the declaration can be deleted.

### Adopted keychain entries

Five secrets predate this setup and already existed in the keychain under kebab-case names
(`proxmox-api-token`, `msl-internal-forgejo-token`, `msl-tailscale-api-key`,
`digitalocean-api-key`, `age-public-key`). Rather than keep a second copy under the
convention name, the manifest points at them with `refs = { keyring = { item = "..." } }`,
where `item` is the keychain service. Reads *and writes* target the original entry in place,
so `sspec set` updates the same item that `get_secret proxmox-api-token` reads — one value,
not two that drift apart on rotation.

The coordinates are scoped to the `keyring` alias rather than written as a bare `ref`, which
would apply to *every* provider: once `bitwarden_sm` is enabled, a bare ref would send it
looking for a BWS secret literally named `proxmox-api-token` instead of the flat key
`PROXMOX_VE_API_TOKEN`. Verified both halves of that behaviour against throwaway manifests.

macOS ties a keychain item to whatever created it, so the first secretspec read of each
adopted entry pops a permission dialog. Choose **Always Allow**.

### Day to day

| Command | What it does |
| --- | --- |
| `sspec set FORGEJO_API_TOKEN` | store a value (hidden prompt, straight to the keychain) |
| `sspec check` | what is declared vs. what is stored; no values printed |
| `sspec check --explain` | how each secret resolved |
| `sspec delete TAILSCALE_API_KEY` | forget a stored value |
| `with-secrets -s terraform tofu plan` | run one command with one scope's secrets in its env |
| `secrets-env -s sops` | load into *this* shell deliberately (prints names only) |
| `migrate-secrets` | one-shot import of the old plaintext files into the keychain |

`with-secrets` is the one to reach for. `secrets-env` is the escape hatch for when a tool has
to be driven across several commands and really does need the values in the shell; it prints
the names it loaded and nothing else.

**Adding a secret:** declare it in the manifest (`sspec add NAME -d "what it is"`, or edit
the file directly and add it to a scope), then `sspec set NAME`. Commit the manifest change —
that is the whole point: the declaration travels, the value never does.

**Rotating one:** `sspec set NAME` overwrites in place. No file to edit, nothing to grep for
afterwards.

To restore the old behaviour of every shell holding every token, set `SECRETS_AUTOLOAD=1`
before `.zshrc` runs; `SECRETS_SCOPE` / `SECRETS_PROFILE` narrow what it loads. It costs a
keychain read per shell and gives up the isolation above.

### Things that will bite you otherwise

- **Agents must say why.** `require_reason = "agents"` in the manifest means a session
  SecretSpec detects as an AI coding agent has to pass `--reason "..."` (`-r` on
  `with-secrets` / `secrets-env`) to touch a secret. Interactive use is unaffected. Access
  is logged, values never, to `~/.local/state/secretspec/audit.log`.
- **Keychain prompts after an upgrade.** macOS ties a keychain item to the signing identity
  of the program that made it, and Homebrew builds are re-signed each release. The first
  read after `brew upgrade secretspec` prompts for the login password — choose **Always
  Allow**, not Allow, or it returns every run.

`add_secret` / `get_secret` / `rm_secret` remain as thin `security(1)` wrappers for keychain
items that are not SecretSpec's (the Nix Store volume password, for instance).

### Migrating off `~/.local/secrets`

```sh
migrate-secrets      # sources the legacy files in a subshell, imports declared names
sspec check          # confirm every required secret resolves
rm -P ~/.local/secrets/*   # -P overwrites before unlinking
```

`migrate-secrets` prints names and status, never values, and skips anything already stored,
so it is safe to rerun. `load-secrets` nags on every shell start until the plaintext files
are gone.

## Per-machine differences

Both Macs (personal and work) share the `macos` branch, so anything that differs between
them belongs in a local override file rather than in a commit:

- `~/.zshenv.local` — environment: `DOTFILES_DIR` if the checkout lives elsewhere,
  `GCLOUD_SDK_HOME`, `AWS_SSO_SESSION`, extra `PATH` entries
- `~/.zshrc.local` — interactive: aliases, keybindings, anything prompt-related

Both are sourced last, are outside this repo, and are never committed, so the two machines
can diverge without a merge conflict.

Things already written to tolerate drift:

- **gcloud** — the SDK lives in different places depending on whether it came from the
  Homebrew cask or Google's own installer. `.zshenv` and `completions.zsh` try the known
  locations in order and stop at the first hit; `GCLOUD_SDK_HOME` overrides the search.
- **Repo location** — `DOTFILES_DIR` defaults to `~/Projects/dotfiles` but is overridable,
  and `install.sh` works it out from its own path.
- **Every tool integration** is guarded by `$+commands[...]` or a directory test, so a tool
  that is absent on one machine simply contributes nothing there.
- **ansible** is in `install.sh` because the work team's install scripts need it.

Secrets do not sync, by design: the manifest travels with the repo, the values stay in each
machine's own keychain. After pulling on the other machine, `sspec check` lists what still
needs a `sspec set`.

## OpenCode

Two files are stowed into `~/.config/opencode/`, individually rather than as a folded
directory, because [herdr](https://github.com/dmno-dev/herdr) owns other files there and
rewrites them on update — a folded directory symlink would have herdr writing into this repo.

- `opencode.json` — model, LSP, the `advisor` subagent, MCP servers
- `AGENTS.md` — global agent instructions. `~/.claude/CLAUDE.md` symlinks to it, so Claude
  Code and OpenCode read one file.

Deliberately **not** stowed: `cli.json` and `tui.jsonc` (herdr edits them), `service.json`
(contains a service password), and `package.json` / `bun.lock` / `node_modules`.

Config reloads on save; no restart needed. `/reload` forces a full reload.

Mapped across from `~/.claude/settings.json`:

| Claude Code | Here |
| --- | --- |
| `model: fable` | `model: claude-agent/claude-fable-5-2` |
| `advisorModel: opus` + `xhigh` | the `advisor` subagent, `claude-agent/opus#xhigh`, denied edit |
| `gopls-lsp` plugin | `"lsp": true` |
| `context7`, `resend` plugins | `mcp.servers` entries, OAuth |
| `theme: dark` | lives in `cli.json` (not config), already `catppuccin` |
| `hooks` → `~/.config/iterm2/cc-status` | not ported; needs an OpenCode plugin |
| `autoMode.environment` | Claude-Code-only; stays in `settings.json` |

Two things that are easy to get wrong:

- The root `model` key **drops a `#variant`** — only agent and command model references keep
  one. That is why `claude-fable-5-2` is unqualified here while `advisor` pins `#xhigh`.
- LSP is off unless configured, and there is no per-server opt-in: `"lsp": true` enables every
  built-in server. They start lazily, only when a matching file appears and the toolchain is
  present, so gopls is what this actually buys on this machine. Disable individual servers with
  `{"<name>": {"disabled": true}}`.

Both MCP servers use OAuth and need a one-time sign-in: `/mcps`, select the server, sign in.
Skills are not listed in config: `~/.agents/skills` is discovered automatically, as is
`AGENTS.md`.

## Notes

- Secrets: declared in `$SECRETS_SPEC`, stored in the login keychain — see [Secrets](#secrets).
- Local helper scripts: drop in `$HELPERS_HOME` (`~/.local/helpers`), auto-sourced by `source-helpers`.
- `restow` alias re-runs stow to relink after edits.
- Prompt: `.p10k.zsh` carries one hand-added segment, `incus`, showing which incus server the
  client points at — `remote`, or `remote/project` when the project isn't `default`. It parses
  `${INCUS_CONF:-~/.config/incus}/config.yml` with zsh builtins, so it forks nothing and keeps
  working outside the nix-shell that provides the binary. `INCUS_REMOTE` overrides it, and
  `POWERLEVEL9K_INCUS_HIDDEN_REMOTES` (default `local`) keeps it quiet when you're on the local
  socket — set it to `()` to always show. It renders as a Nerd Font isometric cube (U+F1B2) in
  the incus logo's own orange (`#dd4814` → xterm 166). **`p10k configure` rewrites `.p10k.zsh`
  from scratch and will drop both the segment and its entry in
  `POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS`;** the block is marked `HAND-ADDED SEGMENT` so you can
  find and restore it.
- Nix broken after a macOS upgrade: `sudo ./repair-nix.sh` (restores the `/nix` mount and daemons; delegates to `nix-installer repair` on Determinate Nix).
