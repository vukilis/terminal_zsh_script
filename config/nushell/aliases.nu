# ~/.config/nushell/autoload/aliases.nu — the Nushell version of ~/.aliasrc.
# Files in ~/.config/nushell/autoload/ are loaded after config.nu.
#
# Nushell aliases can't be made conditional, so the replacements below are
# small commands that use the modern tool when it is installed and fall back
# to the original otherwise. Nushell's own structured commands (ls, du, find,
# ps, history) are kept rather than swapped for lsd, duf or fd.

# True if an external program with this name is on PATH
def has-cmd [name: string] {
    which --all $name | where type == "external" | is-not-empty
}

# ex - archive extractor
# usage: ex <file>
def ex [file: string] {
    if (not ($file | path exists)) or (($file | path type) != "file") {
        print $"'($file)' is not a valid file"
        return
    }
    let extractors = [
        [suffix      cmd];
        [".tar.bz2"  [tar xjvf]]
        [".tar.gz"   [tar xzvf]]
        [".tar.xz"   [tar xJvf]]
        [".bz2"      [bunzip2]]
        [".rar"      [unrar x]]
        [".gz"       [gunzip]]
        [".tar"      [tar xf]]
        [".tbz2"     [tar xjf]]
        [".tgz"      [tar xzf]]
        [".zip"      [unzip]]
        [".Z"        [uncompress]]
        [".7z"       [7z x]]
    ]
    let found = ($extractors | where {|e| $file | str ends-with $e.suffix })
    if ($found | is-empty) {
        print ("'" + $file + "' cannot be extracted via ex()")
        return
    }
    let cmd = ($found | first | get cmd)
    run-external ($cmd | first) ...($cmd | skip 1) $file
}

# ALIAS
# Debian/Ubuntu ship bat and fd as batcat and fdfind.
def --wrapped bat [...args] {
    if (has-cmd bat) { ^bat ...$args } else { ^batcat ...$args }
}
def --wrapped fd [...args] {
    if (has-cmd fd) { ^fd ...$args } else { ^fdfind ...$args }
}

def --wrapped cat [...args] {
    if (has-cmd bat) or (has-cmd batcat) { bat -pp ...$args } else { ^cat ...$args }
}
def --wrapped less [...args] {
    if (has-cmd bat) or (has-cmd batcat) { bat --paging=always ...$args } else { ^less ...$args }
}
def --wrapped grep [...args] {
    if (has-cmd rg) { ^rg ...$args } else { ^grep ...$args }
}
def --wrapped curl [...args] {
    if (has-cmd curlie) { ^curlie ...$args } else { ^curl ...$args }
}
alias l = ls -l
alias ll = ls -la
alias fp = ^fzf --preview "bat --style=numbers --color=always --line-range :500 {}"
alias nurc = config nu
def starshiprc [] { run-external $env.EDITOR ($env.HOME | path join ".config" "starship.toml") }
alias h = history
alias p = ^ps -f
def spwd [] { $"(^whoami | str trim)@(^hostname --fqdn | str trim):($env.PWD)" }
alias kitty-ssh = ^kitty "+kitten" ssh
alias btm = ^btm -cT
alias ncdu = ^ncdu -x ~/
alias ssl-c = ^ssh-keygen -y -f
# alias code = ^codium
alias fixvbox = ^sudo pkill -fx "/usr/bin/VBoxClient --draganddrop"
