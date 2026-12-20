# AGENTS.md

Instructions for AI agents asked to install this repo on a Mac. Everything is
in this single repository: HideKit.app, its Command+H and Option+Z rules, the
10 custom Karabiner rules, Fn remaps, helper scripts, and keyboard backlight
support. The old `karabiner-config` repository is archived; do not clone or use
it.

## Goal

Install **HideKit** and the complete custom Karabiner-Elements setup:

- **Command+H** hides the frontmost app, including the last visible app, using
  a Karabiner-Elements rule that runs `HideKit hide-front` as a one-shot
  command. HideKit handles Finder internally: when Finder is frontmost and
  another visible app exists, it hides Finder normally. Only when Finder is the
  last visible app (macOS refuses to hide it then) does it launch
  `HideKit hide-all` through LaunchServices to close all Finder windows like
  Finder Command+Q.
- **Option+Z** closes Finder windows, brings Finder forward, and hides all other
  apps via a Karabiner-Elements rule that launches `HideKit hide-all` through
  LaunchServices (`/usr/bin/open -g -n -a /Applications/HideKit.app --args
  hide-all`) as a one-shot command. LaunchServices launch is what makes macOS
  attribute Finder Automation to HideKit itself, so Karabiner's background
  helper does not need Finder Automation permission.
- **10 custom Karabiner rules**: Finder Command+Q, Safari shortcuts, Caps Lock
  Hyper Key + HJKL arrows, §/± mapping, Shift+Delete, Fn tap/hold, Option+F1/F2
  keyboard backlight.
- **Helper files** in `~/.config/karabiner/`: `kb-backlight.sh`,
  `toggle-app.sh`, and the locally built `kb-brightness`.
- In Karabiner mode **no HideKit process stays running**: no Dock icon, no menu
  bar item, no LoginAgent. Karabiner launches the helper per keypress.
- For Macs without Karabiner, `--standalone` installs the same app as an
  invisible accessory (`LSUIElement`) LoginAgent that listens for Option+Z. It
  still has no Dock or menu bar icon. Command+H and the custom rules require
  Karabiner.

## Supported environment

- macOS 14 or newer. This repo does not support Windows or Linux.
- Xcode Command Line Tools: `clang`, `swiftc`, `python3`, `git`, `codesign`.
- Karabiner-Elements for the full setup and for Command+H.
- Network access to clone this repository.
- Homebrew is optional; if it is unavailable, the user must install
  Karabiner-Elements manually from https://karabiner-elements.pqrs.org.

## Agent install procedure

Run these steps in order from a shell on the target Mac.

1. Confirm macOS and build tools:

   ```sh
   uname -s
   xcode-select -p
   command -v clang swiftc python3 git codesign
   ```

   If `xcode-select -p` fails, ask the user to run
   `xcode-select --install` (it opens a GUI installer and may need their
   approval). Do not pretend the install succeeded without the tools. On a
   completely fresh Mac, `git` also needs these tools first.

2. Make sure Karabiner-Elements is installed for the full setup:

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

3. Clone and install this repo:

   ```sh
   git clone https://github.com/yashwanth941v/hidekit.git
   cd hidekit
   ./install.sh --karabiner
   ```

   `./install.sh` is non-interactive, idempotent, and safe to re-run. Use
   `--karabiner` explicitly for the full setup, or plain `./install.sh` to let
   it choose: `--karabiner` if Karabiner-Elements or `karabiner.json` exists,
   otherwise `--standalone`.

   In Karabiner mode `install.sh`:

   - builds `HideKit.app` and installs it to `/Applications` (or
     `~/Applications` if `/Applications` is not writable),
   - stops and removes legacy `HideAll.app`, `com.yashwanth.hideall`, the
     standalone HideKit LoginAgent, and the old
     `~/.config/karabiner/bin/hide-front` helper,
   - copies `kb-backlight.sh` and `toggle-app.sh` into `~/.config/karabiner/`
     and builds `kb-brightness` there from `scripts/kb-brightness.m`,
   - renders `karabiner/karabiner.json.template` (10 custom rules, Fn remaps,
     preferences, shell-quoted script paths) and inserts HideKit's Command+H and
     Option+Z rules at the top, writing `~/.config/karabiner/karabiner.json`
     with 12 rules total.

   Important: the installer **replaces** `~/.config/karabiner/karabiner.json`
   after backing the old file up to
   `karabiner.json.bak-before-hidekit-<timestamp>`. Tell the user if the machine
   has existing personal rules not from this setup; they are backed up before
   replacement. Re-running is safe and creates fresh timestamped backups.

   Use `./install.sh --standalone` only when the user does not have and does not
   want Karabiner-Elements (Option+Z only, invisible LoginAgent). Do not use
   standalone together with Karabiner rules: that would double-fire Option+Z.

4. Verify automated installation state:

   ```sh
   ./verify.sh
   ```

   It must exit 0. It checks HideKit.app runs, legacy HideAll is gone, and:

   - Karabiner mode: both HideKit rules point at HideKit (Command+H directly to
     `hide-front`, Option+Z via `open`), no standalone LoginAgent or HideKit
     process runs, the config has all 12 rules (including the description-less
     Caps Lock Hyper Key rule), Fn remaps, rendered script paths, and helper
     executables, and `kb-brightness` is checked.
   - Standalone mode: no HideKit Karabiner rules are present and the LoginAgent
     is present, loaded, and running.

5. Tell the user about manual permission steps that scripts cannot approve:

   - Open Karabiner-Elements and approve Input Monitoring and driver extension
     prompts on a fresh install.
   - Allow `karabiner_console_user_server` to control **System Events** when
     macOS prompts (used by the Finder Command+Q rule). If dismissed, enable it
     in System Settings > Privacy & Security > Automation.
   - With a Finder window open, press **Option+Z** once and approve the macOS
     Automation prompt for **Finder** (it should name **HideKit**). If no prompt
     appears but Finder windows do not close, enable Finder for HideKit in
     System Settings > Privacy & Security > Automation.

6. Smoke tests:

   - **Command+H** with any app frontmost hides it. If it was the last visible
     app, Finder becomes visible and frontmost.
   - **Command+H** with Finder frontmost and another app visible hides Finder
     normally (its windows stay open). When Finder is the last visible app,
     Command+H closes all Finder windows via HideKit's Finder Automation and
     Finder stays as the shell.
   - **Option+Z** with a Finder window open closes Finder windows, shows Finder,
     and hides other apps.
   - Finder Command+Q closes Finder windows, Caps Lock + H/J/K/L sends arrows,
     and Option+F1/F2 changes keyboard backlight.

## Switching modes

```sh
./install.sh --karabiner   # full setup; remove LoginAgent, install 12 rules
./install.sh --standalone  # stop Karabiner HideKit rules, load Option+Z LoginAgent
```

Never leave both active: `verify.sh` fails if standalone mode and Karabiner
rules would both handle Option+Z.

## Rollback

Backups are timestamped next to the config. To restore:

```sh
backup="$(ls -t ~/.config/karabiner/karabiner.json.bak-before-hidekit-* | head -1)"
cp "$backup" ~/.config/karabiner/karabiner.json
```

## Useful commands

- HideKit version/help: `/Applications/HideKit.app/Contents/MacOS/HideKit --version`
- Show rule descriptions:
  `python3 -c 'import json,os; d=json.load(open(os.path.expanduser("~/.config/karabiner/karabiner.json"))); [print(i, r.get("description")) for i, r in enumerate(d["profiles"][0]["complex_modifications"]["rules"])]'`
- Check standalone LoginAgent (if used):
  `launchctl print gui/$(id -u)/com.yashwanth.hidekit | head -20`
- Uninstall HideKit, its Karabiner rules, and helper scripts:
  `./uninstall.sh` (leaves timestamped Karabiner backups next to
  `karabiner.json`; custom rules stay in `karabiner.json`).

## Failure handling

- `error: clang/swiftc/python3/codesign not found`: install Xcode Command Line
  Tools with `xcode-select --install` and wait for the user to finish.
- `error: ... karabiner.json is not valid JSON`: do not overwrite the user's
  config if using `manage_rules.py`; ask them to inspect or fix it first.
- `verify.sh` fails on config or missing rules: re-run `./install.sh --karabiner`;
  the previous file is preserved in a backup.
- `verify.sh` notes `kb-brightness get failed`: expected on Macs without a
  keyboard backlight; not a failure.
- `verify.sh` fails on standalone LaunchAgent: re-run `./install.sh --standalone`
  and inspect `launchctl print gui/$(id -u)/com.yashwanth.hidekit`.
- If shortcuts do not respond after verification passes, confirm
  Karabiner-Elements is running with Input Monitoring permission and restart it
  once to reload the config. If Option+Z hides apps but does not close Finder
  windows, Finder Automation is not approved yet.

## Do not do

- Do not delete or rewrite unrelated Karabiner rules, scripts, or backups.
- Do not install the standalone LoginAgent together with HideKit Karabiner rules.
- Do not claim the Finder Automation or System Events permissions are granted
  until the user has approved the prompt or enabled them in System Settings.
- Do not use `sudo` unless a package installer explicitly requires it and the
  user approves.
- Do not copy rules or installer logic from the archived `karabiner-config`
  repo; this repository is the single source of truth.
