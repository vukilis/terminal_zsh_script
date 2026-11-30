![GitHub Release](https://img.shields.io/github/v/release/vukilis/vukiterm?style=flat&logo=futurelearn&logoColor=%2332a850&label=LATEST%20RELEASE&color=%2332a850)
[![changelog](https://img.shields.io/badge/📋-RELEASE%20NOTES-00B2EE.svg)](https://github.com/vukilis/vukiterm/blob/main/CHANGELOG.md)
[![Total number of downloads](https://img.shields.io/github/downloads/vukilis/vukiterm/total?style=flat&label=TOTAL%20DOWNLOADS&labelColor=444&logo=hack-the-box&logoColor=white&cacheSeconds=600)](https://github.com/vukilis/vukiterm/releases)
[![Number of downloads of the latest version](https://img.shields.io/github/downloads/vukilis/vukiterm/latest/total?style=flat&label=Downloads%20%40latest&labelColor=444&logo=hack-the-box&logoColor=white&cacheSeconds=600)](https://github.com/vukilis/vukiterm/releases/latest)
[![Number of GitHub stars](https://img.shields.io/github/stars/vukilis/vukiterm?style=flat&label=STARS&logo=github&labelColor=444&color=DAAA3F&cacheSeconds=3600)](https://star-history.com/#vukilis/vukiterm&Date)
[![Bash](https://img.shields.io/badge/Bash-4.4+-4EAA25?style=flat&logo=gnubash&logoColor=white)](https://www.gnu.org/software/bash/)
[![Arch](https://img.shields.io/badge/Arch-1793D1?style=flat&logo=archlinux&logoColor=white)](https://archlinux.org)
[![Debian](https://img.shields.io/badge/Debian-A81D33?style=flat&logo=debian&logoColor=white)](https://www.debian.org)
[![Fedora](https://img.shields.io/badge/Fedora-51A2DA?style=flat&logo=fedora&logoColor=white)](https://fedoraproject.org)
[![openSUSE](https://img.shields.io/badge/openSUSE-73BA25?style=flat&logo=opensuse&logoColor=white)](https://www.opensuse.org)
[![Buy me a beer](https://img.shields.io/badge/BUY%20ME%20A%20BEER-black?style=flat&logo=buymeacoffee&logoColor=black&color=FFDD00)](https://buymeacoffee.com/vukilis)
[![ko-fi](https://img.shields.io/badge/KO--FI-BEER-ff5f5f?style=flat&logo=ko-fi)](https://ko-fi.com/vukilis)

# Demo

![install.sh walkthrough: pick a terminal and a shell, review the plan, run it](https://raw.githubusercontent.com/vukilis/vukiterm/main/cover.webp)

## vukiterm

**Modern terminal & shell configuration for Arch, Debian, Fedora, and openSUSE.**

*Formerly `terminal_zsh_script`. It was renamed in 4.0, when it stopped being ZSH-only.*

* Terminator
* Alacritty  
* Kitty
* xfce terminal

## Shell Support

Every shell gets the same look and the same habits: a two-line amber
Powerline prompt, autosuggestions, syntax highlighting, `j <dir>` to jump
around, the same aliases, and the command-time log (`cmd-stats`,
`cmd-total`, `cmd-usage`).

| Shell         | Prompt        | Suggestions & highlighting                    | Jump to dir |
|---------------|---------------|-----------------------------------------------|-------------|
| ZSH (default) | Powerlevel10k | zsh-autosuggestions + zsh-syntax-highlighting | autojump    |
| Bash          | Starship      | ble.sh                                        | zoxide      |
| fish          | Starship      | built in                                      | zoxide      |
| Nushell       | Starship      | built in                                      | zoxide      |

The Starship config (`config/starship/starship.toml`) copies the
Powerlevel10k layout from `.p10k.zsh`: OS icon, directory and git on the
first line, then exit status, command duration, jobs, RAM and time on the
right.

## Distribution Support

| Distro       | Package Manager |
|--------------|-----------------|
| Arch         | pacman          |
| Debian       | apt             |
| Fedora       | dnf             |
| openSUSE     | zypper          |

## Requirements

* bash 4.4+
* Internet access
* `sudo` (or run as root; run as your normal user so the configs land in your home directory)
* `git` (installed automatically if missing)

## How To Use

```bash
git clone https://github.com/vukilis/vukiterm
cd vukiterm
chmod +x install.sh
./install.sh
```

The interactive wizard has three screens: pick a terminal, pick a shell, then
review the plan. On the review screen you can change the terminal, shell or
distro, choose what happens to config files you already have, and turn the
optional GTK theme on or off.

**Quick non-interactive mode:**

```bash
./install.sh -y -t kitty            # ZSH; distro is auto-detected
./install.sh -y -t kitty -d arch
./install.sh -y -t kitty -s fish    # fish with Starship
```

**Preview changes without applying (`--dry-run`):**

```bash
./install.sh --dry-run -t terminator -d debian
```

A dry run changes nothing at all: no packages, no clones, no files.

### Options

| Option | Description |
|--------|-------------|
| `-t, --terminal NAME` | Terminal: `terminator`, `alacritty`, `kitty`, `xfce` |
| `-s, --shell NAME` | Shell: `zsh` (default), `bash`, `fish`, `nushell` (or `nu`) |
| `-d, --distro NAME` | Distro family: `arch`, `debian`, `fedora`, `opensuse` (auto-detected if omitted; derivatives such as `ubuntu` or `manjaro` are accepted) |
| `-y, --yes` | Non-interactive mode (requires `-t`). Existing configs are overwritten, with backups |
| `-f, --force` | Overwrite existing configs (a backup is always kept) |
| `-k, --keep` | Never overwrite existing configs |
| `--gtk` | Also install the GTK 3 window theme to `~/.config/gtk-3.0` |
| `--dry-run` | Show what would be done without changing anything |
| `-v, --verbose` | Stream command output instead of showing a spinner |
| `--debug` | Verbose output plus internal debug messages |
| `--no-color` | Disable colours (`NO_COLOR` is honoured too) |
| `-V, --version` | Show version |
| `-h, --help` | Show help |

## Interactive Menu Navigation

| Key | Action |
|-----|--------|
| `↑` / `↓` or `k` / `j` | Move |
| `Enter` or `Space` | Select |
| `1`–`9` | Jump to and select an option |
| `Home` / `End` | First / last option |
| `q` or `Esc` | Back (on sub-menus) or quit |

## What Installer Does

1. Detects your Linux distribution and package manager
2. Asks for your sudo password once and checks the internet connection
3. Installs your chosen terminal (Terminator / Alacritty / Kitty / xfce) and copies its config.
   Alacritty is built from source only if your repositories don't have it.
4. Installs your chosen shell and its plugins:
   * **ZSH:** zsh-autosuggestions, zsh-syntax-highlighting, autojump.
     On Arch, autojump comes from the AUR and needs `paru` or `yay`.
   * **Bash:** bash-completion, zoxide, and ble.sh (downloaded to `~/.local/share/blesh`).
   * **fish:** fish and zoxide.
   * **Nushell:** Nushell and zoxide. If your repositories have no `nushell`
     package (Debian, Ubuntu…), the official static build is installed to `/usr/local/bin`.

   A plugin that can't be installed is skipped with a warning and doesn't stop the run.
5. Installs the prompt: Powerlevel10k in `~/powerlevel10k` for ZSH (or updates it),
   Starship for the other shells (the official static build goes to `/usr/local/bin`
   if your repositories don't have it)
6. Installs the MesloLGS NF and DroidSansMono Nerd Fonts to `/usr/share/fonts/DroidSansMono`
7. Copies the shell's config files (see below)
8. *(optional, `--gtk`)* Copies the GTK 3 window theme to `~/.config/gtk-3.0`
9. Changes your login shell to the chosen shell

The run ends with a summary of warnings, backups and next steps.

### Existing files & backups

Files that already match the repo are left alone. When a file differs, the
installer asks first (interactive), overwrites it (`-y` / `--force`), or keeps
yours (`--keep`). Before a file is overwritten, a copy is saved as
`<file>.bak_<timestamp>`.

### Logs

Command output goes to `~/.cache/vukiterm/install-<timestamp>.log`.
The last 10 logs are kept. When a step fails, its last output lines are shown
on screen.

## Config files applied

| Terminal     | Destination |
|--------------|-------------|
| Terminator   | `~/.config/terminator/config` |
| Alacritty    | `~/.config/alacritty/alacritty.toml` |
| Kitty        | `~/.config/kitty/kitty.conf`, `theme.conf`, `kitty-themes/` |
| xfce terminal| `~/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-terminal.xml` |

Only the files for the shell you choose are copied.

| Shell   | Repo files | Destination |
|---------|------------|-------------|
| ZSH     | `config/zsh/.zshrc`, `.p10k.zsh`, `.aliasrc` | `~/.zshrc`, `~/.p10k.zsh`, `~/.aliasrc` |
| Bash    | `config/bash/.bashrc`, `.bash_aliases` | `~/.bashrc`, `~/.bash_aliases` |
| fish    | `config/fish/config.fish`, `aliases.fish` | `~/.config/fish/` |
| Nushell | `config/nushell/env.nu`, `config.nu` | `~/.config/nushell/` |
| Nushell | `config/nushell/aliases.nu` | `~/.config/nushell/autoload/aliases.nu` |
| Bash, fish, Nushell | `config/starship/starship.toml` | `~/.config/starship.toml` |
| any (with `--gtk`) | `config/zsh/gtk-3.0/` | `~/.config/gtk-3.0/` (note: its `settings.ini` sets the GTK theme, icons and cursor) |

The aliases swap in modern tools (`bat`, `lsd`, `rg`, `fd`, `duf`, `curlie`, …)
only if they are installed. The installer doesn't install them; the final
summary lists the ones that are missing. Nushell keeps its own structured
`ls`, `du`, `find` and `ps`; `l` and `ll` there are `ls -l` and `ls -la`.

The Nushell config needs Nushell 0.101 or newer. The Bash logger and
`$PROMPT_COMMAND` handling need bash 4.4 or newer.

`Recommended font: MesloLGS NF Regular`

After setup finishes, run `exec zsh` (or `exec bash`, `exec fish`, `exec nu`),
or simply restart your terminal.
