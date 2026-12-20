# mac-hide-tools

Two small native macOS utilities that fix window-hiding annoyances:

| Shortcut | Action |
| --- | --- |
| **Command + H** | Hides the frontmost app, even when it is the last visible app. If no other app is visible, Finder becomes the visible fallback app so the hide succeeds. |
| **Option + Z** | Closes all Finder windows, brings Finder forward, and hides every other app. |

No AppleScript hotkey daemon, no Electron, no background helper for Command+H.
Karabiner-Elements invokes a ~50 KB helper that exits immediately after hiding.
Option+Z is handled by a tiny AppKit accessory app with a login LaunchAgent.

Looking for the full custom keyboard setup (Hyper Key, Fn tap Caps Lock, Safari
shortcuts, keyboard backlight, and more)? See the companion
[karabiner-config](https://github.com/yashwanth941v/karabiner-config) repo.

## For AI agents

Point your agent at this repo and tell it to install it. Machine-readable
instructions are in [`AGENTS.md`](AGENTS.md). The non-interactive path is:

```sh
git clone https://github.com/yashwanth941v/mac-hide-tools.git
cd mac-hide-tools
./install.sh
./verify.sh
```

`./verify.sh` exits 0 when the automated checks pass. Two permissions need a
human in System Settings: Karabiner-Elements Input Monitoring/driver approval,
and HideAll Finder Automation (approve the prompt on the first Option+Z press
with a Finder window open).

## Requirements

- macOS 14 or newer (tested on macOS 27.3)
- Xcode Command Line Tools: `xcode-select --install`
- [Karabiner-Elements](https://karabiner-elements.pqrs.org) for Command+H:
  `brew install --cask karabiner-elements`

## Install

```sh
git clone https://github.com/yashwanth941v/mac-hide-tools.git
cd mac-hide-tools
./install.sh
```

The installer:

1. Builds `hide-front` and installs it to `~/.config/karabiner/bin/hide-front`.
2. Builds `HideAll.app`, installs it to `/Applications` (or `~/Applications` if
   `/Applications` is not writable), and installs/restarts the login agent
   `~/Library/LaunchAgents/com.yashwanth.hideall.plist`.
3. Adds the Command+H rule at the top of the selected Karabiner profile without
   touching your other rules. An existing Karabiner config is backed up first to
   `karabiner.json.bak-before-mac-hide-tools-<timestamp>`. Re-running the
   installer replaces the rule instead of duplicating it.

### First-run permissions

1. Open Karabiner-Elements and approve its Input Monitoring and driver prompts
   if you have not used it before.
2. With a Finder window open, press **Option+Z**. macOS asks whether HideAll may
   control Finder; click **OK** (or allow it later in System Settings > Privacy
   & Security > Automation).
3. Press **Command+H** to hide the frontmost app.

If Karabiner-Elements was installed after running the installer, just open it
once; the rule is already in its config.

## How it works

### Command+H (`hide-front`)

`hide-front/main.m` is a tiny Objective-C AppKit executable:

- Finds the frontmost app with `NSWorkspace`.
- If Finder is visible (or not running), calls `NSRunningApplication.hide` on the
  front app.
- If Finder is hidden and the front app is the only visible regular app, it
  unhides Finder without activating it, waits a few milliseconds for Finder to
  report visible, then hides the front app. This avoids the macOS behavior where
  the last visible app refuses to hide, which is what leaves a placeholder app in
  the menu bar and Dock.
- If Finder itself is frontmost, it only hides Finder when another visible
  regular app can take focus. If Finder is the only visible app, nothing
  happens.

Karabiner-Elements maps `command + h` to
`shell_command: /Users/<you>/.config/karabiner/bin/hide-front` with repeat
disabled, so holding the keys does not spawn helpers repeatedly.

### Option+Z (`HideAll`)

`hide-all/Sources/main.swift` registers a Carbon global hotkey and, when
pressed:

- closes every Finder window (using the Finder Automation permission),
- unhides and activates Finder,
- calls `NSApp.hideOtherApplications(nil)`.

The app has no Dock icon or menu bar item and runs from a per-user LaunchAgent.

## Verify

```sh
./verify.sh
```

Exit code 0 means the helper, Karabiner rule, app bundle, LaunchAgent, and
HideAll process are all in place. The two macOS permission prompts still require
a human click the first time.

## Uninstall

```sh
./uninstall.sh
```

This stops and removes HideAll, its LaunchAgent, the helper, and the Command+H
rule. Karabiner config backups remain next to `karabiner.json`. You can also
remove the rule manually in Karabiner-Elements > Complex Modifications.

## Backups and moving to another Mac

Everything needed to recreate this setup is in this repository, so the GitHub
repo itself is the backup:

- On a new Mac, install the requirements, clone the repo, run `./install.sh`,
  and grant the two permissions above.
- Your other Karabiner rules and scripts are personal to your machine and are
  not included here. Back up `~/.config/karabiner/karabiner.json` (and any
  referenced scripts in `~/.config/karabiner/`) separately, for example in a
  private repo or cloud-synced folder. Do not commit private config with
  personal paths to a public repo.

## Customizing

- Change the Command+H shortcut by editing the `from` block in the rule added to
  `~/.config/karabiner/karabiner.json` (or in Karabiner-Elements).
- Change Option+Z by editing `kVK_ANSI_Z` / `optionKey` in
  `hide-all/Sources/main.swift` and rebuilding with `./install.sh`.
- The bundle identifier and LaunchAgent label use `com.yashwanth.hideall` for
  continuity with the original install. You can rename them before installing
  if you prefer your own namespace.

## License

MIT
