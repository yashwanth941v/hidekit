# HideKit

Press Command+H and the app in front of you goes away, even when it is the
last app open. That is the annoyance HideKit was built to fix: macOS refuses
to hide the final visible app, and HideKit makes it behave.

Option+Z is the bonus. One press clears your desktop: Finder comes forward
with no windows and every other app disappears.

HideKit is invisible: no Dock icon, no menu bar icon, nothing to launch or
manage. In the recommended setup no HideKit process runs in the background at
all. It wakes up for a few milliseconds when you press a shortcut, does its
job, and exits, costing you nothing between presses.

The recommended setup uses
[Karabiner-Elements](https://karabiner-elements.pqrs.org) to map the
shortcuts, so Karabiner-Elements is required for Command+H and recommended for
Option+Z. Without it, HideKit can still handle Option+Z on its own (see
[Standalone mode](#standalone-mode)).

## Shortcuts

| Key | What it does |
| --- | --- |
| **Command+H** | Hides the app you are in, even if it is the only one open. |
| **Option+Z** | Closes Finder windows, brings Finder forward, and hides every other app. |

## Requirements

- macOS 14 or newer (tested on macOS 27.3)
- Xcode Command Line Tools: `xcode-select --install`
- [Karabiner-Elements](https://karabiner-elements.pqrs.org) for Command+H and
  the recommended setup: `brew install --cask karabiner-elements`

## Install

### With an AI agent

Copy this prompt and paste it into your AI agent:

```text
Install and set up HideKit on this Mac from https://github.com/yashwanth941v/hidekit.

Clone the repo and follow AGENTS.md. Install any missing requirements (Xcode Command Line Tools and Karabiner-Elements), run ./install.sh --karabiner and ./verify.sh, and fix any failures. Then tell me which macOS permission prompts I need to approve and walk me through testing Command+H and Option+Z. Do everything that can be automated; only stop and ask me when macOS needs my click or password.
```

### Manually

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
| `--karabiner` | Recommended / default when Karabiner is present | Installs `HideKit.app`, adds Command+H and Option+Z rules to every profile in `~/.config/karabiner/karabiner.json`, removes any standalone LoginAgent. No HideKit process runs in the background. |
| `--standalone` | Default when Karabiner is absent | Installs `HideKit.app`, removes HideKit's Karabiner rules, and loads `~/Library/LaunchAgents/com.yashwanth.hidekit.plist` as an invisible Option+Z listener. |
| `--app-only` | Standalone app install | Installs `HideKit.app` and removes legacy HideAll leftovers, without editing Karabiner rules or installing a LoginAgent. |
| no flag | Auto | `--karabiner` if Karabiner-Elements or `karabiner.json` exists, otherwise `--standalone`. |

In every mode the installer stops and removes the legacy `HideAll.app`,
`com.yashwanth.hideall` LaunchAgent, and `~/.config/karabiner/bin/hide-front`
helper. Karabiner edits are backed up first to
`karabiner.json.bak-before-hidekit-<timestamp>`. Re-running replaces
HideKit's two rules in every profile instead of duplicating them and leaves all
other rules alone.

Signing: the build uses an Apple Development, Developer ID Application, or Mac
Developer identity from your keychain when one is available. Without one it
signs ad-hoc and prints a warning; macOS may then drop Finder Automation
permission after each rebuild, so add a signing identity or re-approve Finder
when prompted.

### First-run permissions

1. If you are using Karabiner mode, open Karabiner-Elements and approve its
   Input Monitoring and driver prompts if you have not used it before.
2. With a Finder window open, press **Option+Z**. macOS asks whether
   **HideKit** may control **Finder**; click **OK**. If no prompt appears but
   Finder windows do not close, enable Finder under System Settings > Privacy &
   Security > Automation for HideKit.
3. Press **Command+H** to test. If Finder windows appear when you hide the last
   app, press **Command+H** again in Finder (or press **Option+Z**) to close
   them.

## Technical details

### How it works

`hidekit/Sources/main.swift` is one Swift file compiled into
`HideKit.app/Contents/MacOS/HideKit`. In Karabiner mode no HideKit process
stays running: Karabiner invokes the executable for each keypress and it exits
after a few milliseconds. There is no Dock icon, no menu bar item, no
LoginAgent, and no idle CPU or memory use.

Karabiner-Elements maps `command + h` to
`/Applications/HideKit.app/Contents/MacOS/HideKit hide-front` and
`option + z` to
`/usr/bin/open -g -n -a /Applications/HideKit.app --args hide-all`, with repeat
disabled, so holding either shortcut does not spawn helpers repeatedly.
Option+Z goes through LaunchServices (`open -g -n -a ...`) so macOS attributes
the Finder Automation request to HideKit itself instead of Karabiner's
background helper. Command+H calls `HideKit hide-front` directly, with no
`osascript` in the hot path. If `/Applications` is not writable, the installer
uses `~/Applications`; all paths are shell-quoted by the installer.

### Subcommands

- `hide-front` (one-shot, used by Command+H):
  - Finds the frontmost app with `NSWorkspace`.
  - Exits immediately if it is not a regular app (for example Raycast, Alfred,
    or another launcher/menu bar utility). The Karabiner rule also excludes
    common launcher bundle IDs so Command+H reaches them instead of being
    swallowed.
  - If Finder is visible (or not running), hides the front app with
    `NSRunningApplication.hide`.
  - If Finder is hidden and the front app is the only visible regular app, it
    unhides Finder without activating it, waits briefly for Finder to report
    visible, then hides the front app. This avoids the macOS behavior where the
    last visible app refuses to hide and leaves a placeholder app in the menu
    bar and Dock.
  - If Finder is frontmost, it checks `NSWorkspace.runningApplications`
    natively: when another visible regular app can take focus it hides Finder
    normally (windows stay open). When Finder is the last visible app, macOS
    refuses to hide it, so it launches `HideKit hide-all` through LaunchServices
    to close all Finder windows with HideKit's Finder Automation permission and
    leaves Finder as the desktop shell.
- `hide-all` (one-shot, used by Option+Z and the Finder edge case):
  - unhides Finder if needed, activates it, and waits briefly until Finder is
    frontmost (closing windows or hiding other apps before Finder is active can
    be silently dropped by macOS),
  - closes every Finder window when Finder has open windows
    (AppleScript/Finder Automation),
  - hides every other regular app with `NSRunningApplication.hide`.
- `daemon` (standalone mode only): registers a Carbon global hotkey for
  Option+Z as an `.accessory` app (`LSUIElement`) and calls `hide-all` when
  pressed. The LoginAgent passes `daemon` explicitly.

### Edge cases

- Hiding the last open app reveals Finder with its windows; press Command+H
  again in Finder (or Option+Z) to close them.
- In Finder, Command+H hides Finder normally when another app is visible
  (windows stay open). When Finder is the only app left, it closes all Finder
  windows instead.
- Launchers and menu bar utilities keep their own Command+H.
- `hide-front` and `hide-all` check the outcome, retry once, and exit nonzero
  if the action still failed. Set `HIDEKIT_DEBUG=1` to print timing and Finder
  Automation errors to stderr.

### Standalone mode

For Macs without Karabiner-Elements, `./install.sh --standalone` installs the
same app as an invisible LoginAgent that starts at login, registers Option+Z
as a global hotkey with macOS, and hides itself from the Dock and menu bar
(`LSUIElement`). It only provides Option+Z; Command+H is macOS's own per-app
shortcut and cannot be changed globally without a remapper like Karabiner.
Karabiner mode is recommended because no HideKit process stays running.

## Verify

```sh
./verify.sh
```

Exit code 0 means `HideKit.app` runs, legacy HideAll is gone, and either both
Karabiner rules point at HideKit in every Karabiner profile (with
Karabiner-Elements installed and running and no background HideKit process) or
the standalone LoginAgent is present and running (no Karabiner rules). The
macOS permission prompts still require a human click the first time.

## Uninstall

```sh
./uninstall.sh
```

This stops and removes HideKit and legacy HideAll leftovers, removes both
HideKit Karabiner rules from every profile, and removes the old `hide-front`
helper. Karabiner config backups remain next to `karabiner.json`.

## Backups and moving to another Mac

Everything needed to recreate HideKit is in this repo, so the GitHub repo itself
is the backup. On a new Mac, install the requirements, clone the repo, run
`./install.sh --karabiner` (or `./install.sh --standalone` without Karabiner),
and grant the permissions above.

## Customizing

- Change the shortcuts by editing the rules in
  `~/.config/karabiner/karabiner.json` (or in Karabiner-Elements).
- Change the standalone Option+Z hotkey by editing `kVK_ANSI_Z` / `optionKey` in
  `hidekit/Sources/main.swift` and rebuilding with `./install.sh --standalone`.
- The bundle identifier and LaunchAgent label use `com.yashwanth.hidekit`.

## License

MIT
