# Completions for CLI tools. Every entry guarded by $+commands, so nothing fires when a tool is
# absent — clean in the base env, lights up wherever the tool exists (e.g. inside a nix-shell).
#
# ez-compinit queues every `compdef` until it runs compinit at the first prompt, so registering
# here (before compinit) is fine. bashcompinit only has to precede the first `complete -C`.
autoload -Uz bashcompinit && bashcompinit

# terraform or tofu, whichever this machine has. `tf` is aliased to it (see aliases.zsh).
for _c in terraform tofu; do
  (( $+commands[$_c] )) && complete -o nospace -C "$commands[$_c]" $_c tf
done

(( $+commands[aws_completer] )) && complete -C "$commands[aws_completer]" aws
(( $+commands[gocomplete] )) && complete -o nospace -C "$commands[gocomplete]" go

(( $+commands[fzf] )) && eval "$(fzf --zsh)"
(( $+commands[zoxide] )) && eval "$(zoxide init --cmd cd zsh)"

for _c in uv uvx; do
  (( $+commands[$_c] )) && eval "$($_c --generate-shell-completion zsh)"
done

# secretspec ships _secretspec in brew's site-functions; only pay for generating
# it when some other install method (nix, cargo) left it out of fpath.
(( $+commands[secretspec] )) && {
  [[ -n ${^fpath}/_secretspec(#qN) ]] || source <(secretspec completions zsh)
  compdef sspec=secretspec   # wrapper in .zfunctions/sspec
}

for _c in flux plumber yq; do
  (( $+commands[$_c] )) && eval "$($_c completion zsh)"
done

for _c in grype kind kubectl kustomize; do
  (( $+commands[$_c] )) && source <($_c completion zsh)
done
unset _c

# complete the `k` alias like kubectl (alias in aliases.zsh).
(( $+commands[kubectl] )) && compdef k=kubectl

# gcloud ships completion + PATH as sourceable scripts. The SDK location differs
# per machine (Homebrew cask vs. Google's own installer), so try each in turn and
# stop at the first one that exists. Set GCLOUD_SDK_HOME in ~/.zshenv.local to
# point somewhere else.
for _gcloud_sdk in \
  "$GCLOUD_SDK_HOME" \
  /opt/homebrew/Caskroom/gcloud-cli/latest/google-cloud-sdk \
  /opt/homebrew/share/google-cloud-sdk \
  "$HOME/google-cloud-sdk" \
  /usr/local/Caskroom/gcloud-cli/latest/google-cloud-sdk
do
  [[ -n $_gcloud_sdk && -d $_gcloud_sdk ]] || continue
  [[ -r $_gcloud_sdk/path.zsh.inc ]] && source "$_gcloud_sdk/path.zsh.inc"
  [[ -r $_gcloud_sdk/completion.zsh.inc ]] && source "$_gcloud_sdk/completion.zsh.inc"
  break
done
unset _gcloud_sdk

# asdf ships no completion in a standard fpath dir, so generate it - but only
# when missing or older than the asdf binary, instead of on every startup.
(( $+commands[asdf] )) && {
  _asdf_comp="${ASDF_DATA_DIR:-$HOME/.asdf}/completions/_asdf"
  if [[ ! -f $_asdf_comp || $commands[asdf] -nt $_asdf_comp ]]; then
    mkdir -p "${_asdf_comp:h}"
    asdf completion zsh > "$_asdf_comp"
  fi
  unset _asdf_comp
}
