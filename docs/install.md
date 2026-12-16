# Caelestia Fork Installation

This repository brings together in a single monorepo:

* Caelestia **dotfiles** (Hyprland, fish, foot, fastfetch, btop, Firefox, etc.);
* **caelestia-shell** source code in [`shell/`](shell/);
* a unified installer, [`install.sh`](install.sh), designed for a clean **CachyOS without a graphical environment** installation, running from a TTY.

The `caelestia` CLI is built from this fork's repository ([`mora1ss/cli`](https://github.com/mora1ss/cli)) through the local `packages/caelestia-cli` PKGBUILD, so upstream releases cannot break this fork.

## Requirements

* Freshly installed CachyOS (or Arch Linux) without a graphical environment;
* Internet access;
* A regular user with `sudo` privileges (the installer **must not** be run as root);
* At least \~5 GiB of free disk space to compile the shell and AUR packages;
* Video/network drivers already configured by CachyOS. The installer does not install drivers or touch Secure Boot.

## Installation

```sh
git clone https://github.com/mora1ss/caelestia.git
cd caelestia
./install.sh
```

The installer will ask which optional components to enable. For a non-interactive installation:

```sh
./install.sh --yes
```

To install all optional components:

```sh
./install.sh --components=all
```

Available optional components: `spotify`, `vscodium`, `vscode`, `zed`, `nvim`, `discord`, `todoist`, `zen`.

## Options

| Option | Description |
| --- | --- |
| `-y`, `--yes` | Skip prompts; use default values. |
| `--components=LIST` | Comma-separated optional components, or `all`/`none`. |
| `--no-greetd` | Do not configure graphical login; session is started manually from TTY. |
| `--aur-shell` | Install `caelestia-shell` from the AUR instead of compiling `./shell`. |
| `--update` | Update the system, rebuild the shell, and redeploy dotfiles. |
| `--dry-run` | Show what would be done without modifying the system. |
| `-h`, `--help` | Show help message. |

## What gets installed

### Packages

* Base: `base-devel`, `git`, `curl`, `jq`, `python`, `paru`;
* Hyprland, XDG portals, `uwsm`, `greetd`, `greetd-tuigreet`;
* Shell dependencies: `quickshell-git`, `caelestia-cli` (local fork PKGBUILD), `libcava`, `qt6-*`, `ddcutil`, `brightnessctl`, `lm_sensors`, `aubio`, `libqalculate`, `power-profiles-daemon`, Material Symbols/Rubik/Cascadia fonts, etc.;
* Tools and apps from the manifest: fish, foot, fastfetch, btop, micro, Ski, starship, Firefox, GTK theme, Papirus, PipeWire, NetworkManager, Bluetooth, clipboard, Noto fonts, etc.;
* AUR extras: `papirus-folders`, `python-materialyoucolor`, `qt6-m3shapes-git`, `darkly-bin`, `qtengine`, `sweet-cursors-git`, etc.;
* Local PKGBUILDs `packages/caelestia-cli`, `packages/caelestia-firefox-theme` and `packages/ski`.

If the system already has another JACK server (for example `jack2`), the installer replaces it with `pipewire-jack` during package installation. The same applies to `pulseaudio` → `pipewire-pulse` and `pipewire-media-session` → `wireplumber`.

Caelestia requires the **git** version of Quickshell. The CachyOS repository ships `noctalia-qs`, which provides `quickshell-git` but is a different fork; therefore, the installer matches packages by exact name and installs `quickshell-git` directly from the AUR (`paru --aur`). If `noctalia-qs` or `quickshell` are installed, they will be replaced.

### Configuration

* Copies dotfiles to `~/.config`, backing up existing files to `~/.caelestia-backups/`;
* Creates `~/.config/caelestia/hypr-vars.lua`, `hypr-user.lua`, and `user-config.fish` if they do not exist;
* Generates the `caelestia` color scheme, applies the default wallpaper, and creates `~/.config/hypr/scheme/current.lua`;
* Sets `fish` as the default shell;
* Enables NetworkManager, Bluetooth, power-profiles-daemon, and PipeWire/WirePlumber;
* Configures passwordless `sudo` strictly for `papirus-folders` and Chromium-based browser theme policies;
* Configures `greetd` + `tuigreet` + `uwsm` to automatically start Hyprland at login.

## First Login

With `greetd`, simply reboot:

```sh
sudo reboot
```

In `tuigreet`, select your user and log in. Hyprland will launch via `uwsm` and the shell will start automatically.

Without `greetd`:

```sh
uwsm start -e -D Hyprland hyprland.desktop
```

Or, if you prefer running without `uwsm`:

```sh
Hyprland
```

## Updating

```sh
cd caelestia
git pull --ff-only
./install.sh --update
```

The `--update` mode:

* Updates system packages;
* Reinstalls/updates manifest and AUR packages;
* Rebuilds the shell from `./shell`;
* Redeploys dotfiles (your files in `~/.config/caelestia/` are preserved);
* Runs component `post_update` hooks.

## Customization

Never edit `~/.config/hypr/` or `~/.config/fish/` directly, as they will be overwritten on updates.

Instead, use:

* `~/.config/caelestia/hypr-vars.lua` for Hyprland variables (default apps, keybinds, blur, gaps, etc.);
* `~/.config/caelestia/hypr-user.lua` for additional Hyprland configuration;
* `~/.config/caelestia/user-config.fish` for additional fish configuration;
* `~/.config/caelestia/shell.json` for the shell;
* `~/.config/caelestia/cli.json` for the CLI.

## Troubleshooting

### Installation stopped on a package conflict

`pacman` with `--noconfirm` answers "no" to conflicts and aborts the transaction. The installer uses `--ask=4` to invert this answer and let pacman remove the conflicting package. If you see something like:

```text
pipewire-jack and jack2 are in conflict. Remove jack2?
```

it is safe to accept: Caelestia uses PipeWire for JACK as well. After accepting, run again:

```sh
./install.sh
```

### Shell build failed

Make sure you have enough disk space and that the Qt/Quickshell packages were installed. As an alternative:

```sh
./install.sh --aur-shell
```

### greetd does not show up

Check:

```sh
systemctl status greetd
cat /etc/greetd/config.toml
```

And make sure `greetd` is enabled and the system boots into graphical target:

```sh
sudo systemctl enable greetd
sudo systemctl set-default graphical.target
```

### Clipboard paste (ydotool) is not working

The keybind to paste the last clipboard item uses `ydotool`, which requires the user daemon:

```sh
systemctl --user enable --now ydotool
```

If it still fails, verify that your user has access to `/dev/uinput` (the `ydotool` package installs a udev rule; a reboot may be required).

### Shell does not start

First, make sure you are using Quickshell git, and not `noctalia-qs` or `quickshell` from the repositories:

```sh
pacman -Q quickshell-git noctalia-qs quickshell
```

If `noctalia-qs` or `quickshell` appears, remove it and let the installer resolve it:

```sh
./install.sh
```

Inside Hyprland, check the log:

```sh
caelestia shell -l
```

And confirm that Quickshell finds the config:

```sh
qs -c caelestia -n
```

### Theme was not applied

Run again inside the Hyprland session:

```sh
caelestia scheme set -n caelestia
```

### I updated and want to check the log

```sh
cat ~/.local/state/caelestia/install.log
```

## Repository Structure

```
caelestia/
├── install.sh              # installer
├── manifest.toml           # dotfile components and packages
├── hypr/ fish/ foot/ ...   # dotfiles
├── packages/               # local CLI, Firefox theme and Ski PKGBUILDs
└── shell/                  # caelestia-shell source code
```

## Credits

All original work belongs to the [Caelestia](https://github.com/caelestia-dots) project:

* [caelestia-dots/caelestia](https://github.com/caelestia-dots/caelestia)
* [caelestia-dots/shell](https://github.com/caelestia-dots/shell)
* [caelestia-dots/cli](https://github.com/caelestia-dots/cli) (forked as [mora1ss/cli](https://github.com/mora1ss/cli))

License: GPL-3.0-only.