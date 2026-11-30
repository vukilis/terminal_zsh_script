# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and versions follow [Semantic Versioning](https://semver.org/).

## Release 4.0.0 - 2026-11-30

You can now set up Bash, fish or Nushell instead of ZSH. Each one gets the
same prompt style, aliases and command-time log as the ZSH setup. ZSH is
still the default, and the ZSH setup itself is unchanged. The project has a
new name to match: **vukiterm**.

### Added

- **Shell choice:** new `-s, --shell` option (`zsh`, `bash`, `fish`,
  `nushell` or `nu`) and a new wizard page between the terminal and the
  review screen. The review screen has a "Change shell" entry.
- **Starship prompt for Bash, fish and Nushell:** `~/.config/starship.toml`
  copies the Powerlevel10k layout of `.p10k.zsh`: two lines, OS icon,
  directory and git on the left, then exit status, command duration, jobs,
  RAM and time on the right, in the same amber colours.
- **Bash config:** `~/.bashrc` and `~/.bash_aliases`, with ble.sh for
  autosuggestions and syntax highlighting (installed to
  `~/.local/share/blesh`) and bash-completion.
- **fish config:** `~/.config/fish/config.fish` and `aliases.fish`.
- **Nushell config:** `~/.config/nushell/env.nu`, `config.nu` and
  `autoload/aliases.nu` (Nushell 0.101 or newer). Nushell's own structured
  `ls`, `du`, `find` and `ps` are kept.
- **zoxide** for Bash, fish and Nushell: `j <dir>` jumps to a directory you
  use often, like autojump does for ZSH.
- The command-time log (`~/.cmd_history_log`, `cmd-stats`, `cmd-total`,
  `cmd-usage`), `ex` and `clicolors` work in every shell.
- **Release builds:** when your repositories have no `starship` or
  `nushell` package (Debian, Ubuntu, Fedora…), the official static build
  is downloaded from GitHub and installed to `/usr/local/bin`.

### Changed

- **New name: vukiterm.** The repository was `terminal_zsh_script` and the
  installer called itself `terminal-zsh-setup`. Install logs and the
  Alacritty build folder moved from `~/.cache/terminal-zsh-setup/` to
  `~/.cache/vukiterm/`. You can delete the old folder.
- The login shell step sets whichever shell you chose.
- The final summary shows the next steps for your shell (for example
  `exec fish`) and lists the missing tools for that shell's alias file.

## Release 3.1.0 - 2026-11-30

This release gives the installer a new interactive interface. It also makes
`--dry-run` change nothing at all, and backs up every file before replacing it.
If you are upgrading from 2.0, read the 3.0.0 notes below as well: both are
part of this release.

### Added

- **Two-screen wizard:** pick a terminal, then review the full plan before
  anything runs. From the review screen you can change the terminal or
  distro, choose what happens to config files you already have, and turn the
  GTK theme on or off.
- **Menu keys:** `1`–`9` jump to an option, `Home`/`End` go to the first or
  last one, the cursor wraps around, and `q`/`Esc` goes back from sub-menus.
- **Progress output:** each step is numbered (`[3/6] Powerlevel10k`), and each
  command shows a spinner with elapsed time.
- **Install log:** command output is saved to
  `~/.cache/terminal-zsh-setup/install-<timestamp>.log` (the last 10 are
  kept). When a step fails, its last output lines are shown on screen.
- **Final summary:** lists warnings, backups and next steps, including which
  tools used by `.aliasrc` are not installed.
- **New options:** `-k, --keep` (never overwrite existing configs), `--gtk`
  (install the GTK 3 theme), `-v, --verbose` (show command output instead
  of a spinner) and `--no-color`. Options also accept the `--terminal=kitty`
  form.
- **Plain output when needed:** colours are off when output is piped or
  `NO_COLOR` is set, and symbols fall back to ASCII on non-UTF-8 locales.
- **Single sudo prompt:** the password is asked once at the start and kept
  valid, so no password prompt appears halfway through the install.
- **More distros detected:** Artix, Archcraft, RebornOS, Raspbian, Parrot,
  Devuan, Nobara and Ultramarine.

### Changed

- **Existing config files:** files that already match are skipped. Files that
  differ are handled by the chosen mode (ask, overwrite or keep). Before a
  file is replaced, a copy is saved as `<file>.bak_<timestamp>`. `-y` still
  overwrites, but now keeps a backup.
- **Option checks:** invalid `-t` / `-d` values are rejected before anything
  else runs.
- **Kitty on Arch** is installed with `pacman`, since it is in the official
  repositories. It no longer needs `yay`.
- **Alacritty** is installed from your distro's repositories. It is built
  from source only when no package exists, and the build now happens in
  `~/.cache/terminal-zsh-setup/` rather than inside the cloned repository.
- **ZSH plugins** are installed one at a time, so one unavailable plugin
  no longer blocks the others. On Arch, autojump is installed from the AUR
  with `paru` or `yay`. If neither is installed, it is skipped with a hint.
- **Powerlevel10k** is updated with `git pull` if it is already installed.
- **Fonts** are only copied when they differ from the installed ones.
- **GTK 3 theme:** now optional (`--gtk`, or the toggle on the review
  screen) and installed to `~/.config/gtk-3.0`. Its `settings.ini` sets
  the GTK theme, icons and cursor for your whole desktop.
- **Plugin loading in `.zshrc`:** plugins are loaded from wherever your
  distro installed them (`/usr/share/zsh/plugins`, `/usr/share` or
  `~/.zsh/plugins`). Before, `.zshrc` checked the exact `/etc/os-release` ID.
  Powerlevel10k and autojump are only loaded if they are installed.
- **Aliases in `.aliasrc`:** `cat`, `less`, `ls`, `grep`, `find`, `du` and
  `curl` are only replaced when the replacement tool is installed. The
  Debian/Ubuntu names `batcat` and `fdfind` are recognised.
- **Login shell:** zsh is added to `/etc/shells` if it is missing, and
  `usermod` is used when `chsh` is not available.
- **Running under `sudo`:** the installer warns that configs will go to
  root's home directory.
- **Shell:** the installer restarts itself under bash when started with `sh`
  or `zsh`. It now needs bash 4.4 or newer.

### Fixed

- `--dry-run` no longer changes anything. Before, it cloned Powerlevel10k,
  created files in `~/.cache` and `~/.config/kitty`, copied Kitty themes, ran
  `opi` / `yay`, and could even download and compile Alacritty.
- When `git` was missing, the installer crashed with "Unknown package
  manager" instead of installing it.
- Existing config files were overwritten without a backup.
- The GTK theme was copied to `~/gtk-3.0`, which GTK never reads. You can
  delete that folder if an older version created it.
- ZSH plugins did not load on Arch derivatives (CachyOS, Manjaro,
  EndeavourOS…), Fedora or openSUSE.
- Aliases broke `cat`, `ls`, `grep` and other core commands on systems
  without `bat`, `lsd` or `rg`.
- The distro menu was never shown, so a wrongly detected distro could not be
  changed interactively.
- Bazzite was treated as Arch-based. It is Fedora-based.
- On Debian, packages that had been removed but still had config files left
  behind were reported as installed.
- `apt-get update` ran before every package install. It now runs once.
- After Ctrl+C in a menu, the terminal cursor stayed hidden.
- The banner box borders were misaligned.

## Release 3.0.0 - Unreleased

Never published on its own. These changes are included in 3.1.0.

### Added

- `install.sh`: one installer for every terminal and distro, replacing the
  separate scripts. It has arrow-key menus, a `-y` non-interactive mode,
  `-t` / `-d` to preselect a terminal and distro, `-f, --force`,
  `--dry-run` and `--debug`.
- Distro detection from `/etc/os-release` (`ID`, then `ID_LIKE`). If neither
  matches, the installer looks for a known package manager instead.
- Packages that are already installed are skipped.
- The installer asks before overwriting an existing config file.

### Changed

- The shared ZSH configuration (`.zshrc`, `.aliasrc`, `.p10k.zsh`,
  `gtk-3.0/`) moved from `config/kitty/` to `config/zsh/`. It is now applied
  whichever terminal you choose.
- `.zshrc` only loads a plugin file if it exists.
- The current login shell is read from the user database rather than
  `$SHELL`.

### Removed

- `terminal-setup.sh`, `terminal-setup-zsh.sh` and
  `scripts/<distro>-zsh-setup.sh`. Use `./install.sh` instead.
- The `-H` option (use `-h`) and the `-A, --author` option.

## 2.0 and earlier

These versions were not tagged, so changes are grouped by date from the
commit history.

### 2026-01-30

- Configs reorganised into one folder per terminal (`config/alacritty/`,
  `config/kitty/`, …). This added a collection of Kitty colour themes.
- Reworked `terminal-setup.sh` and `terminal-setup-zsh.sh`.
- `.zshrc`: commands that take 1 second or longer are logged to
  `~/.cmd_history_log`. The new `cmd-stats`, `cmd-total` and `cmd-usage`
  commands summarise that log.

### 2025-05-20

- `.aliasrc`: aliases for `bat`, `rg`, `fd`, `fzf`, `btm`, `ncdu`, `duf` and
  `curlie`, plus `ssl-c` and `fixvbox`.

### 2025-01-13

- Powerlevel10k instant prompt switched from `verbose` to `quiet`.

### 2024-12-31

- `.zshrc`: `clicolors` previews the 256-colour palette, the terminal is set
  to `xterm-256color`, and plugins are loaded according to `/etc/os-release`.

### 2024-12-23 – 2024-12-24

- Kitty config rewritten and trimmed.
- `.zshrc`: Ctrl+A, Ctrl+E and Ctrl+K line-editing key bindings.

### 2024-12-09

- `.zshrc`: Ctrl+← / Ctrl+→ jump between words.

### Release 2.0 - 2024-03-25

- `--help`, `--version` and `--author` options.
- The ZSH setup scripts for each distro moved to `scripts/`.
- New `terminal-setup-zsh.sh`, which works when started from zsh.

### 2024-02-27

- Terminator config.

### 2024-02-21 – 2024-02-22

- Fedora support.
- xfce4-terminal support and config.
- GTK 3 window decoration theme.

### 2024-02-12 – 2024-02-13

- New aliases.

### 2024-01-30 – 2024-02-05

- openSUSE support.

### 2022-01-15 – 2023-07-05

- First versions: terminal and ZSH setup scripts for Arch and Debian, with an
  Alacritty config.
