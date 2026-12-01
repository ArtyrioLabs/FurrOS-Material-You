#!/usr/bin/env bash
# FurrOS Material You — Automated Installer for Arch-based Systems
# Installs dependencies, backs up existing configs, deploys matugen templates & Expressive presets.

set -euo pipefail

# --- Logging Helpers ---
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly MAGENTA='\033[0;35m'
readonly NC='\033[0m'

log_info()  { printf "${BLUE}[INFO]${NC} %s\n" "$*"; }
log_ok()    { printf "${GREEN}[OK]${NC} %s\n" "$*"; }
log_warn()  { printf "${YELLOW}[WARN]${NC} %s\n" "$*"; }
log_err()   { printf "${RED}[ERROR]${NC} %s\n" "$*" >&2; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="${HOME}/.config/furros-material-you-backup-$(date +%Y%m%d-%H%M%S)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
LOCAL_BIN="${HOME}/.local/bin"

printf "${MAGENTA}==> FurrOS-Material-You Installer${NC}\n"

# --- 1. Verify Arch Linux / pacman ---
if ! command -v pacman >/dev/null 2>&1; then
    log_err "This installer targets Arch-based distributions (FurrOS, Arch, EndeavourOS, CachyOS). 'pacman' was not found."
    exit 1
fi

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    log_err "Do not run install.sh as root. Run as your normal user; sudo will be requested for package installation."
    exit 1
fi

# --- 2. Detect AUR Helper ---
AUR_HELPER=""
if command -v paru >/dev/null 2>&1; then
    AUR_HELPER="paru"
elif command -v yay >/dev/null 2>&1; then
    AUR_HELPER="yay"
fi

if [[ -n "$AUR_HELPER" ]]; then
    log_ok "Detected AUR helper: $AUR_HELPER"
else
    log_warn "No AUR helper (paru/yay) detected. AUR packages like matugen-bin or kde-material-you-colors may require manual installation if not in official repos."
fi

install_pkg() {
    local pkg="$1"
    if pacman -Qi "$pkg" >/dev/null 2>&1; then
        log_ok "Package already installed: $pkg"
        return 0
    fi

    if pacman -Si "$pkg" >/dev/null 2>&1; then
        log_info "Installing official repo package: $pkg"
        sudo pacman -S --needed --noconfirm "$pkg"
    elif [[ -n "$AUR_HELPER" ]]; then
        log_info "Installing AUR package via $AUR_HELPER: $pkg"
        "$AUR_HELPER" -S --needed --noconfirm "$pkg"
    else
        log_warn "Skipping '$pkg': not in official repos and no AUR helper available."
        return 0
    fi
}

# --- 3. Detect Active Desktop Environment / Compositor ---
DESKTOP="${XDG_CURRENT_DESKTOP:-unknown}"
DESKTOP_LOWER="${DESKTOP,,}"
log_info "Detected XDG_CURRENT_DESKTOP: $DESKTOP"

# --- 4. Install Required Packages ---
log_info "Installing core packages..."
install_pkg "jq"
install_pkg "adw-gtk-theme"
install_pkg "python-pillow"
install_pkg "nodejs"
install_pkg "npm"

# Prefer matugen from official repos if available, otherwise matugen-bin
if pacman -Si matugen >/dev/null 2>&1 || pacman -Qi matugen >/dev/null 2>&1; then
    install_pkg "matugen"
else
    install_pkg "matugen-bin"
fi

case "$DESKTOP_LOWER" in
    *hyprland*|*niri*|*sway*)
        log_info "Installing Wayland / Hyprland dependencies..."
        install_pkg "inotify-tools"
        if pacman -Si awww >/dev/null 2>&1 || pacman -Qi awww >/dev/null 2>&1; then
            install_pkg "awww"
        else
            install_pkg "swww"
        fi
        ;;
    *kde*|*plasma*)
        log_info "Installing KDE Plasma 6 Material You dependencies..."
        install_pkg "python-materialyoucolor"
        install_pkg "kde-material-you-colors"
        ;;
    *gnome*)
        log_info "GNOME detected — dconf & libadwaita overrides will be used."
        ;;
    *xfce*)
        log_info "XFCE detected — installing feh fallback."
        install_pkg "feh"
        ;;
    *)
        log_warn "Desktop '$DESKTOP' not explicitly matched; core matugen + GTK support installed."
        ;;
esac

# --- 5. Backup Existing Configurations ---
backup_if_exists() {
    local target="$1"
    if [[ -e "$target" || -L "$target" ]]; then
        mkdir -p "$BACKUP_DIR"
        local rel="${target#"$HOME"/}"
        local dest="${BACKUP_DIR}/${rel}"
        mkdir -p "$(dirname "$dest")"
        cp -a "$target" "$dest"
        log_info "Backed up $target -> $dest"
    fi
}

log_info "Checking for existing configurations to back up..."
backup_if_exists "${CONFIG_HOME}/matugen"
backup_if_exists "${CONFIG_HOME}/gtk-3.0/gtk.css"
backup_if_exists "${CONFIG_HOME}/gtk-4.0/gtk.css"
backup_if_exists "${CONFIG_HOME}/waybar/colors.css"
backup_if_exists "${CONFIG_HOME}/hypr/colors.conf"

# --- 6. Deploy Matugen Config & Templates ---
log_info "Deploying matugen configuration and templates to ${CONFIG_HOME}/matugen/..."
mkdir -p "${CONFIG_HOME}/matugen/templates"
mkdir -p "${CONFIG_HOME}/gtk-3.0" "${CONFIG_HOME}/gtk-4.0" \
         "${CONFIG_HOME}/waybar" "${CONFIG_HOME}/hypr" \
         "${CONFIG_HOME}/kitty" "${CONFIG_HOME}/alacritty" \
         "${CONFIG_HOME}/fuzzel" "${CONFIG_HOME}/rofi" \
         "${HOME}/.local/share/color-schemes" \
         "${HOME}/.local/share/konsole" \
         "${HOME}/.cache/furros-theme"

cp -f "${SCRIPT_DIR}/config/matugen/config.toml" "${CONFIG_HOME}/matugen/config.toml"
cp -f "${SCRIPT_DIR}/config/matugen/templates/"* "${CONFIG_HOME}/matugen/templates/"
log_ok "Matugen templates installed."

# --- 7. Deploy Material 3 Expressive Presets ---
if [[ "$DESKTOP_LOWER" == *hyprland* || -d "${CONFIG_HOME}/hypr" ]]; then
    backup_if_exists "${CONFIG_HOME}/hypr/expressive.conf"
    cp -f "${SCRIPT_DIR}/presets/expressive/expressive.conf" "${CONFIG_HOME}/hypr/expressive.conf"
    log_ok "Installed Hyprland Expressive preset -> ${CONFIG_HOME}/hypr/expressive.conf"
fi

if [[ "$DESKTOP_LOWER" == *hyprland* || "$DESKTOP_LOWER" == *niri* || "$DESKTOP_LOWER" == *sway* || -d "${CONFIG_HOME}/waybar" ]]; then
    if [[ ! -f "${CONFIG_HOME}/waybar/style.css" ]]; then
        cp -f "${SCRIPT_DIR}/presets/expressive/style.css" "${CONFIG_HOME}/waybar/style.css"
        log_ok "Installed Waybar Expressive preset -> ${CONFIG_HOME}/waybar/style.css"
    else
        cp -f "${SCRIPT_DIR}/presets/expressive/style.css" "${CONFIG_HOME}/waybar/style.expressive.css"
        log_info "Existing Waybar style.css preserved; Expressive preset saved as ${CONFIG_HOME}/waybar/style.expressive.css"
    fi
fi

# --- 8. Install CLI Wrappers & Google Monet Engine ---
MONET_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/furros-material-you/monet"
mkdir -p "$LOCAL_BIN" "$MONET_DIR"
cp -f "${SCRIPT_DIR}/monet/package.json" "${MONET_DIR}/package.json"
cp -f "${SCRIPT_DIR}/monet/monet-engine.mjs" "${MONET_DIR}/monet-engine.mjs"
if command -v npm >/dev/null 2>&1; then
    log_info "Installing Google @material/material-color-utilities into ${MONET_DIR}..."
    (cd "$MONET_DIR" && npm install --no-audit --no-fund >/dev/null 2>&1) \
        && log_ok "Installed Google @material/material-color-utilities." \
        || log_warn "npm install failed; run 'npm install' inside ${MONET_DIR} manually."
fi
cp -f "${SCRIPT_DIR}/bin/furros-theme" "${LOCAL_BIN}/furros-theme"
cp -f "${SCRIPT_DIR}/bin/furros-monet-analyze" "${LOCAL_BIN}/furros-monet-analyze"
chmod +x "${LOCAL_BIN}/furros-theme" "${LOCAL_BIN}/furros-monet-analyze"
log_ok "Installed CLI tools -> ${LOCAL_BIN}/furros-theme, ${LOCAL_BIN}/furros-monet-analyze"

# --- 8a. Ensure Kitty includes generated colors.conf ---
if [[ -f "${CONFIG_HOME}/kitty/kitty.conf" ]] && ! grep -qE '^\s*include\s+colors\.conf\b' "${CONFIG_HOME}/kitty/kitty.conf"; then
    printf '\n# FurrOS Material You dynamic colors\ninclude colors.conf\n' >> "${CONFIG_HOME}/kitty/kitty.conf"
    log_ok "Enabled dynamic colors in ${CONFIG_HOME}/kitty/kitty.conf"
fi

# --- 8b. Auto re-theme on wallpaper change (GNOME / DMS) ---
if { [[ "$DESKTOP_LOWER" == *gnome* ]] || command -v dms >/dev/null 2>&1; } && command -v systemctl >/dev/null 2>&1; then
    mkdir -p "${CONFIG_HOME}/systemd/user"
    cp -f "${SCRIPT_DIR}/config/systemd/furros-theme-watch.service" "${CONFIG_HOME}/systemd/user/"
    systemctl --user daemon-reload
    if systemctl --user enable --now furros-theme-watch.service >/dev/null 2>&1; then
        log_ok "Auto-theming enabled: accent follows your wallpaper (furros-theme-watch.service)."
    else
        log_warn "Could not enable furros-theme-watch.service; run: systemctl --user enable --now furros-theme-watch.service"
    fi
fi

# Ensure ~/.local/bin is in PATH for bash/zsh/fish
ensure_path_in_rc() {
    local rc_file="$1"
    local export_line='export PATH="$HOME/.local/bin:$PATH"'
    if [[ -f "$rc_file" ]] && ! grep -qF '.local/bin' "$rc_file"; then
        printf '\n# Added by FurrOS-Material-You\n%s\n' "$export_line" >> "$rc_file"
        log_info "Added ~/.local/bin to PATH in $rc_file"
    fi
}

if [[ ":${PATH}:" != *":${LOCAL_BIN}:"* ]]; then
    ensure_path_in_rc "${HOME}/.bashrc"
    ensure_path_in_rc "${HOME}/.zshrc"
    if [[ -f "${CONFIG_HOME}/fish/config.fish" ]] && ! grep -qF '.local/bin' "${CONFIG_HOME}/fish/config.fish"; then
        printf '\n# Added by FurrOS-Material-You\nfish_add_path $HOME/.local/bin\n' >> "${CONFIG_HOME}/fish/config.fish"
        log_info "Added ~/.local/bin to PATH in fish config"
    fi
    log_warn "~/.local/bin was not in your current PATH. Restart your shell or run: export PATH=\"\$HOME/.local/bin:\$PATH\""
fi

printf "\n${GREEN}Installation complete!${NC}\n"
printf "Run: ${MAGENTA}furros-theme /path/to/wallpaper.jpg${NC}\n"
