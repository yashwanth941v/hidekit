# HideKit

One native macOS app bundle plus my complete custom Karabiner-Elements setup.
Everything installs from this repository: HideKit.app, the Command+H and
Option+Z rules, the 10 custom Karabiner rules, Fn remaps, helper scripts, and
keyboard backlight support.

| Shortcut | Action |
| --- | --- |
| **Command + H** | Hides the frontmost app, even when it is the last visible app. If no other app is visible, Finder becomes the visible fallback app so the hide succeeds. When Finder itself is frontmost, it hides Finder normally if another app is visible; if Finder is the last visible app, it closes all Finder windows via `HideKit hide-all` and leaves Finder as the desktop shell. |
| **Option + Z** | Closes all Finder windows, brings Finder forward, and hides every other app. |

HideKit is not a menu bar app. In the recommended Karabiner-Elements setup it
is not a background app at all: `HideKit.app` is a small signed app bundle whose
native executable is invoked on demand by Karabiner, runs for a few
milliseconds, and exits. No Dock icon, no menu bar item, no idle process.
Command+H calls `HideKit hide-front` directly; Option+Z asks LaunchServices to
run `HideKit hide-all` via `open -g -n -a HideKit.app --args hide-all`, which
lets macOS attribute the Finder Automation request to HideKit itself instead of
to Karabiner's background helper.

For Macs without Karabiner-Elements, the same executable can run as an invisible
accessory app (`LSUIElement`) from a LoginAgent to listen for Option+Z. That
standalone mode has no Dock icon and no menu bar item either, but Command+H
still requires Karabiner.

This repository also contains the custom Karabiner configuration that used to
live in a separate `karabiner-config` repository. That repo is archived; this is
the single source for both HideKit and the full keyboard setup.

## For AI agents

Point your agent at this repo and tell it to install it. Machine-readable
instructions, including the full from-scratch runbook, are in
[`AGENTS.md`](AGENTS.md). The non-interactive path is:

```sh
git clone https://github.com/yashwanth941v/hidekit.git
cd hidekit
./install.sh
./verify.sh
```

`./verify.sh` exits 0 when all automated checks pass. Manual permission prompts
still need a human click the first time.

## What is included

### HideKit Karabiner rules (2)

| Shortcut | What it does |
| --- | --- |
| Command + H | Runs `HideKit hide-front` directly for every app. Finder behavior is handled inside HideKit. |
| Option + Z | Launches `HideKit hide-all` through LaunchServices (`open -g -n -a ... --args hide-all`) so Finder Automation is attributed to HideKit. |

### Custom Karabiner rules (10)

| # | Shortcut | What it does |
| --- | --- | --- |
| 1 | Finder: Command + Q | Sends Command+Option+W to close all Finder windows, waits 0.1 s, then hides Finder when another visible app exists. |
| 2 | Safari: Command + Shift + C | Focuses the address bar, copies the current URL, then presses Escape to leave focus. |
| 3 | Safari: Command + E | Tab Overview (sends Command+Shift+\\). |
| 4 | Safari: Command + S | Toggles the Sidebar (sends Command+Shift+L). |
| 5 | Caps Lock (Hyper) + H/J/K/L | Arrow keys: H = up, J = left, K = right, L = down. |
| 6 | § / ± | Types ` / ~. |
| 7 | Shift + Delete | Forward Delete. |
| 8 | Fn | Tap = Caps Lock, hold = Fn. |
| 9 | Caps Lock | Hyper Key: Command+Control+Option+Shift. |
| 10 | Option + F1 / F2 | Keyboard backlight down / up. Tap steps one level; hold jumps to off / max. |

### Fn function keys

F1 = brightness down, F2 = brightness up, F5 = F17, F7 = F16, F8 = F13,
F9 = F20. Also restores the global notification/menu-bar preferences.

### Scripts

- `scripts/kb-backlight.sh`: keyboard backlight step logic used by the
  Option+F1/F2 rule.
- `scripts/kb-brightness.m`: Objective-C source for the `kb-brightness` binary,
  built locally during install into `~/.config/karabiner/kb-brightness`. Uses
  the private `CoreBrightness` framework for instant backlight changes with no
  fade. Intended for Macs with a built-in keyboard backlight.
- `scripts/toggle-app.sh`: hide an app when it is frontmost, otherwise launch or
  bring it forward. Usage: `toggle-app.sh "/Applications/Some App.app"`.

## Requirements

- macOS 14 or newer (tested on macOS 27.3)
- Xcode Command Line Tools: `xcode-select --install`
- [Karabiner-Elements](https://karabiner-elements.pqrs.org) for the recommended
  full setup and for Command+H: `brew install --cask karabiner-elements`

## Install

```sh
git clone https://github.com/yashwanth941v/hidekit.git
cd hidekit
./install.sh
./verify.sh
```

`./install.sh` is non-interactive, idempotent, and safe to re-run. It chooses a
mode automatically unless you pass one:

| Flag | Mode | What it does |
| --- | --- | --- |
| `--karabiner` | Recommended / default when Karabiner is present | Installs `HideKit.app`, installs `kb-backlight.sh`, `toggle-app.sh`, and `kb-brightness`, and writes the complete Karabiner config: 12 rules (HideKit Command+H and Option+Z + 10 custom rules), Fn remaps, and preferences. Removes any standalone LoginAgent. No HideKit process runs in the background. |
| `--standalone` | Default when Karabiner is absent | Installs `HideKit.app`, removes HideKit's Karabiner rules from an existing config, and loads `~/Library/LaunchAgents/com.yashwanth.hidekit.plist` as an invisible Option+Z listener. |
| `--app-only` | App install only | Installs `HideKit.app` and removes legacy HideAll leftovers, without editing Karabiner rules or installing a LoginAgent. |
| no flag | Auto | `--karabiner` if Karabiner-Elements or `karabiner.json` exists, otherwise `--standalone`. |

In every mode the installer stops and removes the legacy `HideAll.app`,
`com.yashwanth.hideall` LaunchAgent, and `~/.config/karabiner/bin/hide-front`
helper.

In Karabiner mode, the installer:

1. Builds `HideKit.app` and installs it to `/Applications` (or `~/Applications`
   if `/Applications` is not writable).
2. Copies `kb-backlight.sh` and `toggle-app.sh` into `~/.config/karabiner/` and
   builds `kb-brightness` there.
3. Renders `karabiner/karabiner.json.template` and inserts the Command+H and
   Option+Z rules at the top, writing `~/.config/karabiner/karabiner.json`.
   Shell command paths are shell-quoted for your `$HOME`.

Existing Karabiner config is backed up first to
`karabiner.json.bak-before-hidekit-<timestamp>`. Re-running replaces the config
and HideKit's two rules instead of duplicating them, creating fresh backups each
time.

> The Karabiner mode restores a complete profile, so it replaces the existing
> `karabiner.json`. If you already have other personal rules on the machine,
> keep the generated backup or merge them manually.

### First-run permissions

1. Open Karabiner-Elements and approve its Input Monitoring and driver prompts
   if this is a fresh install.
2. The Finder Command+Q rule runs `osascript` against System Events. When macOS
   asks to let `karabiner_console_user_server` control System Events, click OK
   (or allow it later in System Settings > Privacy & Security > Automation).
3. With a Finder window open, press **Option+Z**. macOS asks whether
   **HideKit** may control **Finder**; click **OK**. If no prompt appears but
   Finder windows do not close, enable Finder under System Settings > Privacy &
   Security > Automation for HideKit.
4. Press **Command+H** to hide the frontmost app. In Finder it hides Finder when
   another app is visible; if Finder is the last visible app it closes all
   Finder windows through `HideKit hide-all` using HideKit's approved Finder
   Automation permission, and Finder stays as the desktop shell.

## How it works

`hidekit/Sources/main.swift` is one Swift file compiled into
`HideKit.app/Contents/MacOS/HideKit`. It has three subcommands:

- `hide-front` (one-shot):
  - Finds the frontmost app with `NSWorkspace`.
  - If Finder is visible (or not running), calls `NSRunningApplication.hide` on
    the front app.
  - If Finder is hidden and the front app is the only visible regular app, it
    unhides Finder without activating it, waits a few milliseconds for Finder to
    report visible, then hides the front app. This avoids the macOS behavior
    where the last visible app refuses to hide, which is what leaves a
    placeholder app in the menu bar and Dock.
  - If Finder itself is frontmost, it checks `NSWorkspace.runningApplications`
    natively: when another visible regular app can take focus it hides Finder
    normally (windows stay open). When Finder is the last visible app, macOS
    refuses to hide it, so it launches `HideKit hide-all` through LaunchServices
    (`open -g -n -a ... --args hide-all`) to close all Finder windows with
    HideKit's Finder Automation permission and leaves Finder as the desktop
    shell. The Karabiner Command+H rule simply runs `HideKit hide-front` for
    every app, with no `osascript` in the hot path.
- `hide-all` (one-shot):
  - unhides Finder if needed, activates it, and waits briefly until Finder is
    frontmost (closing windows or hiding other apps before Finder is active
    can be silently dropped by macOS),
  - closes every Finder window when Finder has open windows (AppleScript/Finder
    Automation),
  - hides every other regular app with `NSRunningApplication.hide`.
- `daemon` (standalone mode only): registers a Carbon global hotkey for
  Option+Z as an `.accessory` app (`LSUIElement`) and calls `hide-all` when
  pressed. The LoginAgent passes `daemon` explicitly.

Karabiner-Elements maps `command + h` to
`/Applications/HideKit.app/Contents/MacOS/HideKit hide-front` and
`option + z` to
`/usr/bin/open -g -n -a /Applications/HideKit.app --args hide-all`, with
repeat disabled. Holding either shortcut does not spawn helpers repeatedly. If
`/Applications` is not writable, the installer uses `~/Applications`; all paths
are shell-quoted by the installer.

`karabiner/karabiner.json.template` stores a `{{KARABINER_DIR}}` placeholder
that is replaced with `~/.config/karabiner` during install. HideKit paths are
not stored in the template; `karabiner/install_config.py` inserts them from the
installed HideKit location.

Set `HIDEKIT_DEBUG=1` in the environment to print timing and Finder Automation
errors to stderr.

## Verify

```sh
./verify.sh
```

Exit code 0 means `HideKit.app` runs, legacy HideAll is gone, and either:

- Karabiner mode: both HideKit rules point at HideKit with no LoginAgent or
  background process, and the config contains all 12 rules (HideKit's two plus
  the 10 custom rules), Fn remaps, working script paths, and the helper
  executables, or
- standalone mode: no HideKit Karabiner rules are present and the LoginAgent is
  installed, loaded, and running.

The macOS permission prompts still require a human click the first time.

## Rollback

The installer never deletes your previous configuration. To roll back, copy the
latest Karabiner backup over the active config and restart Karabiner-Elements:

```sh
ls -t ~/.config/karabiner/karabiner.json.bak-before-hidekit-* | head -1
cp "$(ls -t ~/.config/karabiner/karabiner.json.bak-before-hidekit-* | head -1)" \
   ~/.config/karabiner/karabiner.json
```

## Uninstall

```sh
./uninstall.sh
```

This stops and removes HideKit and legacy HideAll leftovers, removes both
HideKit Karabiner rules, removes the old `hide-front` helper, and removes the
helper scripts installed into `~/.config/karabiner/`. The 10 custom Karabiner
rules in `karabiner.json` are left in place; restore a backup next to
`karabiner.json` to roll those back too. Karabiner config backups remain.

## Backups and moving to another Mac

Everything needed to recreate the setup is in this repository, so the GitHub
repo itself is the backup. On a new Mac, install the requirements, clone the
repo, run `./install.sh --karabiner` (or `./install.sh --standalone` without
Karabiner), and grant the permissions above.

## Customizing

- Change the custom rules in `karabiner/karabiner.json.template`, or edit
  `~/.config/karabiner/karabiner.json` directly (or use Karabiner-Elements).
- Change HideKit shortcuts by editing
  `karabiner/manage_rules.py` (Karabiner mode) or the hotkey constants in
  `hidekit/Sources/main.swift` (standalone mode), then re-run `./install.sh`.
- The bundle identifier and LaunchAgent label use `com.yashwanth.hidekit`.

## License

HideKit (the app, installers, and verification scripts) is MIT; see `LICENSE`.
The custom Karabiner configuration and helper scripts (`karabiner/` and
`scripts/`) are PolyForm Noncommercial License 1.0.0; see `karabiner/LICENSE`.
