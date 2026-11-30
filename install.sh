#!/usr/bin/env bash
# ==============================================================================
#  vukiterm — unified terminal & shell installer
#
#  Installs one terminal emulator (Terminator, Alacritty, Kitty or
#  xfce4-terminal) plus one shell (ZSH, Bash, fish or Nushell) with its
#  prompt (Powerlevel10k for ZSH, Starship for the others), plugins and Nerd
#  Fonts on the Arch, Debian, Fedora and openSUSE families. Interactive
#  arrow-key wizard by default, fully scriptable with -y. Run
#  ./install.sh --help for options.
# ==============================================================================

# Re-exec under bash when started from sh/zsh (`sh install.sh`, `zsh install.sh`).
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi

set -euo pipefail
shopt -s extglob

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    echo "vukiterm needs bash 4.4 or newer (found ${BASH_VERSION})." >&2
    exit 1
fi

# ------------------------------------------------------------------------------
#  Metadata & paths
# ------------------------------------------------------------------------------
readonly VERSION="4.0.0"
readonly SCRIPT_NAME="vukiterm"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
readonly SCRIPT_DIR
readonly REPO_ROOT="$SCRIPT_DIR"
readonly CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/${SCRIPT_NAME}"
readonly CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
RUN_TS="$(date +%Y%m%d_%H%M%S)"
readonly RUN_TS
readonly P10K_DIR="$HOME/powerlevel10k"
readonly FONT_SRC="$REPO_ROOT/fonts/DroidSansMono"
readonly FONT_DST="/usr/share/fonts/DroidSansMono"
readonly BIN_DST="/usr/local/bin"   # where release builds (starship, nu) go
readonly BLESH_URL="https://github.com/akinomyoga/ble.sh/releases/download/nightly/ble-nightly.tar.xz"
readonly -a TERMINALS=(terminator alacritty kitty xfce)
readonly -a SHELLS=(zsh bash fish nushell)
readonly -a DISTROS=(arch debian fedora opensuse)

# ------------------------------------------------------------------------------
#  Global state (overridable via CLI flags)
# ------------------------------------------------------------------------------
NON_INTERACTIVE=false
DRY_RUN=false
DEBUG=false
VERBOSE=false
CONFLICT_MODE=""          # ask | overwrite | keep — resolved in main()
INSTALL_GTK=false
SELECTED_TERMINAL=""
SELECTED_SHELL=""         # zsh unless -s or the wizard says otherwise
SELECTED_DISTRO=""
DETECTED_DISTRO=""
DISTRO=""
PKG_MANAGER=""
SUDO=""

# Runtime state
LOG_FILE="/dev/null"
IS_TTY=false
INSTALL_STARTED=false
PKG_REFRESHED=false
OPI_READY=""
COPY_QUIET=false
COPY_RESULT=""
RUN_PID=""
SUDO_KEEPALIVE_PID=""
CURSOR_HIDDEN=false
STEP_NO=0
STEP_TOTAL=0
SELECTED=""
SELECTED_INDEX=0
KEY=""
WARNINGS=()
BACKUPS=()
PLAN=()

# ------------------------------------------------------------------------------
#  Colours & glyphs (disabled for pipes, NO_COLOR and non-UTF-8 locales)
# ------------------------------------------------------------------------------
setup_ui() {
    [[ -t 1 ]] && IS_TTY=true || IS_TTY=false

    if [[ "$IS_TTY" == true && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb ]]; then
        RED=$'\e[31m'  GREEN=$'\e[32m'  YELLOW=$'\e[33m'  BLUE=$'\e[34m'
        MAGENTA=$'\e[35m'  CYAN=$'\e[36m'  BOLD=$'\e[1m'  DIM=$'\e[2m'
        NC=$'\e[0m'
        ACCENT=$'\e[38;5;179m'   # amber, matches the #e5b566 terminal theme
    else
        RED="" GREEN="" YELLOW="" BLUE="" MAGENTA="" CYAN="" BOLD="" DIM="" NC="" ACCENT=""
    fi

    if [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" =~ [Uu][Tt][Ff]-?8 ]]; then
        G_OK="✔" G_WARN="!" G_ERR="✖" G_STEP="→" G_DRY="◌" G_PTR="❯" G_BAR="│"
        G_TL="╭" G_TR="╮" G_BL="╰" G_BR="╯" G_H="─" G_V="│"
        SPINNER=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
    else
        G_OK="+" G_WARN="!" G_ERR="x" G_STEP=">" G_DRY="o" G_PTR=">" G_BAR="|"
        G_TL="+" G_TR="+" G_BL="+" G_BR="+" G_H="-" G_V="|"
        SPINNER=('|' '/' '-' '\')
    fi
}

# ------------------------------------------------------------------------------
#  Small utilities
# ------------------------------------------------------------------------------
have() { command -v "$1" &>/dev/null; }

strip_ansi() { printf '%s' "${1//$'\e['*([0-9;])m/}"; }

visible_len() {
    local s
    s="$(strip_ansi "$1")"
    echo "${#s}"
}

repeat_char() {   # repeat_char CHAR COUNT
    local s
    printf -v s '%*s' "$2" ''
    printf '%s' "${s// /$1}"
}

term_cols() {
    local c
    c="$(tput cols 2>/dev/null || true)"
    [[ "$c" =~ ^[0-9]+$ ]] || c=80
    echo "$c"
}

tilde() { printf '%s' "${1/#"$HOME"/\~}"; }   # /home/me/.zshrc → ~/.zshrc

# ------------------------------------------------------------------------------
#  Logging
# ------------------------------------------------------------------------------
_to_log() { printf '%s\n' "$(strip_ansi "$*")" >>"$LOG_FILE" 2>/dev/null || true; }

log_info()  { printf '  %s %b\n' "${GREEN}${G_OK}${NC}" "$*"; _to_log "[ok]   $*"; }
log_step()  { printf '  %s %s\n' "${CYAN}${G_STEP}${NC}" "$*"; _to_log "[..]   $*"; }
log_dry()   { printf '  %s %s\n' "${MAGENTA}${G_DRY} DRY-RUN${NC}" "$*"; }
log_error() { printf '  %s %b\n' "${RED}${G_ERR}${NC}" "${RED}$*${NC}" >&2; _to_log "[err]  $*"; }
log_warn()  {
    printf '  %s %b\n' "${YELLOW}${G_WARN}${NC}" "${YELLOW}$*${NC}"
    WARNINGS+=("$(strip_ansi "$*")")
    _to_log "[warn] $*"
}
log_debug() {
    if [[ "$DEBUG" == true ]]; then printf '  %s %b\n' "${BLUE}·${NC}" "${DIM}$*${NC}" >&2; fi
    _to_log "[dbg]  $*"
}

die() {
    log_error "$*"
    exit 1
}

# ------------------------------------------------------------------------------
#  Error handling & cleanup
# ------------------------------------------------------------------------------
ui_cursor_hide() { if [[ "$IS_TTY" == true ]]; then printf '\e[?25l'; CURSOR_HIDDEN=true; fi; }
ui_cursor_show() { if [[ "$CURSOR_HIDDEN" == true ]]; then printf '\e[?25h'; CURSOR_HIDDEN=false; fi; }

cleanup() {
    local rc=$?
    ui_cursor_show
    if [[ -n "$RUN_PID" ]]; then kill "$RUN_PID" 2>/dev/null || true; fi
    if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; fi
    if (( rc != 0 && rc != 130 )) && [[ "$INSTALL_STARTED" == true && "$LOG_FILE" != /dev/null ]]; then
        printf '\n  %sInstallation stopped.%s Full log: %s\n\n' "$RED$BOLD" "$NC" "$(tilde "$LOG_FILE")" >&2
    fi
}

on_interrupt() {
    printf '\n'
    log_error "Interrupted by user."
    exit 130
}

trap cleanup EXIT
trap on_interrupt INT TERM

# ------------------------------------------------------------------------------
#  Help / Version
# ------------------------------------------------------------------------------
show_help() {
    cat <<EOF
${BOLD}${SCRIPT_NAME}${NC} v${VERSION} — Unified terminal & shell installer

${BOLD}USAGE${NC}
    ./install.sh [OPTIONS]

${BOLD}OPTIONS${NC}
    -t, --terminal NAME   Terminal to install: terminator, alacritty, kitty, xfce
    -s, --shell NAME      Shell to set up: zsh (default), bash, fish, nushell
    -d, --distro NAME     Distro family: arch, debian, fedora, opensuse
                          (default: auto-detected; derivatives like ubuntu or
                          manjaro are accepted and mapped to their family)
    -y, --yes             Non-interactive: no menus or prompts (needs -t)
    -f, --force           Overwrite existing configs (a backup is always kept)
    -k, --keep            Never overwrite existing configs
        --gtk             Also install the GTK 3 window theme to ~/.config/gtk-3.0
        --dry-run         Show what would be done without changing anything
    -v, --verbose         Stream command output instead of showing a spinner
        --debug           Verbose output plus internal debug messages
        --no-color        Disable coloured output (NO_COLOR is honoured too)
    -V, --version         Show version and exit
    -h, --help            Show this help and exit

${BOLD}INTERACTIVE KEYS${NC}
    ↑/↓ or k/j   move        Enter/Space   select
    1-9          jump        Home/End      first/last
    q or Esc     back / quit

${BOLD}EXAMPLES${NC}
    ./install.sh                          # interactive wizard
    ./install.sh -t kitty                 # wizard with Kitty pre-selected
    ./install.sh --dry-run -t alacritty   # preview every action
    ./install.sh -y -t terminator -d debian --keep
    ./install.sh -y -t kitty -s fish      # Kitty + fish with Starship

Existing files are backed up as <file>.bak_<timestamp> before being replaced.
Command output is logged to $(tilde "$CACHE_DIR")/install-<timestamp>.log
EOF
}

show_version() { echo "${SCRIPT_NAME} v${VERSION}"; }

# ------------------------------------------------------------------------------
#  Name tables
# ------------------------------------------------------------------------------
# Maps a terminal name/alias to its internal key; prints nothing if unknown.
normalize_terminal() {
    case "${1,,}" in
        terminator)                    echo "terminator" ;;
        alacritty)                     echo "alacritty" ;;
        kitty)                         echo "kitty" ;;
        xfce|xfce4|xfce4-terminal)     echo "xfce" ;;
    esac
}

# Maps a shell name/alias to its internal key; prints nothing if unknown.
normalize_shell() {
    case "${1,,}" in
        zsh)        echo "zsh" ;;
        bash)       echo "bash" ;;
        fish)       echo "fish" ;;
        nu|nushell) echo "nushell" ;;
    esac
}

# Maps an os-release ID (or user input) to a distro family; prints nothing if unknown.
distro_family() {
    case "${1,,}" in
        arch|manjaro|arcolinux|endeavouros|garuda|blackarch|redcore|antergos|nutyx|chakra|cachyos|artix|archcraft|rebornos)
            echo "arch" ;;
        debian|ubuntu|linuxmint|mint|pop|neon|kali|elementary|zorin|peppermint|deepin|antix|mx|solydxk|tails|pureos|raspbian|parrot|devuan)
            echo "debian" ;;
        fedora|rhel|centos|rocky|almalinux|amazon|ol|oracle|nobara|ultramarine|bazzite)
            echo "fedora" ;;
        opensuse*|suse|sles|tumbleweed|leap)
            echo "opensuse" ;;
    esac
}

pkg_manager_for() {
    case "$1" in
        arch)     echo "pacman" ;;
        debian)   echo "apt" ;;
        fedora)   echo "dnf" ;;
        opensuse) echo "zypper" ;;
        *)        echo "unknown" ;;
    esac
}

terminal_display_name() {
    case "$1" in
        terminator) echo "Terminator" ;;
        alacritty)  echo "Alacritty" ;;
        kitty)      echo "Kitty" ;;
        xfce)       echo "xfce4-terminal" ;;
        *)          echo "$1" ;;
    esac
}

terminal_binary() {
    case "$1" in
        xfce) echo "xfce4-terminal" ;;
        *)    echo "$1" ;;
    esac
}

terminal_description() {
    case "$1" in
        terminator) echo "split panes & tabs, GTK" ;;
        alacritty)  echo "minimal, GPU-accelerated" ;;
        kitty)      echo "GPU-accelerated, tabs, images" ;;
        xfce)       echo "lightweight Xfce terminal" ;;
    esac
}

shell_display_name() {
    case "$1" in
        zsh)     echo "ZSH" ;;
        bash)    echo "Bash" ;;
        fish)    echo "fish" ;;
        nushell) echo "Nushell" ;;
        *)       echo "$1" ;;
    esac
}

shell_binary() {
    case "$1" in
        nushell) echo "nu" ;;
        *)       echo "$1" ;;
    esac
}

shell_description() {
    case "$1" in
        zsh)     echo "Powerlevel10k, autosuggestions, highlighting" ;;
        bash)    echo "Starship, ble.sh suggestions & highlighting" ;;
        fish)    echo "Starship, built-in suggestions & highlighting" ;;
        nushell) echo "Starship, structured data, built-in hints" ;;
    esac
}

# The prompt each shell gets; both are styled the same way.
shell_prompt_name() {
    case "$1" in
        zsh) echo "Powerlevel10k" ;;
        *)   echo "Starship" ;;
    esac
}

# Where each shell's aliases are installed.
shell_alias_file() {
    case "$1" in
        zsh)     echo "$HOME/.aliasrc" ;;
        bash)    echo "$HOME/.bash_aliases" ;;
        fish)    echo "$CONFIG_HOME/fish/aliases.fish" ;;
        nushell) echo "$CONFIG_HOME/nushell/autoload/aliases.nu" ;;
    esac
}

distro_display_name() {
    case "$1" in
        arch)     echo "Arch Linux" ;;
        debian)   echo "Debian / Ubuntu" ;;
        fedora)   echo "Fedora / RHEL" ;;
        opensuse) echo "openSUSE" ;;
        unknown)  echo "Unknown" ;;
        *)        echo "$1" ;;
    esac
}

distro_description() {
    case "$1" in
        arch)     echo "pacman · Arch, Manjaro, EndeavourOS, CachyOS…" ;;
        debian)   echo "apt · Debian, Ubuntu, Mint, Pop!_OS…" ;;
        fedora)   echo "dnf · Fedora, RHEL, Rocky, Alma…" ;;
        opensuse) echo "zypper · Tumbleweed, Leap" ;;
    esac
}

conflict_mode_label() {
    case "$CONFLICT_MODE" in
        ask)       echo "ask before overwriting" ;;
        overwrite) echo "overwrite (backups kept)" ;;
        keep)      echo "keep mine" ;;
    esac
}

# ------------------------------------------------------------------------------
#  Argument parsing
# ------------------------------------------------------------------------------
parse_args() {
    local arg val
    while [[ $# -gt 0 ]]; do
        arg="$1"
        # Accept --opt=value as well as --opt value
        if [[ "$arg" == --*=* ]]; then
            val="${arg#*=}"; arg="${arg%%=*}"
            set -- "$arg" "$val" "${@:2}"
        fi
        case "$arg" in
            -h|--help)      show_help; exit 0 ;;
            -V|--version)   show_version; exit 0 ;;
            -y|--yes)       NON_INTERACTIVE=true ;;
            -f|--force)     CONFLICT_MODE="overwrite" ;;
            -k|--keep)      CONFLICT_MODE="keep" ;;
            --gtk)          INSTALL_GTK=true ;;
            --dry-run)      DRY_RUN=true ;;
            -v|--verbose)   VERBOSE=true ;;
            --debug)        DEBUG=true; VERBOSE=true ;;
            --no-color)     NO_COLOR=1; setup_ui ;;
            -t|--terminal)
                [[ -n "${2:-}" ]] || die "Missing value for $arg"
                SELECTED_TERMINAL="$(normalize_terminal "$2")"
                [[ -n "$SELECTED_TERMINAL" ]] || die "Invalid terminal: $2 (use: ${TERMINALS[*]})"
                shift ;;
            -s|--shell)
                [[ -n "${2:-}" ]] || die "Missing value for $arg"
                SELECTED_SHELL="$(normalize_shell "$2")"
                [[ -n "$SELECTED_SHELL" ]] || die "Invalid shell: $2 (use: ${SHELLS[*]})"
                shift ;;
            -d|--distro)
                [[ -n "${2:-}" ]] || die "Missing value for $arg"
                SELECTED_DISTRO="$(distro_family "$2")"
                [[ -n "$SELECTED_DISTRO" ]] || die "Invalid distro: $2 (use: ${DISTROS[*]})"
                shift ;;
            *)  die "Unknown option: $arg\n    Run ./install.sh --help for usage." ;;
        esac
        shift
    done
}

# ------------------------------------------------------------------------------
#  Pre-flight checks
# ------------------------------------------------------------------------------
require_root_or_sudo() {
    if [[ $EUID -eq 0 ]]; then
        SUDO=""
        if [[ -n "${SUDO_USER:-}" ]]; then
            log_warn "Running under sudo: configs will go to $HOME and root's login shell will change." \
                     "\n    Run ./install.sh as ${SUDO_USER} instead to set up your own account."
        fi
    else
        have sudo || die "This script needs sudo (or must be run as root)."
        SUDO="sudo"
    fi
}

# Ask for the sudo password once up front and keep the timestamp fresh, so no
# password prompt appears in the middle of a spinner.
sudo_init() {
    [[ -n "$SUDO" && "$DRY_RUN" != true ]] || return 0
    log_step "Administrator access is needed for packages, fonts and the login shell."
    sudo -v || die "Could not obtain sudo privileges."
    (
        while sleep 50; do
            kill -0 "$$" 2>/dev/null || exit 0
            sudo -n -v 2>/dev/null || exit 0
        done
    ) &
    SUDO_KEEPALIVE_PID=$!
}

check_connectivity() {
    if have curl; then
        curl -fsS --max-time 8 -o /dev/null https://github.com
    elif have wget; then
        wget -q --timeout=8 --spider https://github.com
    elif have ping; then
        ping -c1 -W3 github.com
    fi
}

check_internet() {
    if [[ "$DRY_RUN" == true ]]; then
        log_dry "would check the internet connection"
        return 0
    fi
    run "Internet connection" check_connectivity \
        || die "No internet connection (could not reach github.com)."
}

check_package_manager() {
    local cmd="$PKG_MANAGER"
    [[ "$cmd" == apt ]] && cmd="apt-get"
    if ! have "$cmd"; then
        if [[ "$DRY_RUN" == true ]]; then
            log_warn "${cmd} not found on this system — dry-run results may not match a real run."
        else
            die "${cmd} not found. Is '$(distro_display_name "$DISTRO")' really your distro? Use --distro to change it."
        fi
    fi
}

check_requirements() {
    if ! have git; then
        log_step "git is required — installing it first"
        pkg_install git
    fi
}

# ------------------------------------------------------------------------------
#  Distro detection
# ------------------------------------------------------------------------------
os_release_value() {   # os_release_value KEY
    [[ -r /etc/os-release ]] || return 0
    grep -E "^$1=" /etc/os-release | head -n1 | cut -d= -f2- | tr -d '"'"'" || true
}

detect_distro() {
    local id like family word
    id="$(os_release_value ID)"
    family="$(distro_family "$id")"
    if [[ -z "$family" ]]; then
        like="$(os_release_value ID_LIKE)"
        for word in $like; do
            family="$(distro_family "$word")"
            [[ -n "$family" ]] && break
        done
    fi
    if [[ -z "$family" ]]; then
        # Fallback: probe for package managers
        if   have pacman; then family="arch"
        elif have apt-get; then family="debian"
        elif have dnf;    then family="fedora"
        elif have zypper; then family="opensuse"
        fi
    fi
    echo "${family:-unknown}"
}

set_distro() {
    DISTRO="$1"
    PKG_MANAGER="$(pkg_manager_for "$DISTRO")"
}

# ------------------------------------------------------------------------------
#  Command runner: spinner + log file, or streamed output with --verbose
# ------------------------------------------------------------------------------
# run [--optional] "Description" command [args...]
#   Returns the command's exit status. On failure, prints the tail of the log
#   (or, with --optional, a warning instead). Does nothing in dry-run mode.
run() {
    local optional=false
    if [[ "$1" == --optional ]]; then optional=true; shift; fi
    local desc="$1"; shift

    if [[ "$DRY_RUN" == true ]]; then
        log_dry "would run: ${desc}  ${DIM}($*)${NC}"
        return 0
    fi

    printf '\n### %s\n$ %s\n' "$desc" "$*" >>"$LOG_FILE"
    local rc=0 start=$SECONDS log_start
    log_start="$(wc -l <"$LOG_FILE" 2>/dev/null || echo 0)"

    if [[ "$VERBOSE" == true ]]; then
        log_step "$desc  ${DIM}\$ $*${NC}"
        "$@" 2>&1 | tee -a "$LOG_FILE" || rc=$?
    elif [[ "$IS_TTY" == true ]]; then
        local max=$(( $(term_cols) - 16 )) label="$desc" i=0
        (( max < 20 )) && max=20
        (( ${#label} > max )) && label="${label:0:max-1}…"
        "$@" >>"$LOG_FILE" 2>&1 </dev/null &
        RUN_PID=$!
        ui_cursor_hide
        while kill -0 "$RUN_PID" 2>/dev/null; do
            printf '\r\e[2K  %s %s %s' "${CYAN}${SPINNER[i % ${#SPINNER[@]}]}${NC}" "$label" \
                "${DIM}$((SECONDS - start))s${NC}"
            i=$((i + 1))
            sleep 0.1
        done
        wait "$RUN_PID" || rc=$?
        RUN_PID=""
        printf '\r\e[2K'
        ui_cursor_show
    else
        "$@" >>"$LOG_FILE" 2>&1 </dev/null || rc=$?
    fi

    local took=$((SECONDS - start)) suffix=""
    (( took >= 2 )) && suffix="  ${DIM}${took}s${NC}"

    if (( rc == 0 )); then
        log_info "${desc}${suffix}"
        return 0
    fi
    printf '\n### exit status %d\n' "$rc" >>"$LOG_FILE"

    if [[ "$optional" == true ]]; then
        log_warn "${desc} failed (exit ${rc}) — skipped"
        return "$rc"
    fi

    # Show the last lines this command printed (not earlier log entries)
    local output="" line
    if [[ "$VERBOSE" != true ]]; then
        output="$(tail -n +"$((log_start + 1))" "$LOG_FILE" | grep -v '^### exit status' | tail -n 15)"
    fi
    log_error "${desc} failed (exit ${rc})"
    if [[ -n "$output" ]]; then
        while IFS= read -r line; do
            printf '      %s %s\n' "${DIM}${G_BAR}${NC}" "$line" >&2
        done <<<"$output"
    fi
    return "$rc"
}

# ------------------------------------------------------------------------------
#  Package installation abstraction
# ------------------------------------------------------------------------------
pkg_is_installed() {
    local pkg="$1"
    case "$PKG_MANAGER" in
        pacman) pacman -Qq "$pkg" &>/dev/null ;;
        apt)    dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed" ;;
        dnf|zypper) rpm -q "$pkg" &>/dev/null ;;
        *)      return 1 ;;
    esac
}

# Refresh apt package lists once per run (other managers refresh on their own).
pkg_refresh() {
    if [[ "$PKG_MANAGER" == apt && "$PKG_REFRESHED" != true ]]; then
        PKG_REFRESHED=true
        run "Refreshing package lists" $SUDO apt-get update -qq
    fi
}

# True if the package exists in the configured repositories.
pkg_available() {
    local pkg="$1"
    case "$PKG_MANAGER" in
        pacman) pacman -Si "$pkg" &>/dev/null ;;
        apt)    pkg_refresh
                apt-cache policy "$pkg" 2>/dev/null | grep -q 'Candidate: [^(]' ;;
        dnf)    dnf -q info "$pkg" &>/dev/null ;;
        zypper) zypper --non-interactive -q search -x "$pkg" &>/dev/null ;;
        *)      return 1 ;;
    esac
}

# pkg_install [--optional] pkg... — install unconditionally
pkg_install() {
    local opt=()
    if [[ "${1:-}" == --optional ]]; then opt=(--optional); shift; fi
    (( $# )) || return 0
    local desc="Installing $*"
    case "$PKG_MANAGER" in
        pacman) run "${opt[@]}" "$desc" $SUDO pacman -S --noconfirm --needed "$@" ;;
        apt)    pkg_refresh
                run "${opt[@]}" "$desc" $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
        dnf)    run "${opt[@]}" "$desc" $SUDO dnf install -y "$@" ;;
        zypper) run "${opt[@]}" "$desc" $SUDO zypper --non-interactive install "$@" ;;
        *)      die "Unknown package manager: $PKG_MANAGER" ;;
    esac
}

# Install only the packages that are not present yet (idempotent).
pkg_install_if_missing() {
    local to_install=() p
    for p in "$@"; do
        if pkg_is_installed "$p"; then
            log_debug "Already installed: $p"
        else
            to_install+=("$p")
        fi
    done
    if (( ${#to_install[@]} == 0 )); then
        log_info "Already installed: $*"
        return 0
    fi
    pkg_install "${to_install[@]}"
}

# Install one package that the setup can live without; never aborts the run.
install_optional_package() {
    local pkg="$1"
    if pkg_is_installed "$pkg"; then
        log_info "Already installed: $pkg"
        return 0
    fi
    if [[ "$PKG_MANAGER" == zypper ]] && ! pkg_available "$pkg"; then
        install_with_opi "$pkg"
        return 0
    fi
    pkg_install --optional "$pkg" || true
}

# openSUSE: some plugins only live in OBS home/devel repos, reachable via opi.
install_with_opi() {
    local pkg="$1"
    if [[ -z "$OPI_READY" ]]; then
        if have opi || pkg_install --optional opi; then OPI_READY=true; else OPI_READY=false; fi
    fi
    if [[ "$OPI_READY" != true ]]; then
        log_warn "opi unavailable — skipped $pkg"
        return 0
    fi
    run --optional "Installing $pkg from OBS (opi)" opi -n "$pkg" || true
}

# Arch: autojump is only in the AUR, so use paru/yay when available.
install_aur_package() {
    local pkg="$1" helper="" h
    if pkg_is_installed "$pkg"; then
        log_info "Already installed: $pkg"
        return 0
    fi
    if [[ $EUID -eq 0 ]]; then
        log_warn "$pkg is in the AUR and AUR helpers can't run as root — skipped"
        return 0
    fi
    for h in paru yay; do
        if have "$h"; then helper="$h"; break; fi
    done
    if [[ -z "$helper" ]]; then
        log_warn "$pkg is only in the AUR — install paru or yay, then run: yay -S $pkg"
        return 0
    fi
    run --optional "Installing $pkg from the AUR ($helper)" "$helper" -S --noconfirm --needed "$pkg" || true
}

# ------------------------------------------------------------------------------
#  Helpers for config files
# ------------------------------------------------------------------------------
backup_file() {
    local file="$1" bak="${1}.bak_${RUN_TS}" n=1
    while [[ -e "$bak" ]]; do bak="${1}.bak_${RUN_TS}_$((n++))"; done
    cp -p "$file" "$bak"
    BACKUPS+=("$bak")
    log_debug "Backed up $(tilde "$file") → $(tilde "$bak")"
}

ensure_dir() {
    [[ -d "$1" ]] && return 0
    if [[ "$DRY_RUN" == true ]]; then
        log_dry "would create $(tilde "$1")/"
    else
        mkdir -p "$1"
    fi
}

# copy_config SRC DST — install one config file.
#   identical → skipped; differs → handled per $CONFLICT_MODE, always backed up.
copy_config() {
    local src="$1" dst="$2" name
    COPY_RESULT="other"
    name="$(tilde "$dst")"
    if [[ ! -f "$src" ]]; then
        log_warn "Missing in repo: ${src#"$REPO_ROOT"/}"
        return 0
    fi

    if [[ -e "$dst" ]]; then
        if cmp -s "$src" "$dst"; then
            COPY_RESULT="same"
            [[ "$COPY_QUIET" == true ]] || log_info "Up to date: $name"
            return 0
        fi
        case "$CONFLICT_MODE" in
            keep)
                log_info "Kept existing $name"
                return 0 ;;
            ask)
                if [[ "$DRY_RUN" == true ]]; then
                    log_dry "would ask before replacing $name (differs)"
                    return 0
                fi
                if ! confirm "$name already exists and differs. Replace it? (a backup is kept)"; then
                    log_info "Kept existing $name"
                    return 0
                fi ;;
        esac
        if [[ "$DRY_RUN" == true ]]; then
            log_dry "would back up and replace $name"
            return 0
        fi
        backup_file "$dst"
        COPY_RESULT="replaced"
    elif [[ "$DRY_RUN" == true ]]; then
        COPY_RESULT="new"
        [[ "$COPY_QUIET" == true ]] || log_dry "would create $name"
        return 0
    fi

    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    if [[ "$COPY_RESULT" == replaced ]]; then
        log_info "Replaced $name ${DIM}(backup: ${BACKUPS[-1]##*/})${NC}"
    else
        COPY_RESULT="new"
        [[ "$COPY_QUIET" == true ]] || log_info "Installed $name"
    fi
}

# copy_config_dir SRC_DIR DST_DIR — copy_config for every file in a tree.
#   New and unchanged files are summarised; only conflicts are listed.
copy_config_dir() {
    local src="$1" dst="$2" f new=0 same=0
    [[ -d "$src" ]] || { log_warn "Missing in repo: ${src#"$REPO_ROOT"/}"; return 0; }
    COPY_QUIET=true
    while IFS= read -r -d '' f; do
        copy_config "$f" "$dst/${f#"$src"/}"
        case "$COPY_RESULT" in
            new)  new=$((new + 1)) ;;
            same) same=$((same + 1)) ;;
        esac
    done < <(find "$src" -type f -print0 | sort -z)
    COPY_QUIET=false

    local where
    where="$(tilde "$dst")/"
    if (( new > 0 )); then
        if [[ "$DRY_RUN" == true ]]; then log_dry "would create ${new} file(s) in ${where}"
        else log_info "Installed ${new} file(s) in ${where}"; fi
    fi
    if (( same > 0 )); then log_info "${same} file(s) already up to date in ${where}"; fi
}

confirm() {
    [[ "$NON_INTERACTIVE" == true ]] && return 0
    local answer
    read -rp "  ${YELLOW}?${NC} $1 ${DIM}[y/N]${NC} " answer || true
    [[ "${answer,,}" =~ ^y(es)?$ ]]
}

# ------------------------------------------------------------------------------
#  Terminal installers
# ------------------------------------------------------------------------------
install_terminal_package() {   # install_terminal_package BINARY PACKAGE NAME
    if have "$1"; then
        log_info "$3 is already installed"
    else
        pkg_install_if_missing "$2"
    fi
}

install_terminator() {
    install_terminal_package terminator terminator "Terminator"
    copy_config "$REPO_ROOT/config/terminator/terminator.conf" \
                "$CONFIG_HOME/terminator/config"
}

install_alacritty() {
    if have alacritty; then
        log_info "Alacritty is already installed"
    elif pkg_available alacritty; then
        pkg_install_if_missing alacritty
    else
        log_warn "No alacritty package in your repositories — building it from source"
        build_alacritty_from_source
    fi
    copy_config "$REPO_ROOT/config/alacritty/alacritty.toml" \
                "$CONFIG_HOME/alacritty/alacritty.toml"
}

build_alacritty_from_source() {
    local src="$CACHE_DIR/alacritty"

    case "$PKG_MANAGER" in
        pacman) pkg_install_if_missing cmake freetype2 fontconfig pkgconf make gcc libxcb libxkbcommon python ;;
        apt)    pkg_install_if_missing curl build-essential cmake pkg-config libfreetype6-dev \
                    libfontconfig1-dev libxcb-xfixes0-dev libxkbcommon-dev python3 ;;
        dnf)    pkg_install_if_missing curl gcc-c++ cmake freetype-devel fontconfig-devel \
                    libxcb-devel libxkbcommon-devel ;;
        zypper) pkg_install_if_missing curl gcc-c++ cmake freetype-devel fontconfig-devel \
                    libxcb-devel libxkbcommon-devel ;;
    esac

    if ! have cargo; then
        run "Installing the Rust toolchain (rustup)" \
            sh -c 'curl --proto "=https" --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal'
        export PATH="$HOME/.cargo/bin:$PATH"
    fi

    ensure_dir "$CACHE_DIR"
    if [[ -d "$src/.git" ]]; then
        run --optional "Updating Alacritty sources" git -C "$src" pull --ff-only || true
    else
        run "Downloading Alacritty sources" \
            git clone --depth=1 https://github.com/alacritty/alacritty.git "$src"
    fi
    run "Compiling Alacritty (this takes a few minutes)" \
        cargo build --release --manifest-path "$src/Cargo.toml"
    run "Installing alacritty to /usr/local/bin" \
        $SUDO install -Dm755 "$src/target/release/alacritty" /usr/local/bin/alacritty
    run --optional "Installing the Alacritty icon" \
        $SUDO install -Dm644 "$src/extra/logo/alacritty-term.svg" /usr/share/pixmaps/Alacritty.svg || true
    if have desktop-file-install; then
        run --optional "Installing the desktop entry" \
            $SUDO desktop-file-install "$src/extra/linux/Alacritty.desktop" || true
    fi
    if have update-desktop-database; then
        run --optional "Updating the desktop database" $SUDO update-desktop-database || true
    fi
}

install_kitty() {
    install_terminal_package kitty kitty "Kitty"

    local themes_src="$REPO_ROOT/config/kitty/kitty-themes" themes_dst="$CONFIG_HOME/kitty/kitty-themes"
    if [[ -d "$themes_src" ]]; then
        if [[ -d "$themes_dst" && "$CONFLICT_MODE" != overwrite ]]; then
            log_info "Already present: $(tilde "$themes_dst")/"
        elif [[ "$DRY_RUN" == true ]]; then
            log_dry "would copy kitty-themes to $(tilde "$themes_dst")/"
        else
            mkdir -p "$CONFIG_HOME/kitty"
            cp -r "$themes_src" "$CONFIG_HOME/kitty/"
            log_info "Installed $(tilde "$themes_dst")/"
        fi
    fi

    copy_config "$REPO_ROOT/config/kitty/kitty.conf" "$CONFIG_HOME/kitty/kitty.conf"
    copy_config "$REPO_ROOT/config/kitty/theme.conf" "$CONFIG_HOME/kitty/theme.conf"
}

install_xfce() {
    install_terminal_package xfce4-terminal xfce4-terminal "xfce4-terminal"
    copy_config "$REPO_ROOT/config/xfce/xfce4-terminal.xml" \
                "$CONFIG_HOME/xfce4/xfconf/xfce-perchannel-xml/xfce4-terminal.xml"
}

# ------------------------------------------------------------------------------
#  Release downloads (for tools missing from a distro's repositories)
# ------------------------------------------------------------------------------
# Rust target of the static (musl) release builds for this CPU; empty if none.
release_target() {
    case "$(uname -m)" in
        x86_64|amd64)  echo "x86_64-unknown-linux-musl" ;;
        aarch64|arm64) echo "aarch64-unknown-linux-musl" ;;
    esac
}

ensure_download_tools() {
    if ! have curl; then pkg_install_if_missing curl; fi
    if ! have tar; then pkg_install_if_missing tar; fi
}

# latest_release_tag OWNER/REPO — tag of the latest GitHub release (no API call:
# reads where /releases/latest redirects to).
latest_release_tag() {
    local url
    url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest")" || return 1
    [[ "$url" == */tag/* ]] || return 1
    printf '%s' "${url##*/}"
}

# install_release_binary NAME URL — download a .tar.gz release and install the
# NAME executable it contains to $BIN_DST.
install_release_binary() {
    local name="$1" url="$2" dir="$CACHE_DIR/$1-release" bin
    if [[ "$DRY_RUN" == true ]]; then
        log_dry "would download ${url##*/} and install $name to $BIN_DST"
        return 0
    fi
    ensure_download_tools
    rm -rf "$dir"
    mkdir -p "$dir"
    run "Downloading $name (${url##*/})" curl -fsSL --retry 2 -o "$dir/release.tar.gz" "$url"
    run "Unpacking $name" tar -xzf "$dir/release.tar.gz" -C "$dir"
    bin="$(find "$dir" -type f -name "$name" -print -quit)"
    [[ -n "$bin" ]] || die "No '$name' executable in ${url##*/}"
    run "Installing $name to $BIN_DST" $SUDO install -Dm755 "$bin" "$BIN_DST/$name"
    rm -rf "$dir"
}

# ------------------------------------------------------------------------------
#  Shells & plugins
# ------------------------------------------------------------------------------
install_zsh() {
    pkg_install_if_missing zsh

    local plugins=() p
    case "$DISTRO" in
        arch)     plugins=(zsh-autosuggestions zsh-syntax-highlighting) ;;
        debian)   plugins=(zsh-autosuggestions zsh-syntax-highlighting autojump) ;;
        fedora)   plugins=(zsh-autosuggestions zsh-syntax-highlighting autojump-zsh) ;;
        opensuse) plugins=(zsh-autosuggestions zsh-syntax-highlighting autojump) ;;
    esac
    # One at a time, so a single unavailable plugin doesn't block the others.
    for p in "${plugins[@]}"; do
        install_optional_package "$p"
    done
    if [[ "$DISTRO" == arch ]]; then
        install_aur_package autojump
    fi
}

# Bash: ble.sh adds the autosuggestions and syntax highlighting that zsh gets
# from plugins; zoxide replaces autojump (`j <dir>`).
install_bash() {
    pkg_install_if_missing bash
    install_optional_package bash-completion
    install_optional_package zoxide
    install_blesh
}

# fish has autosuggestions and syntax highlighting built in.
install_fish() {
    pkg_install_if_missing fish
    install_optional_package zoxide
}

# Nushell has hints and syntax highlighting built in. Few distros package it,
# so fall back to the official static build.
install_nushell() {
    if have nu; then
        log_info "Nushell is already installed"
    elif pkg_available nushell; then
        pkg_install_if_missing nushell
    else
        log_step "No nushell package in your repositories — using the official release build"
        install_nushell_release
    fi
    install_optional_package zoxide
}

install_nushell_release() {
    local target tag
    target="$(release_target)"
    [[ -n "$target" ]] || die "No Nushell release build for $(uname -m). Install nushell manually, then re-run."
    if [[ "$DRY_RUN" == true ]]; then
        log_dry "would download the latest Nushell release (nu-<version>-${target}.tar.gz) and install nu to $BIN_DST"
        return 0
    fi
    ensure_download_tools
    tag="$(latest_release_tag nushell/nushell)" || die "Could not find the latest Nushell release on GitHub."
    log_debug "Latest Nushell release: $tag"
    install_release_binary nu \
        "https://github.com/nushell/nushell/releases/download/${tag}/nu-${tag}-${target}.tar.gz"
}

# ble.sh is a per-user install in ~/.local/share/blesh. A plugin, so failures
# only warn.
install_blesh() {
    local dir="$CACHE_DIR/blesh-release" src
    if [[ -r "$HOME/.local/share/blesh/ble.sh" || -r /usr/share/blesh/ble.sh ]]; then
        log_info "ble.sh is already installed ${DIM}(update it with ble-update)${NC}"
        return 0
    fi
    if [[ "$DRY_RUN" == true ]]; then
        log_dry "would download ble.sh (nightly) and install it to ~/.local/share/blesh"
        return 0
    fi
    if ! have curl; then install_optional_package curl; fi
    if ! have xz; then
        if [[ "$PKG_MANAGER" == apt ]]; then install_optional_package xz-utils; else install_optional_package xz; fi
    fi
    if ! have curl || ! have xz || ! have tar; then
        log_warn "ble.sh needs curl, tar and xz — skipped (bash works without it)"
        return 0
    fi

    rm -rf "$dir"
    mkdir -p "$dir"
    run --optional "Downloading ble.sh" curl -fsSL --retry 2 -o "$dir/ble.tar.xz" "$BLESH_URL" || return 0
    run --optional "Unpacking ble.sh" tar -xJf "$dir/ble.tar.xz" -C "$dir" || return 0
    src="$(find "$dir" -maxdepth 2 -type f -name ble.sh -print -quit)"
    if [[ -z "$src" ]]; then
        log_warn "ble.sh archive had an unexpected layout — skipped"
        return 0
    fi
    run --optional "Installing ble.sh to ~/.local/share/blesh" bash "$src" --install "$HOME/.local/share" || true
    rm -rf "$dir"
}

# ------------------------------------------------------------------------------
#  Prompt, fonts, dotfiles, login shell
# ------------------------------------------------------------------------------
# Starship is the prompt for bash, fish and Nushell. ~/.config/starship.toml
# makes it look like the Powerlevel10k setup used for ZSH.
install_starship() {
    local target
    if have starship; then
        log_info "Starship is already installed"
    elif pkg_available starship; then
        pkg_install_if_missing starship
    else
        target="$(release_target)"
        [[ -n "$target" ]] || die "No Starship release build for $(uname -m). Install starship manually, then re-run."
        log_step "No starship package in your repositories — using the official release build"
        install_release_binary starship \
            "https://github.com/starship/starship/releases/latest/download/starship-${target}.tar.gz"
    fi
}

install_p10k() {
    if [[ -d "$P10K_DIR/.git" ]]; then
        run --optional "Updating Powerlevel10k" git -C "$P10K_DIR" pull --ff-only --quiet || true
    elif [[ -e "$P10K_DIR" ]]; then
        log_warn "$(tilde "$P10K_DIR") exists but is not a git checkout — left untouched"
    else
        run "Downloading Powerlevel10k" \
            env GIT_TERMINAL_PROMPT=0 git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$P10K_DIR"
    fi
}

install_fonts() {
    if [[ ! -d "$FONT_SRC" ]]; then
        log_warn "Font directory missing in repo: ${FONT_SRC#"$REPO_ROOT"/}"
        return 0
    fi

    local f changed=false
    for f in "$FONT_SRC"/*; do
        cmp -s "$f" "$FONT_DST/${f##*/}" || { changed=true; break; }
    done
    if [[ "$changed" == false ]]; then
        log_info "Fonts are up to date in $FONT_DST"
        return 0
    fi

    run "Copying fonts to $FONT_DST" $SUDO install -Dm644 -t "$FONT_DST" "$FONT_SRC"/*
    if have fc-cache; then
        run --optional "Refreshing the font cache" $SUDO fc-cache -f "$FONT_DST" || true
    fi
}

install_dotfiles() {
    local cfg="$REPO_ROOT/config"
    case "$SELECTED_SHELL" in
        zsh)
            ensure_dir "$HOME/.cache"
            if [[ ! -e "$HOME/.cache/zshhistory" ]]; then
                if [[ "$DRY_RUN" == true ]]; then
                    log_dry "would create ~/.cache/zshhistory"
                else
                    touch "$HOME/.cache/zshhistory"
                    log_info "Created ~/.cache/zshhistory"
                fi
            fi
            copy_config "$cfg/zsh/.zshrc"    "$HOME/.zshrc"
            copy_config "$cfg/zsh/.p10k.zsh" "$HOME/.p10k.zsh"
            copy_config "$cfg/zsh/.aliasrc"  "$(shell_alias_file zsh)" ;;
        bash)
            copy_config "$cfg/bash/.bashrc"      "$HOME/.bashrc"
            copy_config "$cfg/bash/.bash_aliases" "$(shell_alias_file bash)" ;;
        fish)
            copy_config "$cfg/fish/config.fish"  "$CONFIG_HOME/fish/config.fish"
            copy_config "$cfg/fish/aliases.fish" "$(shell_alias_file fish)" ;;
        nushell)
            copy_config "$cfg/nushell/env.nu"     "$CONFIG_HOME/nushell/env.nu"
            copy_config "$cfg/nushell/config.nu"  "$CONFIG_HOME/nushell/config.nu"
            copy_config "$cfg/nushell/aliases.nu" "$(shell_alias_file nushell)" ;;
        *)  die "Unknown shell: $SELECTED_SHELL" ;;
    esac
    if [[ "$SELECTED_SHELL" != zsh ]]; then
        # Starship always reads ~/.config, whatever XDG_CONFIG_HOME says
        copy_config "$cfg/starship/starship.toml" "$HOME/.config/starship.toml"
    fi
}

install_gtk_theme() {
    copy_config_dir "$REPO_ROOT/config/zsh/gtk-3.0" "$CONFIG_HOME/gtk-3.0"
    if [[ -d "$HOME/gtk-3.0" ]]; then
        log_info "${DIM}~/gtk-3.0 from older versions of this script is unused by GTK and can be deleted${NC}"
    fi
}

set_login_shell() {
    local user bin shell_path current
    user="$(id -un)"
    bin="$(shell_binary "$SELECTED_SHELL")"
    shell_path="$(command -v "$bin" || true)"

    if [[ -z "$shell_path" ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            log_dry "would make $bin the login shell for $user"
        else
            log_warn "$bin not found on PATH — login shell unchanged"
        fi
        return 0
    fi

    current="$(getent passwd "$user" 2>/dev/null | cut -d: -f7 || true)"
    [[ -n "$current" ]] || current="$(awk -F: -v u="$user" '$1 == u { print $7 }' /etc/passwd)"
    if [[ "$current" == */"$bin" ]]; then
        log_info "Login shell is already $bin ($current)"
        return 0
    fi

    if ! grep -qxF "$shell_path" /etc/shells 2>/dev/null; then
        run "Registering $shell_path in /etc/shells" \
            $SUDO sh -c 'printf "%s\n" "$1" >> /etc/shells' _ "$shell_path"
    fi
    if have chsh; then
        run "Changing login shell to $shell_path" $SUDO chsh -s "$shell_path" "$user"
    else
        run "Changing login shell to $shell_path" $SUDO usermod -s "$shell_path" "$user"
    fi
}

# ------------------------------------------------------------------------------
#  UI building blocks
# ------------------------------------------------------------------------------
ui_clear() { if [[ "$IS_TTY" == true ]]; then printf '\e[H\e[2J\e[3J'; fi; }

# ui_box COLOR LINE... — a rounded box sized to its content
ui_box() {
    local color="$1"; shift
    local w=0 line len
    for line in "$@"; do
        len="$(visible_len "$line")"
        if (( len > w )); then w=$len; fi
    done
    local bar
    bar="$(repeat_char "$G_H" $((w + 4)))"
    printf '  %s%s%s%s%s\n' "$color" "$G_TL" "$bar" "$G_TR" "$NC"
    for line in "$@"; do
        len="$(visible_len "$line")"
        printf '  %s%s%s  %s%*s  %s%s%s\n' "$color" "$G_V" "$NC" "$line" $((w - len)) "" "$color" "$G_V" "$NC"
    done
    printf '  %s%s%s%s%s\n' "$color" "$G_BL" "$bar" "$G_BR" "$NC"
}

ui_banner() {
    echo ""
    ui_box "$ACCENT" \
        "${BOLD}${ACCENT}${SCRIPT_NAME}${NC}  ${DIM}v${VERSION}${NC}" \
        "Terminal & shell setup for Linux"
    if [[ "$DRY_RUN" == true ]]; then
        printf '  %sDRY RUN — nothing will be changed%s\n' "$MAGENTA$BOLD" "$NC"
    fi
    echo ""
}

# ui_screen "Breadcrumb" — clear the screen and draw the banner (wizard pages)
ui_screen() {
    ui_clear
    ui_banner
    if [[ -n "${1:-}" ]]; then printf '  %s%s%s\n' "$DIM" "$1" "$NC"; fi
}

ui_kv() { printf '    %s%-15s%s %b\n' "$DIM" "$1" "$NC" "$2"; }

ui_step() {
    STEP_NO=$((STEP_NO + 1))
    printf '\n%s[%d/%d]%s %s%s%s\n' "$ACCENT$BOLD" "$STEP_NO" "$STEP_TOTAL" "$NC" "$BOLD" "$1" "$NC"
    _to_log ""
    _to_log "=== [$STEP_NO/$STEP_TOTAL] $1"
}

build_plan() {
    local term_name shell_name shell_step prompt_step dotfiles_step
    term_name="$(terminal_display_name "$SELECTED_TERMINAL")"
    shell_name="$(shell_display_name "$SELECTED_SHELL")"
    case "$SELECTED_SHELL" in
        zsh)
            shell_step="Install zsh, autosuggestions, syntax-highlighting, autojump"
            dotfiles_step="Copy .zshrc, .p10k.zsh and .aliasrc to ~" ;;
        bash)
            shell_step="Install bash-completion, zoxide and ble.sh (suggestions, highlighting)"
            dotfiles_step="Copy .bashrc and .bash_aliases to ~, starship.toml to ~/.config" ;;
        fish)
            shell_step="Install fish and zoxide (suggestions & highlighting are built in)"
            dotfiles_step="Copy config.fish and aliases.fish to ~/.config/fish, starship.toml to ~/.config" ;;
        nushell)
            shell_step="Install Nushell and zoxide (hints & highlighting are built in)"
            dotfiles_step="Copy env.nu, config.nu and aliases.nu to ~/.config/nushell, starship.toml to ~/.config" ;;
    esac
    if [[ "$SELECTED_SHELL" == zsh ]]; then
        prompt_step="Install or update the prompt theme in ~/powerlevel10k"
    else
        prompt_step="Install the Starship prompt (styled like the Powerlevel10k setup)"
    fi

    PLAN=(
        "${term_name}|Install ${term_name} and copy its config"
        "${shell_name} & plugins|${shell_step}"
        "$(shell_prompt_name "$SELECTED_SHELL")|${prompt_step}"
        "Fonts|Install MesloLGS NF & Droid Sans Mono Nerd Fonts system-wide"
        "Dotfiles|${dotfiles_step}"
    )
    if [[ "$INSTALL_GTK" == true ]]; then
        PLAN+=("GTK theme|Copy window decorations & VTE padding to ~/.config/gtk-3.0")
    fi
    PLAN+=("Login shell|Make $(shell_binary "$SELECTED_SHELL") your default shell")
    STEP_TOTAL=${#PLAN[@]}
}

ui_review() {
    build_plan
    local distro
    distro="$(distro_display_name "$DISTRO") ${DIM}· ${PKG_MANAGER}${NC}"
    if [[ "$DISTRO" == "$DETECTED_DISTRO" ]]; then
        distro+=" ${DIM}(detected)${NC}"
    elif [[ "$DETECTED_DISTRO" != unknown ]]; then
        distro+=" ${YELLOW}(this system looks like $(distro_display_name "$DETECTED_DISTRO"))${NC}"
    fi

    printf '\n  %sSummary%s\n' "$BOLD" "$NC"
    ui_kv "Terminal" "$(terminal_display_name "$SELECTED_TERMINAL")"
    ui_kv "Shell" "$(shell_display_name "$SELECTED_SHELL") ${DIM}· $(shell_prompt_name "$SELECTED_SHELL") prompt${NC}"
    ui_kv "Distro" "$distro"
    if [[ $EUID -eq 0 && -n "${SUDO_USER:-}" ]]; then
        ui_kv "User" "${YELLOW}root via sudo — files go to ${HOME}, not ~${SUDO_USER}${NC}"
    else
        ui_kv "User" "$(id -un) ${DIM}(${HOME})${NC}"
    fi
    ui_kv "Existing files" "$(conflict_mode_label)"
    ui_kv "GTK theme" "$([[ "$INSTALL_GTK" == true ]] && echo on || echo "${DIM}off${NC}")"

    printf '\n  %sPlan%s\n' "$BOLD" "$NC"
    local i
    for i in "${!PLAN[@]}"; do
        printf '    %s%d.%s %s\n' "$ACCENT" $((i + 1)) "$NC" "${PLAN[$i]#*|}"
    done
}

# ------------------------------------------------------------------------------
#  Arrow-key interactive menu
# ------------------------------------------------------------------------------
# Reads a single keypress into KEY, decoding arrow/Home/End escape sequences.
read_key() {
    local k1="" k2="" k3="" k4=""
    KEY=""
    IFS= read -rsn1 k1 || true
    case "$k1" in
        $'\e')
            IFS= read -rsn1 -t 0.05 k2 || true
            if [[ "$k2" == '[' || "$k2" == 'O' ]]; then
                IFS= read -rsn1 -t 0.05 k3 || true
                if [[ "$k3" =~ [0-9] ]]; then
                    IFS= read -rsn1 -t 0.05 k4 || true   # trailing '~'
                fi
                case "$k3" in
                    A) KEY="up" ;;   B) KEY="down" ;;
                    C) KEY="right" ;; D) KEY="left" ;;
                    H|1|7) KEY="home" ;;
                    F|4|8) KEY="end" ;;
                    *) KEY="other" ;;
                esac
            else
                KEY="esc"
            fi ;;
        ''|$'\n'|$'\r') KEY="enter" ;;
        ' ')            KEY="space" ;;
        $'\t')          KEY="down" ;;
        *)              KEY="$k1" ;;
    esac
}

# choose_option [-i START_INDEX] TITLE OPTION...
#   OPTION is "Label" or "Label|dim hint". Sets SELECTED (label) and
#   SELECTED_INDEX. Returns 0 on selection, 255 on q / Esc.
choose_option() {
    local cur=0
    if [[ "$1" == -i ]]; then cur="$2"; shift 2; fi
    local title="$1"; shift

    local labels=() hints=() opt label_w=0 i
    for opt in "$@"; do
        labels+=("${opt%%|*}")
        if [[ "$opt" == *"|"* ]]; then hints+=("${opt#*|}"); else hints+=(""); fi
        if (( ${#labels[-1]} > label_w )); then label_w=${#labels[-1]}; fi
    done
    local count=${#labels[@]}
    (( cur >= 0 && cur < count )) || cur=0

    # Keep hints from wrapping (a wrapped line would break the redraw)
    local max_hint=$(( $(term_cols) - label_w - 10 ))

    printf '\n  %b\n\n' "$title"
    ui_cursor_hide
    while true; do
        for i in "${!labels[@]}"; do
            local hint="${hints[$i]}"
            if (( max_hint < 4 )); then hint=""
            elif (( ${#hint} > max_hint )); then hint="${hint:0:max_hint-1}…"; fi
            if (( i == cur )); then
                printf '\r\e[2K  %s %-*s%s  %s\n' "${ACCENT}${BOLD}${G_PTR}" "$label_w" "${labels[$i]}" "$NC" "${hint:+${DIM}${hint}${NC}}"
            else
                printf '\r\e[2K    %-*s  %s\n' "$label_w" "${labels[$i]}" "${hint:+${DIM}${hint}${NC}}"
            fi
        done
        printf '\r\e[2K\n\r\e[2K  %s↑↓ move · enter select · 1-%d jump · q %s%s' \
            "$DIM" "$((count < 9 ? count : 9))" "$( [[ "${labels[-1]}" == Back ]] && echo back || echo quit )" "$NC"

        read_key
        case "$KEY" in
            up|k|K)      cur=$(( (cur - 1 + count) % count )) ;;
            down|j|J)    cur=$(( (cur + 1) % count )) ;;
            home|g)      cur=0 ;;
            end|G)       cur=$((count - 1)) ;;
            [1-9])       if (( KEY <= count )); then cur=$((KEY - 1)); break; fi ;;
            enter|space) break ;;
            q|Q|esc)
                printf '\n'
                ui_cursor_show
                return 255 ;;
        esac
        printf '\r\e[%dA' $((count + 1))
    done

    printf '\n'
    ui_cursor_show
    SELECTED="${labels[$cur]}"
    SELECTED_INDEX=$cur
    return 0
}

# ------------------------------------------------------------------------------
#  Interactive wizard
# ------------------------------------------------------------------------------
goodbye() {
    printf '\n  Nothing was changed. Goodbye!\n\n'
    exit 0
}

# Terminal picker. LAST_LABEL is "Quit" (first page, the default) or "Back"
# (from the review screen). Returns 1 on it / q.
select_terminal() {
    local last="${1:-Quit}" options=() t start=0 hint
    for t in "${TERMINALS[@]}"; do
        hint="$(terminal_description "$t")"
        if have "$(terminal_binary "$t")"; then hint+=" · installed"; fi
        options+=("$(terminal_display_name "$t")|$hint")
        if [[ "$t" == "$SELECTED_TERMINAL" ]]; then start=$(( ${#options[@]} - 1 )); fi
    done
    options+=("$last")

    ui_screen "Step 1 of 3 · Terminal"
    choose_option -i "$start" "${BOLD}Which terminal do you want to set up?${NC}" "${options[@]}" || return 1
    (( SELECTED_INDEX < ${#TERMINALS[@]} )) || return 1
    SELECTED_TERMINAL="${TERMINALS[$SELECTED_INDEX]}"
}

# Shell picker. Returns 1 on Back / q.
select_shell() {
    local options=() s start=0 hint
    for s in "${SHELLS[@]}"; do
        hint="$(shell_description "$s")"
        if have "$(shell_binary "$s")"; then hint+=" · installed"; fi
        options+=("$(shell_display_name "$s")|$hint")
        if [[ "$s" == "$SELECTED_SHELL" ]]; then start=$(( ${#options[@]} - 1 )); fi
    done
    options+=("Back")

    ui_screen "Step 2 of 3 · Shell"
    choose_option -i "$start" "${BOLD}Which shell do you want to set up?${NC}" "${options[@]}" || return 1
    (( SELECTED_INDEX < ${#SHELLS[@]} )) || return 1
    SELECTED_SHELL="${SHELLS[$SELECTED_INDEX]}"
}

# Distro picker. Returns 1 on Back / q.
select_distro() {
    local options=() d start=0 hint
    for d in "${DISTROS[@]}"; do
        hint="$(distro_description "$d")"
        if [[ "$d" == "$DETECTED_DISTRO" ]]; then hint+=" · detected"; fi
        options+=("$(distro_display_name "$d")|$hint")
        if [[ "$d" == "$DISTRO" ]]; then start=$(( ${#options[@]} - 1 )); fi
    done
    options+=("Back")

    ui_screen "Distribution"
    choose_option -i "$start" "${BOLD}Which distro family is this system?${NC}" "${options[@]}" || return 1
    (( SELECTED_INDEX < ${#DISTROS[@]} )) || return 1
    set_distro "${DISTROS[$SELECTED_INDEX]}"
}

# Review screen with toggles. Returns 0 to start; Quit exits.
review_menu() {
    local cur=0
    while true; do
        ui_screen "Step 3 of 3 · Review"
        ui_review
        local go="Start installation"
        [[ "$DRY_RUN" == true ]] && go="Start dry run"
        local options=(
            "$go|run the plan above"
            "Change terminal"
            "Change shell"
            "Change distro"
            "Existing files: $(conflict_mode_label)|enter to cycle"
            "GTK theme: $([[ "$INSTALL_GTK" == true ]] && echo on || echo off)|window decorations + VTE padding (replaces gtk-3.0/settings.ini)"
            "Quit"
        )
        choose_option -i "$cur" "${BOLD}Ready?${NC}" "${options[@]}" || goodbye
        cur=$SELECTED_INDEX
        case "$SELECTED_INDEX" in
            0) return 0 ;;
            1) select_terminal Back || true ;;
            2) select_shell || true ;;
            3) select_distro || true ;;
            4) case "$CONFLICT_MODE" in
                   ask)       CONFLICT_MODE="overwrite" ;;
                   overwrite) CONFLICT_MODE="keep" ;;
                   *)         CONFLICT_MODE="ask" ;;
               esac ;;
            5) [[ "$INSTALL_GTK" == true ]] && INSTALL_GTK=false || INSTALL_GTK=true ;;
            6) goodbye ;;
        esac
    done
}

# Pages: terminal → shell → review. A page already answered on the command
# line (-t, -s) is skipped; Back on the shell page returns to the terminals.
run_wizard() {
    [[ -t 0 ]] || die "Interactive mode needs a terminal on stdin. Use -y -t <terminal> instead."

    if [[ "$DISTRO" == unknown ]]; then
        select_distro || goodbye
    fi

    local page=terminal ask_shell=true
    if [[ -n "$SELECTED_SHELL" ]]; then ask_shell=false; fi
    if [[ -n "$SELECTED_TERMINAL" ]]; then page=shell; fi
    while [[ "$page" != review ]]; do
        case "$page" in
            terminal)
                select_terminal || goodbye
                page=shell ;;
            shell)
                if [[ "$ask_shell" != true ]] || select_shell; then
                    page=review
                else
                    page=terminal
                fi ;;
        esac
    done
    review_menu
}

# ------------------------------------------------------------------------------
#  Installation runner
# ------------------------------------------------------------------------------
# Tools the selected shell's aliases switch to when installed. Nushell keeps
# its own structured ls, du and find, so it doesn't use lsd, duf or fd.
alias_tools() {
    case "$SELECTED_SHELL" in
        nushell) echo "bat rg fzf btm curlie ncdu" ;;
        *)       echo "bat lsd rg fd fzf btm duf curlie ncdu" ;;
    esac
}

missing_alias_tools() {
    local missing=() tools=() t
    read -ra tools <<<"$(alias_tools)"
    for t in "${tools[@]}"; do
        case "$t" in
            bat) have bat || have batcat || missing+=("$t") ;;
            fd)  have fd  || have fdfind || missing+=("$t") ;;
            *)   have "$t" || missing+=("$t") ;;
        esac
    done
    echo "${missing[*]}"
}

ui_finish() {
    local secs=$((SECONDS - INSTALL_START)) term_name shell_name shell_bin missing title color
    term_name="$(terminal_display_name "$SELECTED_TERMINAL")"
    shell_name="$(shell_display_name "$SELECTED_SHELL")"
    shell_bin="$(shell_binary "$SELECTED_SHELL")"
    missing="$(missing_alias_tools)"

    if [[ "$DRY_RUN" == true ]]; then
        title="Dry run complete — nothing was changed"; color="$MAGENTA"
    elif (( ${#WARNINGS[@]} )); then
        title="Done with ${#WARNINGS[@]} warning(s)"; color="$YELLOW"
    else
        title="All done!"; color="$GREEN"
    fi

    echo ""
    ui_box "$color" \
        "${BOLD}${color}${title}${NC}" \
        "${term_name} + ${shell_name} on $(distro_display_name "$DISTRO") ${DIM}in $((secs / 60))m $((secs % 60))s${NC}"

    if (( ${#WARNINGS[@]} )); then
        printf '\n  %sWarnings%s\n' "$BOLD" "$NC"
        local w
        for w in "${WARNINGS[@]}"; do printf '    %s %s\n' "${YELLOW}${G_WARN}${NC}" "$w"; done
    fi
    if (( ${#BACKUPS[@]} )); then
        printf '\n  %sBackups%s %s(restore by renaming)%s\n' "$BOLD" "$NC" "$DIM" "$NC"
        local b
        for b in "${BACKUPS[@]}"; do printf '    %s\n' "$(tilde "$b")"; done
    fi

    printf '\n  %sNext steps%s\n' "$BOLD" "$NC"
    printf '    %s Open %s, or run %sexec %s%s in this one\n' "$ACCENT$G_STEP$NC" "$term_name" "$BOLD" "$shell_bin" "$NC"
    if [[ "$SELECTED_SHELL" == zsh ]]; then
        printf '    %s Run %sp10k configure%s to restyle the prompt\n' "$ACCENT$G_STEP$NC" "$BOLD" "$NC"
    else
        printf '    %s Edit %s~/.config/starship.toml%s to restyle the prompt\n' "$ACCENT$G_STEP$NC" "$BOLD" "$NC"
        printf '    %s Jump to directories you use often with %sj <name>%s (zoxide)\n' "$ACCENT$G_STEP$NC" "$BOLD" "$NC"
    fi
    if [[ -n "$missing" ]]; then
        printf '    %s Optional tools used by %s: %s%s%s\n' "$ACCENT$G_STEP$NC" \
            "$(tilde "$(shell_alias_file "$SELECTED_SHELL")")" "$DIM" "$missing" "$NC"
    fi
    if [[ "$LOG_FILE" != /dev/null ]]; then
        printf '\n  %sLog: %s%s\n' "$DIM" "$(tilde "$LOG_FILE")" "$NC"
    fi
    echo ""
}

run_installation() {
    build_plan
    STEP_NO=0
    INSTALL_START=$SECONDS

    local term_name
    term_name="$(terminal_display_name "$SELECTED_TERMINAL")"

    ui_step "$term_name"
    case "$SELECTED_TERMINAL" in
        terminator) install_terminator ;;
        alacritty)  install_alacritty ;;
        kitty)      install_kitty ;;
        xfce)       install_xfce ;;
        *)          die "Unknown terminal: $SELECTED_TERMINAL" ;;
    esac

    ui_step "$(shell_display_name "$SELECTED_SHELL") & plugins"
    case "$SELECTED_SHELL" in
        zsh)     install_zsh ;;
        bash)    install_bash ;;
        fish)    install_fish ;;
        nushell) install_nushell ;;
        *)       die "Unknown shell: $SELECTED_SHELL" ;;
    esac

    ui_step "$(shell_prompt_name "$SELECTED_SHELL")"
    if [[ "$SELECTED_SHELL" == zsh ]]; then install_p10k; else install_starship; fi

    ui_step "Fonts";          install_fonts
    ui_step "Dotfiles";       install_dotfiles
    if [[ "$INSTALL_GTK" == true ]]; then
        ui_step "GTK theme";  install_gtk_theme
    fi
    ui_step "Login shell";    set_login_shell

    ui_finish
}

init_log() {
    [[ "$DRY_RUN" == true ]] && return 0
    mkdir -p "$CACHE_DIR"
    LOG_FILE="$CACHE_DIR/install-${RUN_TS}.log"
    {
        echo "${SCRIPT_NAME} v${VERSION} — $(date)"
        echo "terminal=${SELECTED_TERMINAL} shell=${SELECTED_SHELL} distro=${DISTRO} pkg=${PKG_MANAGER} conflicts=${CONFLICT_MODE} gtk=${INSTALL_GTK}"
    } >"$LOG_FILE"
    # Keep only the 10 most recent logs
    find "$CACHE_DIR" -maxdepth 1 -name 'install-*.log' -printf '%T@ %p\n' 2>/dev/null \
        | sort -rn | tail -n +11 | cut -d' ' -f2- | xargs -r rm -f -- || true
}

# ------------------------------------------------------------------------------
#  Main
# ------------------------------------------------------------------------------
main() {
    setup_ui
    parse_args "$@"

    # -y keeps its historical meaning of "overwrite"; interactive defaults to asking.
    if [[ -z "$CONFLICT_MODE" ]]; then
        [[ "$NON_INTERACTIVE" == true ]] && CONFLICT_MODE="overwrite" || CONFLICT_MODE="ask"
    fi
    if [[ "$NON_INTERACTIVE" == true && -z "$SELECTED_TERMINAL" ]]; then
        die "-y needs a terminal: add -t terminator|alacritty|kitty|xfce"
    fi

    DETECTED_DISTRO="$(detect_distro)"
    set_distro "${SELECTED_DISTRO:-$DETECTED_DISTRO}"

    require_root_or_sudo

    if [[ "$NON_INTERACTIVE" == true ]]; then
        [[ "$DISTRO" != unknown ]] || die "Could not detect your distro. Use --distro (${DISTROS[*]})."
        SELECTED_SHELL="${SELECTED_SHELL:-zsh}"
    else
        run_wizard
        ui_clear
    fi
    ui_banner
    ui_review

    check_package_manager
    init_log
    INSTALL_STARTED=true

    printf '\n%s%s%s\n' "$BOLD" "Preparing" "$NC"
    sudo_init
    check_internet
    check_requirements

    run_installation
}

# Only run when executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
