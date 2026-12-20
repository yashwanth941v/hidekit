# mac-hide-tools (HideKit)

One tiny native macOS app bundle that fixes two window-hiding annoyances:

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

Looking for the full custom keyboard setup (Hyper Key, Fn tap Caps Lock, Safari
shortcuts, keyboard backlight, and more)? See the companion
[karabiner-config](https://github.com/yashwanth941v/karabiner-config) repo.

## For AI agents

Point your agent at this repo and tell it to install it. Machine-readable
instructions, including the full from-scratch setup runbook, are in
[`AGENTS.md`](AGENTS.md). The non-interactive path for this repo is:

```sh
git clone https://github.com/yashwanth941v/mac-hide-tools.git
cd mac-hide-tools
./install.sh --karabiner
./verify.sh
```

`./verify.sh` exits 0 when the automated checks pass. Manual permission prompts
still need a human click the first time.

### Full setup with the custom Karabiner config

```sh
git clone https://github.com/yashwanth941v/mac-hide-tools.git
mac-hide-tools/install.sh --karabiner
git clone https://github.com/yashwanth941v/karabiner-config.git
karabiner-config/install.sh
mac-hide-tools/verify.sh
karabiner-config/verify.sh
```

Install Karabiner-Elements first (`brew install --cask karabiner-elements`).
This repo owns HideKit.app and its Command+H / Option+Z rules; the
`karabiner-config/install.sh` step calls this repo's `install.sh --karabiner`
automatically after installing its own 10 rules, so running the
`mac-hide-tools` install step first is optional. The result is 12 Karabiner
rules (Command+H, Option+Z, Finder Command+Q, Safari shortcuts, Hyper Key, Fn
tap, backlight) and no background HideKit process.

## Requirements

- macOS 14 or newer (tested on macOS 27.3)
- Xcode Command Line Tools: `xcode-select --install`
- [Karabiner-Elements](https://karabiner-elements.pqrs.org) for the recommended
  setup and for Command+H: `brew install --cask karabiner-elements`

## Install

```sh
git clone https://github.com/yashwanth941v/mac-hide-tools.git
cd mac-hide-tools
./install.sh
./verify.sh
```

`./install.sh` is non-interactive, idempotent, and safe to re-run. It chooses a
mode automatically unless you pass one:

| Flag | Mode | What it does |
| --- | --- | --- |
| `--karabiner` | Recommended / default when Karabiner is present | Installs `HideKit.app`, adds Command+H and Option+Z rules to `~/.config/karabiner/karabiner.json`, removes any standalone LoginAgent. No HideKit process runs in the background. |
| `--standalone` | Default when Karabiner is absent | Installs `HideKit.app`, removes HideKit's Karabiner rules, and loads `~/Library/LaunchAgents/com.yashwanth.hidekit.plist` as an invisible Option+Z listener. |
| `--app-only` | Standalone app install | Installs `HideKit.app` and removes legacy HideAll leftovers, without editing Karabiner rules or installing a LoginAgent. |
| no flag | Auto | `--karabiner` if Karabiner-Elements or `karabiner.json` exists, otherwise `--standalone`. |

In every mode the installer stops and removes the legacy `HideAll.app`,
`com.yashwanth.hideall` LaunchAgent, and `~/.config/karabiner/bin/hide-front`
helper. Karabiner edits are backed up first to
`karabiner.json.bak-before-mac-hide-tools-<timestamp>`. Re-running replaces
HideKit's two rules instead of duplicating them and leaves all other rules alone.

### First-run permissions

1. Open Karabiner-Elements and approve its Input Monitoring and driver prompts
   if you have not used it before.
2. With a Finder window open, press **Option+Z**. macOS asks whether
   **HideKit** may control **Finder**; click **OK**. If no prompt appears but
   Finder windows do not close, enable Finder under System Settings > Privacy &
   Security > Automation for HideKit.
3. Press **Command+H** to hide the frontmost app. In Finder it hides Finder when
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

Set `HIDEKIT_DEBUG=1` in the environment to print timing and Finder Automation
errors to stderr.

## Verify

```sh
./verify.sh
```

Exit code 0 means `HideKit.app` runs, legacy HideAll is gone, and either both
Karabiner rules point at HideKit (no background process) or the standalone
LoginAgent is present and running (no Karabiner rules). The macOS permission
prompts still require a human click the first time.

## Uninstall

```sh
./uninstall.sh
```

This stops and removes HideKit and legacy HideAll leftovers, removes both
HideKit Karabiner rules, and removes the old `hide-front` helper. Karabiner
config backups remain next to `karabiner.json`.

## Backups and moving to another Mac

Everything needed to recreate HideKit is in this repo, so the GitHub repo itself
is the backup. On a new Mac, install the requirements, clone the repo, run
`./install.sh --karabiner` (or `./install.sh --standalone` without Karabiner),
and grant the permissions above. The companion
[karabiner-config](https://github.com/yashwanth941v/karabiner-config) repo backs
up the rest of the custom Karabiner rules and scripts.

## Customizing

- Change the shortcuts by editing the rules in
  `~/.config/karabiner/karabiner.json` (or in Karabiner-Elements).
- Change the standalone Option+Z hotkey by editing `kVK_ANSI_Z` / `optionKey` in
  `hidekit/Sources/main.swift` and rebuilding with `./install.sh --standalone`.
- The bundle identifier and LaunchAgent label use `com.yashwanth.hidekit`.

## License

MIT
