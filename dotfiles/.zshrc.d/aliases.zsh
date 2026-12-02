
# aws-sso, aws2env and brew-unlink are autoloaded functions in .zfunctions/.

alias k=kubectl
alias kcx=kubectx
alias kns=kubens
# tf -> tofu if present, else terraform (whichever this env provides).
(( $+commands[tofu] )) && alias tf=tofu || alias tf=terraform

alias ls='ls --color'
alias ll='ls -lha --color'
alias mkd="mkdir -pv"

alias reload="exec zsh"
# $DOTFILES_DIR is set in .zshenv; relinks the package after adding a file.
alias restow='stow --restow --dir "$DOTFILES_DIR" --target "$HOME" dotfiles'

alias vim="nvim"
alias watch="watch -n 1 "
alias zbench='for i in {1..10}; do /usr/bin/time zsh -lic exit; done'
alias with-secrets='with-secrets '