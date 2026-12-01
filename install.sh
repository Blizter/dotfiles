#! /bin/zsh
#
# Bootstrap this machine: Homebrew packages, the few tools that are not in
# Homebrew, then stow the dotfiles package into $HOME.
#
# Safe to re-run: every step is idempotent.
set -euo pipefail

# Repo root is wherever this script lives, so the checkout can move.
DOTFILES_DIR=${0:A:h}

if ! command -v brew >/dev/null 2>&1; then
  print -u2 "Homebrew is required: https://brew.sh"
  exit 1
fi

print "==> Homebrew packages"
brew update

# Shell, editor, core CLI
# coreutils puts GNU ls/date/cp ahead of the BSD ones (see the gnubin PATH entry
# in .zshenv); the `ls --color` aliases assume them.
brew install \
  zsh antidote stow make curl wget git gh tmux parallel \
  fzf zoxide neovim tree watch yq coreutils

# Languages and version management
# Python is deliberately absent: uv manages interpreters (`uv python install`).
# Terraform/OpenTofu are deliberately absent: they come from a per-project
# nix-shell, and the `tf` alias picks up whichever one the shell provides.
brew install \
  go golangci-lint gopls node asdf direnv prek uv

# Containers and Kubernetes
brew install \
  podman qemu kubernetes-cli kubelogin kubeseal kind helm@3 talosctl \
  kubectx kustomize docker-compose

# Infrastructure as code
# ansible is needed for the work team's install scripts.
brew install \
  ansible tflint checkov

# Secrets and supply chain
brew install \
  age secretspec betterleaks grype syft hadolint sshpass

# Cloud CLIs and databases
# libpq@17 is pinned to the major version the servers run, and is keg-only, so
# .zshenv puts its bin on the PATH explicitly (psql, pg_dump, pg_isready).
brew install awscli libpq@17

# Agents and terminal tooling
brew install \
  opencode herdr rtk

# Networking and media
brew install \
  ipcalc tailscale mpv

brew install --cask \
  font-caskaydia-mono-nerd-font claude-code zed freelens gcloud-cli \
  alt-tab betterdisplay caffeine hiddenbar maccy wireshark-chmodbpf

# Already have VS Code installed by hand? Let Homebrew take it over instead of
# reinstalling, with the app closed:
#   brew install --cask --adopt visual-studio-code
brew list --cask visual-studio-code >/dev/null 2>&1 || \
  print "note: VS Code is not managed by Homebrew; see the comment above this line"

brew upgrade

print "==> Tools installed outside Homebrew"
mkdir -p "${HOME}/.local/bin"

# tpm has no Homebrew formula.
if [ ! -d "${HOME}/.tmux/plugins/tpm" ]; then
  git clone https://github.com/tmux-plugins/tpm "${HOME}/.tmux/plugins/tpm"
fi

# nvm is intentionally NOT installed from Homebrew: upstream does not support
# that, and node here comes from the `node` formula. If you want nvm, use its
# own installer; .zshenv sources it from $NVM_DIR when present.

print "==> Stowing dotfiles into ${HOME}"
# Keep real directories where a third party writes alongside our files, so stow
# links individual files instead of folding the whole directory into the repo.
mkdir -p "${HOME}/.config/secretspec" "${HOME}/.config/opencode"
stow --restow --dir "${DOTFILES_DIR}" --target "${HOME}" dotfiles

print "Done. Start a new shell, or run: exec zsh"
