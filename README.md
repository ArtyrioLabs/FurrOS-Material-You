# FurrOS-Material-You

## Installation / Установка

```bash
git clone https://github.com/ArtyrioLabs/FurrOS-Material-You.git && cd FurrOS-Material-You && chmod +x install.sh bin/furros-theme && ./install.sh
```

```bash
furros-theme /path/to/wallpaper.jpg [--mode dark|light] [--scheme tonal-spot|expressive|vibrant]
```

---

## Environment Setup / Настройка окружений

### Hyprland / Wayland (Niri, Sway)
- `~/.config/hypr/hyprland.conf`:
  ```ini
  source = ~/.config/hypr/expressive.conf
  ```
- `~/.config/kitty/kitty.conf`:
  ```ini
  include colors.conf
  ```
- `~/.config/alacritty/alacritty.toml`:
  ```toml
  general.import = ["~/.config/alacritty/colors.toml"]
  ```
- Waybar: использует `~/.config/waybar/style.css` и `~/.config/waybar/colors.css` (перезагружается через `SIGUSR2`).
- Fuzzel / Rofi: конфиги генерируются в `~/.config/fuzzel/fuzzel.ini` и `~/.config/rofi/colors.rasi`.

### GTK3 & GTK4 (`libadwaita`)
- `install.sh` ставит `adw-gtk-theme`; `furros-theme` автоматически обновляет `~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-4.0/gtk.css` и применяет `adw-gtk3` / `adw-gtk3-dark` через `gsettings`.

### KDE Plasma 6
- `install.sh` ставит `python-materialyoucolor` и `kde-material-you-colors`.
- `furros-theme` применяет обои через `plasma-apply-wallpaperimage` и запускает `kde-material-you-colors` для перекрашивания Plasma и Qt.

### GNOME
- `furros-theme` обновляет обои, `color-scheme` и `gtk-theme` (`adw-gtk3` / `adw-gtk3-dark`) через `gsettings`, а также применяет CSS-переопределения в `~/.config/gtk-4.0/gtk.css`.

### XFCE / X11
- `install.sh` ставит `feh`; `furros-theme` обновляет обои через `xfconf-query` или `feh` и применяет GTK-тему.
