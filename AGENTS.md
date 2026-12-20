# AGENTS.md

Instructions for AI agents asked to install this repo on a Mac, including the
full from-scratch setup with the companion `karabiner-config` repo.

## Goal

Install **HideKit**, one native app bundle/CLI, and wire window-hiding shortcuts:

- **Command+H** hides the frontmost app, including the last visible app, using
  Karabiner-Elements to run `HideKit hide-front` as a one-shot command. HideKit
  handles Finder internally: when Finder is frontmost and another visible app
  exists, it hides Finder normally. Only when Finder is the last visible app
  (macOS refuses to hide it then) does it launch `HideKit hide-all` through
  LaunchServices to close all Finder windows like Finder Command+Q.
- **Option+Z** closes Finder windows, brings Finder forward, and hides all other
  apps via a Karabiner-Elements rule that launches `HideKit hide-all` through
  LaunchServices (`/usr/bin/open -g -n -a /Applications/HideKit.app --args
  hide-all`) as a one-shot command. LaunchServices launch is what makes macOS
  attribute Finder Automation to HideKit itself, so Karabiner's background
  helper does not need Finder Automation permission.
- In Karabiner mode **no HideKit process stays running**: no Dock icon, no menu
  bar item, no LoginAgent. Karabiner launches the helper per keypress.
- For Macs without Karabiner, `--standalone` installs the same app as an
  invisible accessory (`LSUIElement`) LoginAgent that listens for Option+Z. It
  still has no Dock or menu bar icon. Command+H requires Karabiner.

## Supported environment

- macOS 14 or newer. This repo does not support Windows or Linux.
- Xcode Command Line Tools (`swiftc`, `python3`, `codesign`; plus `clang` and
  `git` if installing the full `karabiner-config` setup).
- Karabiner-Elements for Command+H and for the recommended no-process setup.

## Agent install procedure

Run these steps in order from a shell on the target Mac. This is the full setup
runbook; for HideKit alone, stop after step 3 and step 5 for this repo.

1. Confirm macOS and build tools:

   ```sh
   uname -s
   xcode-select -p
   command -v swiftc python3 codesign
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

3. Clone and install HideKit in Karabiner mode:

   ```sh
   git clone https://github.com/yashwanth941v/mac-hide-tools.git
   cd mac-hide-tools
   ./install.sh --karabiner
   ```

   `install.sh` is non-interactive, idempotent, and safe to re-run. It builds
   `HideKit.app`, installs it to `/Applications` (or `~/Applications` if
   `/Applications` is not writable), stops and removes legacy `HideAll.app`,
   `com.yashwanth.hideall`, and `~/.config/karabiner/bin/hide-front`, then adds
   Command+H and Option+Z rules at the top of
   `~/.config/karabiner/karabiner.json` without touching other rules. Existing
   config is backed up first to
   `karabiner.json.bak-before-mac-hide-tools-<timestamp>`. It does not install a
   LoginAgent.

   Use `./install.sh --standalone` only when the user does not have and does not
   want Karabiner-Elements (Option+Z only, invisible LoginAgent). Do not use
   standalone together with Karabiner rules: that would double-fire Option+Z.

4. Optional but recommended for the full custom keyboard setup: install the
   companion [karabiner-config](https://github.com/yashwanth941v/karabiner-config)
   repo. It restores the 10 custom rules (Finder Command+Q, Safari shortcuts,
   Hyper Key, Fn tap, backlight) and scripts, then invokes this repo's
   `install.sh --karabiner` to install HideKit.app and add its Command+H and
   Option+Z rules (12 rules total). It clones mac-hide-tools from GitHub, or
   uses `MAC_HIDE_TOOLS_DIR` when set to a local checkout:

   ```sh
   cd ..
   git clone https://github.com/yashwanth941v/karabiner-config.git
   cd karabiner-config
   ./install.sh
   ```

   Important: `karabiner-config/install.sh` **replaces**
   `~/.config/karabiner/karabiner.json` after backing it up to
   `karabiner.json.bak-before-karabiner-config-<timestamp>`, then HideKit's
   rules are added by this repo's installer (which makes its own backup). Tell
   the user if the machine has existing personal rules not from this setup.
   The HideKit installer also removes any standalone HideKit or HideAll
   LoginAgent so Option+Z is handled only by Karabiner.

5. Verify automated installation state:

   ```sh
   cd ../mac-hide-tools && ./verify.sh
   cd ../karabiner-config && ./verify.sh   # only if installed in step 4
   ```

   Both must exit 0. `mac-hide-tools/verify.sh` checks HideKit runs, legacy
   HideAll is gone, and either the Karabiner rules invoke HideKit (Command+H
   directly, Option+Z via `open`) with no LoginAgent/process, or standalone
   LoginAgent state is valid.
   `karabiner-config/verify.sh` checks its 10 custom rules, Fn keys, and script
   paths; HideKit's app and rules remain verified by `mac-hide-tools/verify.sh`.

6. Tell the user about the manual permission steps that scripts cannot approve:

   - Open Karabiner-Elements and approve Input Monitoring and its driver
     extension prompts if this is a fresh install.
   - With a Finder window open, press **Option+Z** and approve the macOS
     Automation prompt for **Finder** (it should name **HideKit**). If no prompt
     appears and Finder windows do not close, enable Finder for HideKit in
     System Settings > Privacy & Security > Automation.
   - Allow `karabiner_console_user_server` to control **System Events** when
     macOS prompts (used by the Finder Command+Q rule in karabiner-config). If
     dismissed, enable it in System Settings > Privacy & Security >
     Automation.

7. Smoke tests:

   - **Command+H** with any app frontmost hides it. If it was the last visible
     app, Finder becomes visible and frontmost.
   - **Command+H** with Finder frontmost and another app visible hides Finder
     normally (its windows stay open). When Finder is the last visible app,
     Command+H closes all Finder windows via HideKit's Finder Automation and
     Finder stays as the shell.
   - **Option+Z** with a Finder window open closes Finder windows, shows Finder,
     and hides other apps.
   - If karabiner-config was installed: Finder Command+Q closes Finder windows,
     Caps Lock + H/J/K/L sends arrows, and Option+F1/F2 changes keyboard
     backlight.

## Switching modes

```sh
./install.sh --karabiner   # remove LoginAgent, switch Option+Z to Karabiner
./install.sh --standalone  # stop Karabiner HideKit rules, load Option+Z LoginAgent
```

Never leave both active: verify scripts fail if HideKit standalone mode and
Karabiner rules would both handle Option+Z.

## Useful commands

- HideKit version/help: `/Applications/HideKit.app/Contents/MacOS/HideKit --version`
- Show HideKit rules:
  `python3 -c 'import json,os; d=json.load(open(os.path.expanduser("~/.config/karabiner/karabiner.json"))); [print(r.get("description")) for r in d["profiles"][0]["complex_modifications"]["rules"][:2]]'`
- Check standalone LoginAgent (if used):
  `launchctl print gui/$(id -u)/com.yashwanth.hidekit | head -20`
- Uninstall HideKit and its Karabiner rules:
  `./uninstall.sh` (leaves timestamped Karabiner backups next to `karabiner.json`).

## Failure handling

- `error: swiftc/python3/codesign not found`: install Xcode Command Line Tools.
- `error: ... karabiner.json is not valid JSON`: do not overwrite the user's
  config; ask them to fix or inspect it first.
- `verify.sh` fails with "only one HideKit Karabiner rule is present": re-run
  `./install.sh --karabiner`.
- `verify.sh` fails on standalone LaunchAgent: re-run `./install.sh --standalone`
  and inspect `launchctl print gui/$(id -u)/com.yashwanth.hidekit`.
- `error: could not clone ... mac-hide-tools` during karabiner-config install:
  check network access, or set `MAC_HIDE_TOOLS_DIR` to a local mac-hide-tools
  checkout, then re-run.
- If shortcuts do not respond after verification passes, confirm
  Karabiner-Elements is running, has Input Monitoring permission, and restart it
  once to reload the config. If Option+Z hides apps but does not close Finder
  windows, Finder Automation is not approved yet.

## Do not do

- Do not delete or rewrite unrelated Karabiner rules, scripts, or backups.
- Do not install the standalone LoginAgent together with HideKit Karabiner rules.
- Do not claim the Finder Automation or System Events permissions are granted
  until the user has approved the prompt or enabled them in System Settings.
- Do not use `sudo` unless a package installer explicitly requires it and the
  user approves.
