# fedora_kde_dots

An opinionated setup script for Fedora KDE Plasma 45. It was built on a Framework 13 and works on AMD and Intel.
It is idempotent, so you can re-run it any time to pick up changes.

## Quick start (fresh Fedora KDE 45 install)

```sh
sudo dnf install -y git
git clone https://github.com/etmartinkazoo/fedora_kde_dots.git ~/.config/dotfiles
cd ~/.config/dotfiles
./setup.sh
```

Clone to a permanent location: your dotfiles are symlinked into the clone, so don't delete or move it afterwards.
Run the script as your normal user, not with sudo; it asks for your password when needed.
It is interactive in a few places: it asks for your git name and email, Tailscale prints a login URL, and the fingerprint module asks you to enroll a finger.
When it finishes, log out and back in (or reboot) so that the keyboard, shortcut, group and session changes take effect.

```sh
./setup.sh --list           # module names, in run order
./setup.sh kde firefox      # run only some modules
```

## What it changes (read before running)

Each module in `modules/` handles one concern. The module names are the ones `./setup.sh --list` prints.

| Module | What it does |
|---|---|
| `git` | Creates `~/.gitconfig`, asking for your name and email |
| `packages` | Runs a full `dnf upgrade`. Installs CLI tools, Neovim, snapper, stow and gh. **Removes** the Firefox RPM (the Flatpak replaces it), Konsole, KWrite, LibreOffice, KDE PIM/Akonadi, Discover, KDE Connect, games, abrt and `openssh-server`, and disables ModemManager |
| `system` | Sets a strict firewall zone (inbound DHCPv6 and mDNS only), **Cloudflare DNS over TLS for everything**, IPv6 privacy addresses, daily automatic dnf and Flatpak updates, and Btrfs snapshots around every dnf transaction |
| `tailscale` | Installs Tailscale with Tailscale SSH and starts a login (this replaces inbound OpenSSH) |
| `rex` | Installs the Rex remote dev server as a systemd user service |
| `docker` | Installs Docker Engine from Docker's repo and adds you to the `docker` group (root-equivalent) |
| `flatpaks` | Installs Kwi (terminal), Firefox, Thunderbird, Slack, Ladybird and ZapFast |
| `dotfiles` | Symlinks `stow/*` into `$HOME` with GNU Stow (bash hooks, Neovim, starship, mise, KWin gaps script, user timers) |
| `apps` | Installs JetBrainsMono Nerd Font, the Bibata cursor, the ChatGPT desktop app, Hex dictation, Antigravity (CLI and app), Herdr and Starship |
| `mise` | Installs node, ruby and rust @latest, plus language servers for Neovim |
| `hex` | Configures Hex: Super+D dictates and the transcript is pasted automatically |
| `thunderbird`, `firefox`, `ladybird` | Hardens the sandbox and privacy settings. Firefox gets Bitwarden, uBlock Origin and DuckDuckGo through enterprise policies |
| `speakers` | Framework 13 Pro (Intel) only: ports the Dolby speaker tuning (see below) |
| `kde` | Papirus icons, Next wallpaper, **Caps Lock and Ctrl swapped**, close-only titlebars, 4 workspaces, no animations, Baloo off, and the shortcuts below |
| `fingerprint` | Enrolls a fingerprint for sudo, login and the lock screen, if a reader is present |

If you don't want a module, run only the ones you want (`./setup.sh git packages kde ...`), or delete that file from your clone.

### Keyboard shortcuts (`kde` module)

| Keys | Action |
|---|---|
| Super+1..4 / Super+Shift+1..4 | Switch to workspace / move window to workspace |
| Super+Enter, Super+Shift+Enter, Super+Alt+Enter | Terminal (Kwi), Firefox, Ladybird |
| Super+E / F / C / S / Space | Thunderbird / Dolphin / ChatGPT / Slack / KRunner |
| Alt+M, Alt+A, Alt+S | Maximize, tile left, tile right (with gaps). New windows open maximized |
| Alt+H / Alt+W / Alt+F / Alt+D | Minimize / close / fullscreen / peek at desktop |

## Layout

| Path | What |
|---|---|
| `setup.sh` | Runs `modules/NN-*.sh` (and `local/NN-*.sh`) in NN order, or the modules you name |
| `lib/common.sh` | Shared helpers: `write_root_file`, `stow_pkg`, CPU vendor detection |
| `modules/` | One concern per file |
| `stow/<pkg>/` | Static dotfiles, symlinked into `$HOME`. Edit them here: they *are* the live config |
| `files/` | Root-owned or larger files that modules install (Firefox policies, snapper hook, system timers), plus Fastmail/Thunderbird mail-sorting rules that no module installs |
| `local/` | **Gitignored.** Your own machine-specific modules (personal hosts, accounts, projects), named `NN-name.sh` like `modules/` and run in the same order |

KDE's own config files, browser and mail profiles and `/etc` files are not stowed, because apps rewrite them or their paths vary. Their modules generate them instead.

The KWin gaps script can open specific apps centered at 75% of the screen instead of maximized:
`kwriteconfig6 --file kwinrc --group Script-maximize-gaps --key ScaledApps app1,app2`
(the values are Wayland app_ids).

## Framework 13 Pro (Intel) speakers

The 13 Pro's speakers are tuned by Dolby on Windows and sound thin on Linux without that tuning.
The `speakers` module ports the tuning to a PipeWire filter-chain using [speaker-tuning-to-easyeffects](https://github.com/antoinecellerier/speaker-tuning-to-easyeffects) (pinned commit, run with `--enable virtual-bass`), following [this guide](https://www.reddit.com/r/framework/comments/1xxgcxz/greatly_improve_fw13_pro_sound_quality_on_linux/).

1. From Framework's support site, download the *Framework Laptop 13 Intel Core Ultra Series 3* Windows driver bundle (`Framework_Laptop_13_Intel_Core_Ultra_Series3_driver_bundle_*.exe`) into `~/Downloads`.
2. Run `./setup.sh speakers`.

- The EQ is generated on your machine and never committed, because it is derived from Dolby's files.
  The output goes to `~/.config/pipewire/pipewire.conf.d/Dolby_*.conf` (and `.irs`).
- It applies only to the internal speakers; headphones, HDMI, Bluetooth and USB audio bypass it.
- The module skips itself on AMD machines and when the bundle is missing. It regenerates the EQ only when the bundle, the pinned commit or the options change.
- Don't also run EasyEffects on the speakers, or the audio is processed twice.
- To undo: `python3 ~/.local/share/speaker-tuning-to-easyeffects/dolby_to_pipewire.py --uninstall`

TODO on the 13 Pro: redo `51-framework-audio.conf` (in the `wireplumber` stow package). Its Mic1/Mic2 profile and node names come from the AMD (ALC285) machine and probably differ on the 13 Pro.
