# AGENTS.md

Instructions for AI agents asked to install this repo on a Mac.

## Goal

Install two native macOS shortcuts from this repository:

- **Command+H** hides the frontmost app, including the last visible app, using
  Karabiner-Elements and the `hide-front` helper.
- **Option+Z** closes Finder windows, brings Finder forward, and hides all other
  apps using the `HideAll` login agent.

## Supported environment

- macOS 14 or newer. This repo does not support Windows or Linux.
- Xcode Command Line Tools (`clang`, `swiftc`, `python3`).
- Karabiner-Elements for Command+H.

## Agent install procedure

Run these steps in order from a shell on the target Mac.

1. Confirm macOS and build tools:

   ```sh
   uname -s
   xcode-select -p
   command -v clang swiftc python3
   ```

   If `xcode-select -p` fails, ask the user to run
   `xcode-select --install` (it opens a GUI installer and may need their
   approval). Do not pretend the install succeeded without the tools.

2. Make sure Karabiner-Elements is installed:

   ```sh
   test -d /Applications/Karabiner-Elements.app
   ```

   If missing and Homebrew is available, run:

   ```sh
   brew install --cask karabiner-elements
   ```

   Cask installation may ask for the user's macOS password or require them to
   approve a system extension. If Homebrew is unavailable, ask the user to
   install Karabiner-Elements from https://karabiner-elements.pqrs.org and
   approve its prompts, or use any available package manager.

3. Clone and install:

   ```sh
   git clone https://github.com/yashwanth941v/mac-hide-tools.git
   cd mac-hide-tools
   ./install.sh
   ```

   `install.sh` is non-interactive, idempotent, and safe to re-run. It backs up
   `~/.config/karabiner/karabiner.json` before editing it and only replaces its
   own Command+H rule; all other rules are preserved. It installs `HideAll.app`
   to `/Applications` (or `~/Applications` if `/Applications` is not writable)
   and installs the LaunchAgent
   `~/Library/LaunchAgents/com.yashwanth.hideall.plist`.

4. Verify automated installation state:

   ```sh
   ./verify.sh
   ```

   It must exit 0. It checks the helper, Karabiner rule, app bundle, LaunchAgent,
   and running HideAll process.

5. Tell the user about the two manual permission steps that scripts cannot
   approve:

   - Open Karabiner-Elements and approve Input Monitoring and its driver
     extension prompts if this is a fresh install.
   - With a Finder window open, press **Option+Z** and click **OK** when macOS
     asks whether HideAll may control Finder. If the prompt was dismissed,
     enable it in System Settings > Privacy & Security > Automation.

6. Optional smoke test: press **Command+H** with any app frontmost. The frontmost
   app should hide; if it was the last visible app, Finder becomes visible and
   frontmost.

## Useful commands

- Show the Karabiner rule:
  `python3 -c 'import json,os; d=json.load(open(os.path.expanduser("~/.config/karabiner/karabiner.json"))); print(d["profiles"][0]["complex_modifications"]["rules"][0])'`
- Check the HideAll agent:
  `launchctl print gui/$(id -u)/com.yashwanth.hideall | head -20`
- Uninstall:
  `./uninstall.sh` (removes both tools and the Command+H rule, leaves Karabiner
  backups next to `karabiner.json`).

## Failure handling

- `error: clang/swiftc/python3 not found`: Xcode Command Line Tools are missing.
- `error: ... karabiner.json is not valid JSON`: do not overwrite the user's
  config; ask them to fix or inspect it first.
- `verify.sh` fails on LaunchAgent: re-run `./install.sh`; if it still fails,
  inspect `launchctl print gui/$(id -u)/com.yashwanth.hideall`.
- If Command+H does not work after verification passes, confirm Karabiner-Elements
  is running, has Input Monitoring permission, and has reloaded its config
  (restart Karabiner-Elements once).

## Do not do

- Do not delete or rewrite unrelated Karabiner rules, scripts, or backups.
- Do not claim the Finder Automation permission is granted until the user has
  approved the prompt or enabled it in System Settings.
- Do not use `sudo` unless a package installer explicitly requires it and the
  user approves.
