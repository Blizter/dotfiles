#!/bin/zsh
#
# .zshenv - Zsh environment file, loaded always.
#
#Ensure path arrays do not contain duplicates.
# (emacs keybindings are a ZLE setting and live in .zshrc; setting them here
# runs for every non-interactive zsh too.)

typeset -gU path fpath
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
export XDG_CACHE_HOME=${XDG_CACHE_HOME:-$HOME/.cache}
export XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
export XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}

# Where this repo is checked out; used by the `restow` alias.
export DOTFILES_DIR="${DOTFILES_DIR:-$HOME/Projects/dotfiles}"

# Secrets: declared in $SECRETS_SPEC (committed, values-free), stored in the
# login keychain, read on demand by `with-secrets` / `secrets-env` / `sspec`.
export SECRETS_SPEC="${XDG_CONFIG_HOME}/secretspec/secretspec.toml"
# Legacy plaintext secret dir. Kept only so `migrate-secrets` can find and
# `load-secrets` can warn about leftovers; delete once it is empty.
export SECRETS_HOME="${HOME}/.local/secrets"
export HELPERS_HOME="${HOME}/.local/helpers"

# set main editor
export EDITOR="nvim"
export KUBE_EDITOR="nvim"
export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:${PATH}"
# gcloud, for non-interactive shells too. Interactive shells additionally source
# the SDK's own path/completion scripts (see .zshrc.d/completions.zsh).
for _gcloud_bin in \
  "${GCLOUD_SDK_HOME:+$GCLOUD_SDK_HOME/bin}" \
  /opt/homebrew/share/google-cloud-sdk/bin \
  /opt/homebrew/Caskroom/gcloud-cli/latest/google-cloud-sdk/bin \
  "$HOME/google-cloud-sdk/bin"
do
  [ -n "$_gcloud_bin" ] && [ -d "$_gcloud_bin" ] && export PATH="${_gcloud_bin}:${PATH}" && break
done
unset _gcloud_bin
export PATH="/usr/bin:/usr/local/bin:/bin:${PATH}"

# GNU coreutils ahead of the BSD ones, when installed (`brew install coreutils`).
# Must come after /usr/bin above to actually win.
[ -d /opt/homebrew/opt/coreutils/libexec/gnubin ] && \
  export PATH="/opt/homebrew/opt/coreutils/libexec/gnubin:${PATH}"

# `code` on the PATH: the directory holding the binary, not the binary itself.
vscode_bin="/Applications/Visual Studio Code.app/Contents/Resources/app/bin"
[ -d "$vscode_bin" ] && export PATH="${PATH}:${vscode_bin}"
unset vscode_bin

# libpq (psql etc.), keg-only in Homebrew.
[ -d /opt/homebrew/opt/libpq@17/bin ] && export PATH="/opt/homebrew/opt/libpq@17/bin:${PATH}"
export KUBECONFIG="${HOME}/.kube/config:${HOME}/.config/lab/kubeconfig"
export TALOSCONFIG="${HOME}/.config/lab/talosconfig"

[ -d "${HOME}/.local/bin" ] && PATH="${HOME}/.local/bin:${PATH}"

# Set ZDOTDIR if you want to re-home Zsh.
export FZF_BASE="${XDG_DATA_HOME:-${HOME}/.local/share}/fzf/bin"

[ -d "${HOME}/.krew/" ] && export PATH="${KREW_ROOT:-$HOME/.krew}/bin:${PATH}"
[ -f "/opt/homebrew/bin/go" ] && GOPATH="${HOME}/go" && \
                                GOBIN="${GOPATH}/bin" && \
                                PATH="${GOBIN}:${PATH}"

export NVM_DIR="$([ -z "${XDG_CONFIG_HOME-}" ] && printf %s "${HOME}/.nvm" || printf %s "${XDG_CONFIG_HOME}/nvm")"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh" # This loads nvm

# Per-machine overrides (work laptop vs. personal): not in this repo, so each
# machine keeps its own. Use it for anything machine-specific - DOTFILES_DIR if
# the checkout lives elsewhere, GCLOUD_SDK_HOME, AWS_SSO_SESSION, extra PATH.
[ -r "${ZDOTDIR:-$HOME}/.zshenv.local" ] && . "${ZDOTDIR:-$HOME}/.zshenv.local"
