# ~/.bash_aliases — the bash version of ~/.aliasrc, sourced by ~/.bashrc

# ex - archive extractor
# usage: ex <file>
ex ()
{
  if [ -f "$1" ] ; then
    case "$1" in
      *.tar.bz2)   tar xjvf "$1"     ;;
      *.tar.gz)    tar xzvf "$1"     ;;
      *.tar.xz)    tar xJvf "$1"     ;;
      *.bz2)       bunzip2 "$1"      ;;
      *.rar)       unrar x "$1"      ;;
      *.gz)        gunzip "$1"       ;;
      *.tar)       tar xf "$1"       ;;
      *.tbz2)      tar xjf "$1"      ;;
      *.tgz)       tar xzf "$1"      ;;
      *.zip)       unzip "$1"        ;;
      *.Z)         uncompress "$1"   ;;
      *.7z)        7z x "$1"         ;;
      *)           echo "'$1' cannot be extracted via ex()" ;;
    esac
  else
    echo "'$1' is not a valid file"
  fi
}

export EDITOR=vi

# ALIAS
# Modern replacements for core commands. Each alias is only defined when the
# tool is installed, so cat/ls/grep/find keep working on a fresh system.
# Debian/Ubuntu ship bat and fd as batcat and fdfind.
_has() { command -v "$1" &>/dev/null; }

if ! _has bat && _has batcat; then alias bat='batcat'; fi
if ! _has fd  && _has fdfind; then alias fd='fdfind'; fi

if _has bat || _has batcat; then
    alias cat='bat -pp'
    alias less='bat --paging=always'
fi
if _has lsd; then
    alias l='lsd -l --color=auto'
    alias ll='lsd -la --color=auto'
    alias ls='lsd --color=auto'
else
    alias l='ls -lh --color=auto'
    alias ll='ls -lah --color=auto'
    alias ls='ls --color=auto'
fi
if _has rg; then alias grep='rg'; fi
if _has fd || _has fdfind; then alias find='fd -uuu'; fi
alias fp='fzf --preview "bat --style=numbers --color=always --line-range :500 {}"'
alias bashrc='$EDITOR ~/.bashrc'
alias starshiprc='$EDITOR ~/.config/starship.toml'
alias h='history'
alias p='ps -f'
alias spwd='echo "$(whoami)@$(hostname --fqdn):$PWD"'
alias kitty-ssh='kitty +kitten ssh'
alias btm='btm -cT'
alias ncdu='ncdu -x ~/'
if _has duf; then alias du='duf --sort size'; fi
if _has curlie; then alias curl='curlie'; fi
alias ssl-c='ssh-keygen -y -f'
# alias code='codium'
alias fixvbox='sudo pkill -fx "/usr/bin/VBoxClient --draganddrop"'

unset -f _has
