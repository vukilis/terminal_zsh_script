# ~/.config/nushell/env.nu — environment for Nushell (loaded before config.nu)

# Custom Variables
$env.EDITOR = "vi"

# set PATH so it includes user's private bin (and asdf shims) if they exist,
# then clean up duplicates
$env.PATH = (
    $env.PATH
    | split row (char esep)
    | prepend (
        [($env.HOME | path join ".asdf" "shims") ($env.HOME | path join ".local" "bin")]
        | where {|dir| $dir | path exists }
    )
    | uniq
)
