# AGENTS.md

Instructions for AI agents asked to install this repo on a Mac.

## Goal

Install **HideKit**, one native app bundle/CLI, and wire window-hiding shortcuts:

- **Command+H** hides the frontmost app, including the last visible app, using
  Karabiner-Elements to run `HideKit hide-front` as a one-shot command. HideKit
  handles Finder internally: when Finder is frontmost and another visible app
  exists, it hides Finder normally. Only when Finder is the last visible app
  (macOS refuses to hide it then) does it launch `HideKit hide-all` through
  LaunchServices to close all Finder windows like Finder Command+Q. Non-regular
  apps (launchers and menu bar utilities) are skipped by HideKit and excluded
  from the Karabiner rule so Command+H reaches them.
- **Option+Q** hides every other app and closes Finder windows, leaving Finder
  in front. Karabiner-Elements launches `HideKit hide-all` as a one-shot
  command through LaunchServices (`/usr/bin/open -g -n -a
  /Applications/HideKit.app --args hide-all`), which makes macOS attribute
  Finder Automation to HideKit itself instead of Karabiner's background helper.
- In Karabiner mode **no HideKit process stays running**: no Dock icon, no menu
  bar item, no LoginAgent. Karabiner launches the helper per keypress.
- For Macs without Karabiner, `--standalone` installs the same app as an
  invisible accessory (`LSUIElement`) LoginAgent that registers Option+Q with
  macOS as a global hotkey (no Karabiner involved). It still has no Dock or
  menu bar icon, but only provides Option+Q; Command+H requires Karabiner.

## Supported environment

- macOS 14 or newer. This repo does not support Windows or Linux.
- Xcode Command Line Tools (`swiftc`, `python3`, `codesign`; plus `git` to
  clone this repo). Full Xcode is optional: when `actool` is available the
  build compiles `hidekit/Resources/AppIcon.icon` for the Liquid Glass icon
  variants; otherwise it uses the checked-in `hidekit/Resources/AppIcon.icns`.
- Karabiner-Elements for Command+H and for the recommended no-process setup.
  Without it, `--standalone` provides Option+Q only.

## Icon

Keep the app icon simple and made from SF Symbols rendered as PNGs, with no
custom SVG artwork. The palette is monochromatic and neutral: a graphite
background gradient (lighter in light appearance, deeper in dark appearance)
under a white `circle.fill` dot. The foreground glyph is a `glass: true` layer
in the Icon Composer document
(`hidekit/Resources/AppIcon.icon/icon.json`), with `refractivity` enabled so
macOS renders real Liquid Glass for light, dark, tinted, and clear
appearances. `build.sh` copies both `AppIcon.icns` and
`Assets.car` into the bundle; refresh `hidekit/Resources/AppIcon.icns` when the
Icon Composer document changes so command-line-tools-only builds still have an
icon.

## Agent install procedure

Run these steps in order from a shell on the target Mac.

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
   git clone https://github.com/yashwanth941v/hidekit.git
   cd hidekit
   ./install.sh --karabiner
   ```

   `install.sh` is non-interactive, idempotent, and safe to re-run. It builds
   `HideKit.app`, installs it to `/Applications` (or `~/Applications` if
   `/Applications` is not writable), stops and removes legacy `HideAll.app`,
   `com.yashwanth.hideall`, and `~/.config/karabiner/bin/hide-front`, then adds
   Command+H and Option+Q rules at the top of every profile in
   `~/.config/karabiner/karabiner.json` without touching other rules. Existing
   config is backed up first to
   `karabiner.json.bak-before-hidekit-<timestamp>`. The app is staged before the
   old bundle is replaced, and it does not install a LoginAgent.

   If no Apple Development, Developer ID Application, or Mac Developer signing
   identity is found, the build signs ad-hoc and prints a warning; macOS may
   then drop Finder Automation permission after every rebuild.

   Use `./install.sh --standalone` only when the user does not have and does not
   want Karabiner-Elements (Option+Q only, invisible LoginAgent). Do not use
   standalone together with Karabiner rules: that would double-fire Option+Q.

4. Verify automated installation state:

   ```sh
   ./verify.sh
   ```

   It must exit 0. It checks HideKit runs, legacy HideAll is gone, and
   either the Karabiner rules invoke HideKit in every profile (Command+H
   directly with launcher exclusions, Option+Q via `open`), Karabiner-Elements
   is installed and its console user server is running, and there is no
   LoginAgent/process, or standalone LoginAgent state is valid.

5. Tell the user about the manual permission steps that scripts cannot approve:

   - Open Karabiner-Elements and approve Input Monitoring and its driver
     extension prompts if this is a fresh install.
   - With a Finder window open, press **Option+Q** and approve the macOS
     Automation prompt for **Finder** (it should name **HideKit**). If no prompt
     appears and Finder windows do not close, enable Finder for HideKit in
     System Settings > Privacy & Security > Automation.

6. Smoke tests:

   - **Command+H** with any app frontmost hides it. If it was the last visible
     app, Finder becomes visible and frontmost.
   - **Command+H** with Finder frontmost and another app visible hides Finder
     normally (its windows stay open). When Finder is the last visible app,
     Command+H closes all Finder windows via HideKit's Finder Automation and
     Finder stays as the shell.
   - **Option+Q** hides every other app and closes Finder windows, leaving
     Finder in front.

## Switching modes

```sh
./install.sh --karabiner   # remove LoginAgent, switch Option+Q to Karabiner
./install.sh --standalone  # stop Karabiner HideKit rules, load Option+Q LoginAgent
```

Never leave both active: verify scripts fail if HideKit standalone mode and
Karabiner rules would both handle Option+Q.

## Useful commands

- HideKit version/help: `/Applications/HideKit.app/Contents/MacOS/HideKit --version`
- Show HideKit rules:
  `python3 -c 'import json,os; d=json.load(open(os.path.expanduser("~/.config/karabiner/karabiner.json"))); [print(p.get("name"), r.get("description")) for p in d["profiles"] for r in p["complex_modifications"]["rules"][:2]]'`
- Check standalone LoginAgent (if used):
  `launchctl print gui/$(id -u)/com.yashwanth.hidekit | head -20`
- Uninstall HideKit and its Karabiner rules:
  `./uninstall.sh` (leaves timestamped Karabiner backups next to `karabiner.json`).

## Failure handling

- `error: swiftc/python3/codesign not found`: install Xcode Command Line Tools.
- `error: ... karabiner.json is not valid JSON`: do not overwrite the user's
  config; ask them to fix or inspect it first.
- `verify.sh` reports HideKit rules missing/outdated in a profile: re-run
  `./install.sh --karabiner` to add them to every profile.
- `verify.sh` reports Karabiner-Elements is not running: open
  Karabiner-Elements so the rules take effect.
- `warning: HideKit.app was signed ad-hoc`: add an Apple Development, Developer
  ID Application, or Mac Developer identity, or re-approve Finder Automation
  after each rebuild.
- `verify.sh` fails on standalone LaunchAgent: re-run `./install.sh --standalone`
  and inspect `launchctl print gui/$(id -u)/com.yashwanth.hidekit`.
- If shortcuts do not respond after verification passes, confirm
  Karabiner-Elements is running, has Input Monitoring permission, and restart it
  once to reload the config. If Option+Q hides apps but does not close Finder
  windows, Finder Automation is not approved yet.

## Do not do

- Do not delete or rewrite unrelated Karabiner rules, scripts, or backups.
- Do not install the standalone LoginAgent together with HideKit Karabiner rules.
- Do not claim the Finder Automation or System Events permissions are granted
  until the user has approved the prompt or enabled them in System Settings.
- Do not use `sudo` unless a package installer explicitly requires it and the
  user approves.
