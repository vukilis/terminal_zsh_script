![GitHub Release](https://img.shields.io/github/v/release/vukilis/terminal_zsh_script?style=flat&logo=futurelearn&logoColor=%2332a850&label=LATEST%20RELEASE&color=%2332a850)
[![changelog](https://img.shields.io/badge/📋-RELEASE%20NOTES-00B2EE.svg)](https://github.com/vukilis/terminal_zsh_script/blob/main/CHANGELOG.md)
[![Total number of downloads](https://img.shields.io/github/downloads/vukilis/terminal_zsh_script/total?style=flat&label=TOTAL%20DOWNLOADS&labelColor=444&logo=hack-the-box&logoColor=white&cacheSeconds=600)](https://github.com/vukilis/terminal_zsh_script/releases)
[![Number of downloads of the latest version](https://img.shields.io/github/downloads/vukilis/terminal_zsh_script/latest/total?style=flat&label=Downloads%20%40latest&labelColor=444&logo=hack-the-box&logoColor=white&cacheSeconds=600)](https://github.com/vukilis/terminal_zsh_script/releases/latest)
[![Number of GitHub stars](https://img.shields.io/github/stars/vukilis/terminal_zsh_script?style=flat&label=STARS&logo=github&labelColor=444&color=DAAA3F&cacheSeconds=3600)](https://star-history.com/#vukilis/terminal_zsh_script&Date)
[![Bash](https://img.shields.io/badge/Bash-4.4+-4EAA25?style=flat&logo=gnubash&logoColor=white)](https://www.gnu.org/software/bash/)
[![Arch](https://img.shields.io/badge/Arch-1793D1?style=flat&logo=archlinux&logoColor=white)](https://archlinux.org)
[![Debian](https://img.shields.io/badge/Debian-A81D33?style=flat&logo=debian&logoColor=white)](https://www.debian.org)
[![Fedora](https://img.shields.io/badge/Fedora-51A2DA?style=flat&logo=fedora&logoColor=white)](https://fedoraproject.org)
[![openSUSE](https://img.shields.io/badge/openSUSE-73BA25?style=flat&logo=opensuse&logoColor=white)](https://www.opensuse.org)
[![Buy me a beer](https://img.shields.io/badge/BUY%20ME%20A%20BEER-black?style=flat&logo=buymeacoffee&logoColor=black&color=FFDD00)](https://buymeacoffee.com/vukilis)
[![ko-fi](https://img.shields.io/badge/KO--FI-BEER-ff5f5f?style=flat&logo=ko-fi)](https://ko-fi.com/vukilis)

# Screenshot

![terminal_zsh_script](https://raw.githubusercontent.com/vukilis/terminal_zsh_script/main/script.png)

## terminal-zsh-script

**Modern terminal & ZSH configuration for Arch, Debian, Fedora, and openSUSE.**

* Terminator
* Alacritty  
* Kitty
* xfce terminal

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
git clone https://github.com/vukilis/terminal_zsh_script
cd terminal_zsh_script
chmod +x install.sh
./install.sh
```

The interactive wizard has two screens: pick a terminal, then review the plan.
On the review screen you can change the distro, choose what happens to config
files you already have, and turn the optional GTK theme on or off.

**Quick non-interactive mode:**

```bash
./install.sh -y -t kitty            # distro is auto-detected
./install.sh -y -t kitty -d arch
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
4. Installs ZSH and plugins (zsh-autosuggestions, zsh-syntax-highlighting, autojump).
   A plugin that can't be installed is skipped with a warning and doesn't stop the run.
   On Arch, autojump comes from the AUR and needs `paru` or `yay`.
5. Installs or updates Powerlevel10k in `~/powerlevel10k`
6. Installs the MesloLGS NF and DroidSansMono Nerd Fonts to `/usr/share/fonts/DroidSansMono`
7. Copies `.zshrc`, `.p10k.zsh`, `.aliasrc` to `$HOME`
8. *(optional, `--gtk`)* Copies the GTK 3 window theme to `~/.config/gtk-3.0`
9. Changes your login shell to ZSH

The run ends with a summary of warnings, backups and next steps.

### Existing files & backups

Files that already match the repo are left alone. When a file differs, the
installer asks first (interactive), overwrites it (`-y` / `--force`), or keeps
yours (`--keep`). Before a file is overwritten, a copy is saved as
`<file>.bak_<timestamp>`.

### Logs

Command output goes to `~/.cache/terminal-zsh-setup/install-<timestamp>.log`.
The last 10 logs are kept. When a step fails, its last output lines are shown
on screen.

## Config files applied

| Terminal     | Destination |
|--------------|-------------|
| Terminator   | `~/.config/terminator/config` |
| Alacritty    | `~/.config/alacritty/alacritty.toml` |
| Kitty        | `~/.config/kitty/kitty.conf`, `theme.conf`, `kitty-themes/` |
| xfce terminal| `~/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-terminal.xml` |

| ZSH files | Destination |
|-----------|-------------|
| `.zshrc`  | `~/.zshrc` |
| `.p10k.zsh` | `~/.p10k.zsh` |
| `.aliasrc` | `~/.aliasrc` |
| `gtk-3.0/` (with `--gtk`) | `~/.config/gtk-3.0/` (note: its `settings.ini` sets the GTK theme, icons and cursor) |

`.aliasrc` swaps in modern tools (`bat`, `lsd`, `rg`, `fd`, `duf`, `curlie`, …)
only if they are installed. The installer doesn't install them; the final
summary lists the ones that are missing.

`Recommended font: MesloLGS NF Regular`

After setup finishes, run:

```bash
exec zsh
```

Or simply restart your terminal.
