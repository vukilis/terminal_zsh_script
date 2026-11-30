# ~/.config/fish/aliases.fish — the fish version of ~/.aliasrc,
# sourced by config.fish

# ex - archive extractor
# usage: ex <file>
function ex --description 'Extract an archive'
    if not test -f "$argv[1]"
        echo "'$argv[1]' is not a valid file"
        return 1
    end
    switch $argv[1]
        case '*.tar.bz2'
            tar xjvf $argv[1]
        case '*.tar.gz'
            tar xzvf $argv[1]
        case '*.tar.xz'
            tar xJvf $argv[1]
        case '*.bz2'
            bunzip2 $argv[1]
        case '*.rar'
            unrar x $argv[1]
        case '*.gz'
            gunzip $argv[1]
        case '*.tar'
            tar xf $argv[1]
        case '*.tbz2'
            tar xjf $argv[1]
        case '*.tgz'
            tar xzf $argv[1]
        case '*.zip'
            unzip $argv[1]
        case '*.Z'
            uncompress $argv[1]
        case '*.7z'
            7z x $argv[1]
        case '*'
            echo "'$argv[1]' cannot be extracted via ex()"
    end
end

# ALIAS
# Modern replacements for core commands. Each alias is only defined when the
# tool is installed, so cat/ls/grep/find keep working on a fresh system.
# Debian/Ubuntu ship bat and fd as batcat and fdfind.
if not type -q bat; and type -q batcat
    alias bat batcat
end
if not type -q fd; and type -q fdfind
    alias fd fdfind
end

if type -q bat
    alias cat 'bat -pp'
    alias less 'bat --paging=always'
end
if type -q lsd
    alias l 'lsd -l --color=auto'
    alias ll 'lsd -la --color=auto'
    alias ls 'lsd --color=auto'
else
    alias l 'ls -lh --color=auto'
    alias ll 'ls -lah --color=auto'
    alias ls 'ls --color=auto'
end
if type -q rg
    alias grep rg
end
if type -q fd
    alias find 'fd -uuu'
end
# (fish's `alias` drops inner quotes, so anything quoted is a function)
function fp --description 'fzf with a bat preview'
    fzf --preview "bat --style=numbers --color=always --line-range :500 {}" $argv
end
function fishrc --description 'Edit config.fish'
    $EDITOR $__fish_config_dir/config.fish
end
function starshiprc --description 'Edit the Starship prompt config'
    $EDITOR ~/.config/starship.toml
end
alias h history
alias p 'ps -f'
function spwd --description 'Print user@host:path'
    echo (whoami)@(hostname --fqdn):$PWD
end
alias kitty-ssh 'kitty +kitten ssh'
alias btm 'btm -cT'
alias ncdu 'ncdu -x ~/'
if type -q duf
    alias du 'duf --sort size'
end
if type -q curlie
    alias curl curlie
end
alias ssl-c 'ssh-keygen -y -f'
# alias code codium
function fixvbox --description 'Restart VirtualBox drag and drop'
    sudo pkill -fx "/usr/bin/VBoxClient --draganddrop"
end
