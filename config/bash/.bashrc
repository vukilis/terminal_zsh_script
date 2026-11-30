# ~/.bashrc — Bash, set up like the ZSH config in this repo:
#   Starship prompt (~/.config/starship.toml, same look as Powerlevel10k),
#   ble.sh for autosuggestions and syntax highlighting, zoxide for `j <dir>`,
#   aliases in ~/.bash_aliases and the command-time logger (cmd-stats,
#   cmd-total, cmd-usage).

# If not running interactively, don't do anything
[[ $- == *i* ]] || return

# ble.sh (autosuggestions + syntax highlighting, like the zsh plugins).
# It has to be loaded first and attached last; see the end of this file.
for _f in "$HOME/.local/share/blesh/ble.sh" /usr/share/blesh/ble.sh; do
    if [[ -r "$_f" ]]; then
        source -- "$_f" --noattach
        break
    fi
done
unset _f

# System-wide defaults (Fedora and RHEL only load /etc/bashrc from here)
if [[ -r /etc/bashrc ]]; then source /etc/bashrc; fi

# colors, a lot of colors!
clicolors() {
    local i
    for i in {0..255}; do
        printf '\e[38;5;%sm%03d✔\e[0m  ' "$i" "$i"
        if (( (i + 1) % 8 == 0 )); then printf '\n'; fi
    done
}

# Autosuggestion colour, like ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=59'
if [[ ${BLE_VERSION-} ]]; then
    ble-face -s auto_complete fg=59
fi

# Plain prompt, used only when Starship isn't installed: [user@host ~]$
PS1='\[\e[1;31m\][\[\e[33m\]\u\[\e[32m\]@\[\e[34m\]\H \[\e[35m\]\w\[\e[31m\]]\[\e[0m\]\$ '

# Custom Variables
export EDITOR=vi

# History
HISTSIZE=10000
HISTFILESIZE=10000
shopt -s histappend      # like zsh's appendhistory
shopt -s checkwinsize

# set PATH so it includes user's private bin (and asdf shims) if they exist
for _d in "$HOME/.local/bin" "$HOME/.asdf/shims"; do
    if [[ -d "$_d" ]]; then PATH="$_d:$PATH"; fi
done
unset _d

# Xterm with support for 256 colors enabled
export TERM=xterm-256color

# clean up duplicates from PATH
_dedupe_path() {
    local IFS=: dir out=""
    local -a dirs
    read -ra dirs <<<"$PATH"
    for dir in "${dirs[@]}"; do
        [[ ":$out:" == *":$dir:"* ]] || out+="${out:+:}$dir"
    done
    PATH="$out"
}
_dedupe_path
unset -f _dedupe_path

# Emacs key bindings (the default), like `bindkey -e` in zsh
set -o emacs
# Ctrl + left/right arrow keys (ble.sh binds these itself)
if [[ ! ${BLE_VERSION-} ]]; then
    bind '"\e[1;5C": forward-word'
    bind '"\e[1;5D": backward-word'
fi

# Tab completion for commands' options (bash-completion), unless the system
# already loaded it
if [[ -z ${BASH_COMPLETION_VERSINFO-} && -r /usr/share/bash-completion/bash_completion ]]; then
    source /usr/share/bash-completion/bash_completion
fi

#aliases and shortcuts
if [[ -f ~/.bash_aliases ]]; then source ~/.bash_aliases; fi

# zoxide: `j <dir>` jumps to a directory you use often, like autojump
if command -v zoxide &>/dev/null; then
    eval "$(zoxide init bash --cmd j 2>/dev/null)"
fi

# --- GLOBAL COMMAND TIME LOGGER ---
# Same log as the zsh setup: every command that takes 1s or longer goes to
# ~/.cmd_history_log as "date,command,seconds".
_cmdlog_start=""
_cmdlog_cmd=""
_cmdlog_armed=""

# The last line in history, without its number
_cmdlog_last_history() {
    local line
    line="$(HISTTIMEFORMAT='' builtin history 1)"
    [[ "$line" =~ ^[[:space:]]*[0-9]+\*?[[:space:]]+(.*)$ ]] && line="${BASH_REMATCH[1]}"
    printf '%s' "$line"
}

# 1. Record start time and the command name
_cmdlog_preexec() {
    _cmdlog_start=$SECONDS
    _cmdlog_cmd="${1:-$(_cmdlog_last_history)}"
}

# 2. Calculate duration and save to file when command finishes
_cmdlog_precmd() {
    local rc=$? elapsed
    _cmdlog_armed=""
    if [[ -n "$_cmdlog_start" ]]; then
        elapsed=$(( SECONDS - _cmdlog_start ))
        # Don't log very fast commands (less than 1s) to keep file clean
        if (( elapsed > 0 )); then
            printf '%(%Y-%m-%d %H:%M:%S)T,%s,%s\n' -1 "${_cmdlog_cmd//$'\n'/ }" "$elapsed" >> ~/.cmd_history_log
        fi
        _cmdlog_start=""
    fi
    return "$rc"
}

if [[ ${BLE_VERSION-} ]]; then
    # ble.sh has real preexec/precmd hooks and passes the command line along
    blehook PREEXEC!=_cmdlog_preexec
    blehook PRECMD!=_cmdlog_precmd
else
    # Plain bash has no preexec, so use the DEBUG trap. It fires before every
    # command, so it is armed once per prompt: only the first command typed
    # at the prompt starts the timer, not the ones PROMPT_COMMAND runs.
    _cmdlog_debug() {
        [[ -n "$_cmdlog_armed" ]] || return 0
        case "$BASH_COMMAND" in
            _cmdlog_precmd*|starship_precmd*) return 0 ;;
        esac
        _cmdlog_armed=""
        _cmdlog_preexec
    }
    _cmdlog_arm() { _cmdlog_armed=1; }
    trap '_cmdlog_debug' DEBUG

    # Timer stops first, re-arms last; whatever was in PROMPT_COMMAND
    # (zoxide, VTE's current-directory hook…) runs in between.
    if [[ ${PROMPT_COMMAND@a} == *a* ]]; then
        PROMPT_COMMAND=(_cmdlog_precmd "${PROMPT_COMMAND[@]}" _cmdlog_arm)
    else
        _pc="${PROMPT_COMMAND-}"
        while [[ "$_pc" == *';' || "$_pc" == *' ' ]]; do _pc="${_pc%?}"; done
        PROMPT_COMMAND="_cmdlog_precmd;${_pc:+$_pc;}_cmdlog_arm"
        unset _pc
    fi
fi

# Show top 10 longest running commands in minutes
cmd-stats() {
    echo -e "\e[32mTop 10 Longest Commands (Minutes):\e[0m"
    printf "%-20s | %-30s | %-10s\n" "Date" "Command" "Minutes"
    echo "----------------------------------------------------------------------"
    # Sort by seconds (3rd column), then use AWK to convert $3 to minutes
    sort -t',' -nk3 -r ~/.cmd_history_log | head -n 10 | awk -F',' '{
        printf "%-20s | %-30s | %-10.2f min\n", $1, $2, $3/60
    }'
}

# Calculate total time spent on all logged commands
cmd-total() {
    local log_file="$HOME/.cmd_history_log"
    if [[ ! -f "$log_file" ]]; then
        echo "No log file found at $log_file"
        return
    fi

    local total_seconds total_minutes h m s
    total_seconds=$(awk -F',' '{sum+=$3} END {print sum+0}' "$log_file")

    # Simple conversion to pure minutes
    total_minutes=$(awk -v t="$total_seconds" 'BEGIN { printf "%.2f", t / 60 }')

    # H:M:S breakdown
    h=$(( total_seconds / 3600 ))
    m=$(( (total_seconds % 3600) / 60 ))
    s=$(( total_seconds % 60 ))

    echo -e "\e[32m========================================\e[0m"
    echo -e "  TOTAL TIME SPENT IN TERMINAL"
    echo -e "\e[32m========================================\e[0m"
    echo -e "Total: \e[1m$total_minutes Minutes\e[0m"
    echo -e "($h hours, $m minutes, $s seconds)"
    echo -e "\e[32m========================================\e[0m"
}

# Show total time spent per command type in minutes
cmd-usage() {
    echo -e "\e[34mTime spent per command (Top 5 in Minutes):\e[0m"
    awk -F',' '{
        split($2, cmd, " ");
        sum[cmd[1]]+=$3
    }
    END {
        for (i in sum) printf "%-15s %.2f minutes\n", i, sum[i]/60
    }' ~/.cmd_history_log | sort -rnk2 | head -n 5
}

# Starship prompt. Keep it after everything that changes PROMPT_COMMAND.
if command -v starship &>/dev/null; then
    eval "$(starship init bash)"
fi

# ble.sh: attach last
[[ ! ${BLE_VERSION-} ]] || ble-attach
