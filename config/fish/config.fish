# ~/.config/fish/config.fish — fish, set up like the ZSH config in this repo:
#   Starship prompt (~/.config/starship.toml, same look as Powerlevel10k),
#   zoxide for `j <dir>`, aliases in aliases.fish and the command-time logger
#   (cmd-stats, cmd-total, cmd-usage). Autosuggestions and syntax
#   highlighting are built into fish.

# Custom Variables
set -gx EDITOR vi

# set PATH so it includes user's private bin (and asdf shims) if they exist.
# fish_add_path skips missing directories and duplicates.
fish_add_path --path ~/.asdf/shims ~/.local/bin

if status is-interactive
    # Xterm with support for 256 colors enabled
    set -gx TERM xterm-256color

    # No welcome message
    set -g fish_greeting

    # Emacs key bindings (the default), like `bindkey -e` in zsh.
    # Ctrl + left/right arrow keys already jump between words.
    set -g fish_key_bindings fish_default_key_bindings

    # Autosuggestion colour, like ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=59'
    set -g fish_color_autosuggestion 5f5f5f

    # colors, a lot of colors!
    function clicolors --description 'Show the 256-colour palette'
        for i in (seq 0 255)
            printf '\e[38;5;%sm%03d✔\e[0m  ' $i $i
            if test (math "($i + 1) % 8") -eq 0
                printf '\n'
            end
        end
    end

    #aliases and shortcuts
    if test -r $__fish_config_dir/aliases.fish
        source $__fish_config_dir/aliases.fish
    end

    # zoxide: `j <dir>` jumps to a directory you use often, like autojump
    if type -q zoxide
        zoxide init fish --cmd j 2>/dev/null | source
    end

    # --- GLOBAL COMMAND TIME LOGGER ---
    # Same log as the zsh setup: every command that takes 1s or longer goes to
    # ~/.cmd_history_log as "date,command,seconds". fish passes the command
    # line to fish_postexec and measures it in $CMD_DURATION (ms).
    function __cmd_time_logger --on-event fish_postexec
        set -l elapsed (math "floor($CMD_DURATION / 1000)")
        # Don't log very fast commands (less than 1s) to keep file clean
        if test -n "$argv[1]"; and test $elapsed -gt 0
            printf '%s,%s,%s\n' (date '+%Y-%m-%d %H:%M:%S') (string join ' ' -- (string split \n -- $argv[1])) $elapsed >>~/.cmd_history_log
        end
    end

    # Show top 10 longest running commands in minutes
    function cmd-stats --description 'Top 10 longest commands (minutes)'
        printf '\e[32mTop 10 Longest Commands (Minutes):\e[0m\n'
        printf "%-20s | %-30s | %-10s\n" Date Command Minutes
        echo "----------------------------------------------------------------------"
        # Sort by seconds (3rd column), then use AWK to convert $3 to minutes
        sort -t',' -nk3 -r ~/.cmd_history_log | head -n 10 | awk -F',' '{
            printf "%-20s | %-30s | %-10.2f min\n", $1, $2, $3/60
        }'
    end

    # Calculate total time spent on all logged commands
    function cmd-total --description 'Total time spent on logged commands'
        set -l log_file ~/.cmd_history_log
        if not test -f $log_file
            echo "No log file found at $log_file"
            return
        end

        set -l total_seconds (awk -F',' '{sum+=$3} END {print sum+0}' $log_file)

        # Simple conversion to pure minutes
        set -l total_minutes (math --scale=2 "$total_seconds / 60")

        # H:M:S breakdown
        set -l h (math "floor($total_seconds / 3600)")
        set -l m (math "floor(($total_seconds % 3600) / 60)")
        set -l s (math "$total_seconds % 60")

        printf '\e[32m========================================\e[0m\n'
        printf '  TOTAL TIME SPENT IN TERMINAL\n'
        printf '\e[32m========================================\e[0m\n'
        printf 'Total: \e[1m%s Minutes\e[0m\n' $total_minutes
        printf '(%s hours, %s minutes, %s seconds)\n' $h $m $s
        printf '\e[32m========================================\e[0m\n'
    end

    # Show total time spent per command type in minutes
    function cmd-usage --description 'Time spent per command (top 5)'
        printf '\e[34mTime spent per command (Top 5 in Minutes):\e[0m\n'
        awk -F',' '{
            split($2, cmd, " ");
            sum[cmd[1]]+=$3
        }
        END {
            for (i in sum) printf "%-15s %.2f minutes\n", i, sum[i]/60
        }' ~/.cmd_history_log | sort -rnk2 | head -n 5
    end

    # Prompt: Starship, or a plain [user@host ~]$ when it isn't installed
    if type -q starship
        starship init fish | source
    else
        function fish_prompt
            set -l dir (string replace -r -- '^'(string escape --style=regex -- $HOME) '~' $PWD)
            set_color --bold red; printf '['
            set_color --bold yellow; printf '%s' $USER
            set_color --bold green; printf '@'
            set_color --bold blue; printf '%s ' $hostname
            set_color --bold magenta; printf '%s' $dir
            set_color --bold red; printf ']'
            set_color normal; printf '$ '
        end
    end
end
