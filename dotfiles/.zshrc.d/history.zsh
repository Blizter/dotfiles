HISTSIZE=120000
HISTFILE=~/.zsh_history
SAVEHIST=100000

# Timestamps in the history file. zsh has no HISTTIMEFORMAT (that is bash);
# extended_history is what records the time, and `fc -li` / `history -i` show it.
setopt extended_history

setopt appendhistory
setopt sharehistory
setopt hist_ignore_space
setopt hist_ignore_all_dups   # implies hist_ignore_dups
setopt hist_save_no_dups
setopt hist_find_no_dups
setopt hist_expire_dups_first # drop duplicates first when SAVEHIST is reached
setopt hist_reduce_blanks
