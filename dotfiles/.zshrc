#!/bin/zsh
#
# .zshrc - Zsh file loaded on interactive shell sessions.
#
# Enable Powerlevel10k instant prompt. Should stay close to the top of .zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# To customize prompt, run `p10k configure` or edit .p10k.zsh.
[[ ! -f ${ZDOTDIR:-$HOME}/.p10k.zsh ]] || source ${ZDOTDIR:-$HOME}/.p10k.zsh

eval "$(/opt/homebrew/bin/brew shellenv)"

# macOS runs path_helper from /etc/zprofile AFTER .zshenv in a login shell, which
# re-orders PATH and puts /usr/bin ahead of everything we set there. Re-assert the
# entries whose priority matters here, where nothing comes after us.
# ($path is typeset -U, so prepending also removes the later duplicate.)
for _dir in \
  /opt/homebrew/opt/coreutils/libexec/gnubin \
  "${ASDF_DATA_DIR:-$HOME/.asdf}/shims" \
  "$HOME/.local/bin"
do
  [[ -d $_dir ]] && path=("$_dir" $path)
done
unset _dir

# Emacs keybindings (a ZLE setting, so interactive shells only).
bindkey -e

# The Nix daemon profile is sourced from .zshrc.d/nix.zsh; see repair-nix.sh.

# Lazy-load (autoload) Zsh function files from a directory.
ZFUNCDIR=$HOME/.zfunctions
fpath=($ZFUNCDIR $fpath)
autoload -Uz $ZFUNCDIR/*(.:t)

# Set any zstyles you might use for configuration.
[  -f ${ZDOTDIR:-$HOME}/.zstyles ] && source ${ZDOTDIR:-$HOME}/.zstyles

# Create an amazing Zsh config using antidote plugins.
# Homebrew's antidote (see install.sh), with the git clone as a fallback for a
# machine without brew.
if [[ -r /opt/homebrew/opt/antidote/share/antidote/antidote.zsh ]]; then
  source /opt/homebrew/opt/antidote/share/antidote/antidote.zsh
else
  [[ -d ${ZDOTDIR:-$HOME}/.antidote ]] || \
    git clone --depth 1 https://github.com/mattmc3/antidote ${ZDOTDIR:-$HOME}/.antidote
  source ${ZDOTDIR:-$HOME}/.antidote/antidote.zsh
fi
# TYPESET_SILENT while plugins load: OMZ's lib/git.zsh leaves a global `_style` behind, and
# the kubectx plugin's top-level `local _style` then prints "_style=no", which p10k's instant
# prompt flags as console output.
setopt typeset_silent
antidote load
unsetopt typeset_silent; unset _style

load-secrets
source-zshrcd
manual-autocompletion
source-helpers

fpath=(${ASDF_DATA_DIR:-$HOME/.asdf}/completions $fpath)

# (uv comes from Homebrew now, so its ~/.local/bin/env PATH shim is gone.
# ~/.local/bin is still on the PATH from .zshenv, for uv's managed pythons.)

# Per-machine interactive overrides, kept out of this repo. Last word on
# aliases, keybindings and anything else that differs between machines.
if [[ -r ${ZDOTDIR:-$HOME}/.zshrc.local ]]; then source ${ZDOTDIR:-$HOME}/.zshrc.local; fi
