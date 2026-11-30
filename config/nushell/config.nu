# ~/.config/nushell/config.nu — Nushell, set up like the ZSH config in this repo:
#   Starship prompt (~/.config/starship.toml, same look as Powerlevel10k),
#   zoxide for `j <dir>`, aliases in autoload/aliases.nu and the command-time
#   logger (cmd-stats, cmd-total, cmd-usage). Autosuggestions (hints) and
#   syntax highlighting are built into Nushell.
# Needs Nushell 0.101 or newer. Only settings that differ from Nushell's
# defaults are listed; run `config nu --default` to see the rest.

$env.config.show_banner = false
$env.config.buffer_editor = "vi"
$env.config.history.max_size = 10000

# Emacs key bindings (the default), like `bindkey -e` in zsh.
# Ctrl + left/right arrow keys already jump between words.
$env.config.edit_mode = "emacs"

# Autosuggestion colour, like ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=59'
$env.config.color_config.hints = "#5f5f5f"

# Xterm with support for 256 colors enabled
$env.TERM = "xterm-256color"

# colors, a lot of colors!
def clicolors [] {
    0..255
    | each {|i|
        let color = (ansi --escape $"38;5;($i)m")
        $"($color)($i | fill --alignment right --character '0' --width 3)✔(ansi reset)  "
    }
    | chunks 8
    | each {|row| $row | str join }
    | str join "\n"
    | print
}

# Plain prompt, used only when Starship isn't installed: [user@host ~]$
let prompt_host = (sys host | get hostname)
$env.PROMPT_COMMAND = {||
    let dir = if ($env.PWD | str starts-with $env.HOME) {
        "~" + ($env.PWD | str substring ($env.HOME | str length)..)
    } else {
        $env.PWD
    }
    $"(ansi red_bold)[(ansi yellow_bold)($env.USER)(ansi green_bold)@(ansi blue_bold)($prompt_host) (ansi magenta_bold)($dir)(ansi red_bold)](ansi reset)"
}
$env.PROMPT_COMMAND_RIGHT = ""
$env.PROMPT_INDICATOR = "$ "

# Starship (the prompt) and zoxide (`j <dir>` jumps to a directory you use
# often, like autojump). Their init scripts are regenerated into Nushell's
# vendor autoload directory, which is loaded right after this file.
let autoload = ($nu.data-dir | path join "vendor" "autoload")
mkdir $autoload

let starship_init = ($autoload | path join "starship.nu")
if (which starship | is-not-empty) {
    try { starship init nu | save --force $starship_init } catch { rm --force $starship_init }
} else {
    rm --force $starship_init
}

let zoxide_init = ($autoload | path join "zoxide.nu")
if (which zoxide | is-not-empty) {
    try { zoxide init nushell --cmd j | save --force $zoxide_init } catch { rm --force $zoxide_init }
} else {
    rm --force $zoxide_init
}

# --- GLOBAL COMMAND TIME LOGGER ---
# Same log as the zsh setup: every command that takes 1s or longer goes to
# ~/.cmd_history_log as "date,command,seconds".
# 1. Record the command line
$env.config.hooks.pre_execution = (
    $env.config.hooks.pre_execution | append {||
        $env.CMDLOG_LAST = (commandline | str replace --all "\n" " ")
    }
)
# 2. Save it with its duration when the command finishes
$env.config.hooks.pre_prompt = (
    $env.config.hooks.pre_prompt | append {||
        let cmd = ($env.CMDLOG_LAST? | default "")
        if ($cmd | is-not-empty) {
            let elapsed = (($env.CMD_DURATION_MS? | default "0" | into int) // 1000)
            # Don't log very fast commands (less than 1s) to keep file clean
            if $elapsed > 0 {
                $"(date now | format date '%Y-%m-%d %H:%M:%S'),($cmd),($elapsed)\n"
                | save --append ($env.HOME | path join ".cmd_history_log")
            }
            $env.CMDLOG_LAST = ""
        }
    }
)

# The log as a table: date, cmd, secs (commands may contain commas)
def cmd-log [] {
    let log_file = ($env.HOME | path join ".cmd_history_log")
    if not ($log_file | path exists) { return [] }
    open --raw $log_file
    | lines
    | parse --regex '^(?P<date>[^,]*),(?P<cmd>.*),(?P<secs>\d+)$'
    | into int secs
}

# Show top 10 longest running commands in minutes
def cmd-stats [] {
    print ((ansi green) + "Top 10 Longest Commands (Minutes):" + (ansi reset))
    cmd-log
    | sort-by secs --reverse
    | first 10
    | each {|r| {Date: $r.date, Command: $r.cmd, Minutes: ($r.secs / 60 | math round --precision 2)} }
}

# Calculate total time spent on all logged commands
def cmd-total [] {
    let log_file = ($env.HOME | path join ".cmd_history_log")
    if not ($log_file | path exists) {
        print $"No log file found at ($log_file)"
        return
    }

    let total_seconds = (cmd-log | get secs | math sum)

    # Simple conversion to pure minutes
    let total_minutes = ($total_seconds / 60 | math round --precision 2)

    # H:M:S breakdown
    let h = ($total_seconds // 3600)
    let m = (($total_seconds mod 3600) // 60)
    let s = ($total_seconds mod 60)

    let line = ((ansi green) + "========================================" + (ansi reset))
    print $line
    print "  TOTAL TIME SPENT IN TERMINAL"
    print $line
    print $"Total: (ansi attr_bold)($total_minutes) Minutes(ansi reset)"
    print ("(" + $"($h) hours, ($m) minutes, ($s) seconds" + ")")
    print $line
}

# Show total time spent per command type in minutes
def cmd-usage [] {
    print ((ansi blue) + "Time spent per command (Top 5 in Minutes):" + (ansi reset))
    let rows = (cmd-log | each {|r| {command: ($r.cmd | str trim | split row " " | first), secs: $r.secs} })
    $rows
    | get command
    | uniq
    | each {|c| {command: $c, minutes: (($rows | where command == $c | get secs | math sum) / 60 | math round --precision 2)} }
    | sort-by minutes --reverse
    | first 5
}
