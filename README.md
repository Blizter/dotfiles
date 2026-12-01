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
- `dotfiles/.config/secretspec/secretspec.toml` — secret *declarations* (no values; see
  [docs/secrets.md](docs/secrets.md))
- `docs/secrets.md` — how secrets management works end to end
- `dotfiles/.config/opencode/` — OpenCode global config (see [OpenCode](#opencode))
- `catppuccin-mocha.itermcolors` — iTerm2 color scheme
- `~/.zshenv.local`, `~/.zshrc.local` — per-machine overrides, not in this repo (see
  [Per-machine differences](#per-machine-differences))

## Secrets

Managed with [SecretSpec](https://secretspec.dev): declarations are committed, values live in
the macOS login keychain and Bitwarden Secrets Manager, and nothing is exported into every
shell. **See [docs/secrets.md](docs/secrets.md)** for the full picture.

```sh
with-secrets -s terraform tofu plan   # run one command with one scope's secrets
secrets-env                           # load into this shell, on purpose
sspec set FORGEJO_API_TOKEN           # store a value
sspec check                           # declared vs. stored; no values printed
```

- `dotfiles/.config/secretspec/secretspec.toml` — the manifest. Declarations only, no values,
  so it is committed and shared by both machines.
- `~/.config/secretspec/config.toml` — per-machine, uncommitted. Holds the Bitwarden provider
  aliases, which carry project UUIDs and so stay out of this public repo. It is also the seam
  that lets this Mac resolve through Bitwarden while the work laptop uses its keychain.
- `add_secret` / `get_secret` / `rm_secret` remain thin `security(1)` wrappers for keychain
  items that are not SecretSpec's.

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

Secrets do not sync through this repo, by design: the manifest travels, the values stay in
each machine's own keychain or come from Bitwarden — which is set up on the personal laptop
only. After pulling on the other machine, `sspec check` lists what still needs a `sspec set`.
See [docs/secrets.md](docs/secrets.md).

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

- Secrets: declared in `$SECRETS_SPEC`, stored in the keychain and Bitwarden — see
  [docs/secrets.md](docs/secrets.md).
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
