# Nix: the multi-user installer only edited /etc/bashrc on this machine, not /etc/zshrc,
# so load the daemon profile here for interactive zsh.
# (nix-shell tool aliases/completions live in each project's shell.nix, not here.)
if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
  . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
fi

# Leave a `nix develop` shell when cd takes you out of the repo (worktree) it started in, and
# land in the directory you were heading to. A shell kept from a removed worktree keeps that
# worktree's tools. The flake's shellHook re-execs this zsh with IN_NIX_ZSH=1, so the hook below
# runs inside the dev shell; the wrapper passes the landing spot back through NIX_LEAVE_FILE.
nix() {
  [[ $1 == develop ]] || { command nix "$@"; return }
  local f=$(mktemp) ret
  NIX_LEAVE_FILE=$f command nix "$@"
  ret=$?
  [[ -s $f ]] && cd -- "$(<$f)"
  command rm -f -- $f
  return $ret
}

if [[ -n $IN_NIX_ZSH && -n $NIX_LEAVE_FILE ]]; then
  typeset -g _nix_root=${$(git rev-parse --show-toplevel 2>/dev/null):-$PWD}
  _nix_leave() {
    [[ $PWD == $_nix_root || $PWD == $_nix_root/* ]] && return
    print -r -- $PWD > $NIX_LEAVE_FILE
    exit
  }
  autoload -Uz add-zsh-hook
  add-zsh-hook chpwd _nix_leave
fi
