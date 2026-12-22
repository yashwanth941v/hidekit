# HideKit

On macOS, Command+H hides the app you are in, except when it is the only app
open. With nothing else to switch to, the shortcut often does nothing, or a
Finder window comes up instead.

HideKit handles that last-app case: Command+H hides the app even when it is
the only one open. It also adds Option+Q, which hides every other app and
closes Finder windows, leaving Finder in front and your desktop clear.

HideKit is a small native Swift app. The installed bundle is about 1.8 MB,
most of it the compiled Liquid Glass icon, with no Electron, no runtime to
manage, no Dock icon, no menu bar item, and no window. In the Karabiner-Elements setup it does not run in the background: a
shortcut runs the binary, it talks directly to macOS's window APIs, and exits
in milliseconds. Shortcuts feel native and there is no idle CPU or memory use.

Command+H requires
[Karabiner-Elements](https://karabiner-elements.pqrs.org), and the recommended
Option+Q setup uses it too. Without it, HideKit can still handle Option+Q by
itself (see [How it works](#how-it-works)).

## Shortcuts

| Key | What it does |
| --- | --- |
| **Command+H** | Hides the app you are in, even if it is the only one open. |
| **Option+Q** | Hides every other app and closes Finder windows, leaving Finder in front. |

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

Clone the repo and follow AGENTS.md. Install any missing requirements (Xcode Command Line Tools and Karabiner-Elements), run ./install.sh --karabiner and ./verify.sh, and fix any failures. Then tell me which macOS permission prompts I need to approve and walk me through testing Command+H and Option+Q. Do everything that can be automated; only stop and ask me when macOS needs my click or password.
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
| `--karabiner` | Recommended / default when Karabiner is present | Installs `HideKit.app`, adds Command+H and Option+Q rules to every profile in `~/.config/karabiner/karabiner.json`, removes any standalone LoginAgent. No HideKit process runs in the background. |
| `--standalone` | Default when Karabiner is absent | Installs `HideKit.app`, removes HideKit's Karabiner rules, and loads `~/Library/LaunchAgents/com.yashwanth.hidekit.plist` as an invisible Option+Q listener. |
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
2. With a Finder window open, press **Option+Q**. macOS asks whether
   **HideKit** may control **Finder**; click **OK**. If no prompt appears but
   Finder windows do not close, enable Finder under System Settings > Privacy &
   Security > Automation for HideKit.
3. Press **Command+H** to test. If Finder windows appear when you hide the last
   app, press **Command+H** again in Finder (or press **Option+Q**) to close
   them.

## How it works

`hidekit/Sources/main.swift` is one Swift file compiled into
`HideKit.app/Contents/MacOS/HideKit`. In the Karabiner-Elements setup no
HideKit process stays running. Karabiner runs the helper directly for
Command+H (`/Applications/HideKit.app/Contents/MacOS/HideKit hide-front`) and
starts it through LaunchServices for Option+Q (`/usr/bin/open -g -n -a
/Applications/HideKit.app --args hide-all`), with key repeat disabled so
holding a shortcut does not spawn helpers repeatedly. The LaunchServices step
is there so macOS attributes HideKit's Finder Automation permission to HideKit
itself rather than Karabiner's background helper. Command+H calls the helper
directly, with no `osascript` in the hot path. If `/Applications` is not
writable the installer uses `~/Applications`, with every path shell-quoted.

`hide-front` reads the frontmost app from `NSWorkspace` and hides it with
`NSRunningApplication.hide`. If Finder is hidden and the front app is the last
visible regular app, it briefly unhides Finder without activating it, waits for
Finder to report visible, and then hides the app; this works around the macOS
behavior that otherwise leaves the last app placeholder in the Dock and menu
bar. When Finder itself is frontmost, it hides Finder normally if another
visible app can take focus (windows stay open). If Finder is the last visible
app, where macOS refuses to hide it, it runs `hide-all` through LaunchServices
to close Finder's windows and leaves Finder as the desktop shell. Non-regular
apps such as launchers and menu bar utilities (Raycast, Alfred, and similar)
are skipped, and the Karabiner rule excludes common launcher bundle IDs so
their own Command+H reaches them. Hiding the last app reveals Finder, so any
Finder windows that were open become visible at that point; pressing Command+H
again in Finder or Option+Q closes them.

`hide-all` unhides Finder if needed, activates it, and waits until it is
frontmost, because macOS can silently drop Finder window closes or app hides
issued before Finder is active. It then sends hide requests to every other
regular app at once while closing every Finder window through Finder
Automation; the AppleScript compiler is warmed in the background during Finder
activation so closing windows starts without a compile pause. Both commands
check the outcome, retry once, and exit nonzero if the action still failed.
Setting `HIDEKIT_DEBUG=1` prints timing and Finder Automation errors to stderr.

In standalone mode, for Macs without Karabiner-Elements, `./install.sh
--standalone` loads a LoginAgent that starts HideKit at login as an invisible
accessory app (`LSUIElement`, no Dock or menu bar icon) and runs its `daemon`
subcommand, which registers a Carbon global hotkey for Option+Q and calls
`hide-all`. It still provides only Option+Q; Command+H is macOS's own per-app
shortcut and needs a remapper like Karabiner to replace. Karabiner mode is
recommended because no HideKit process stays running.

## Footprint

- Installed app: about 1.8 MB on disk for `HideKit.app`, including the signed
  native Swift binary (about 130 KB) and the compiled Liquid Glass icon assets
  (about 1.5 MB).
- Source: one Swift file for the app plus a few small shell and Python scripts;
  the tracked repo is about 230 KB excluding git history, mostly icon assets.
- Icon: a single white SF Symbol (`circle.fill`) dot in a glass layer on a
  neutral graphite background, with separate light and dark gradient values
  and no custom SVG artwork.
- Karabiner changes: two rules, about 1 KB of JSON added to `karabiner.json`.
- Background activity: none in Karabiner mode; no idle CPU or memory use.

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
- Change the standalone Option+Q hotkey by editing `kVK_ANSI_Q` / `optionKey` in
  `hidekit/Sources/main.swift` and rebuilding with `./install.sh --standalone`.
- The bundle identifier and LaunchAgent label use `com.yashwanth.hidekit`.

## License

MIT
