#!/bin/zsh
# Installs HideAll (Option+Z: hide all apps) and the HideFront helper used by
# Karabiner-Elements for Command+H (hide the frontmost app, even the last one).
set -euo pipefail
cd "${0:A:h}"

if [[ "$(uname -s)" != "Darwin" ]]; then
    print -u2 "error: mac-hide-tools only supports macOS."
    exit 1
fi

for tool in clang swiftc python3 codesign; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        print -u2 "error: $tool not found. Install Xcode Command Line Tools first:"
        print -u2 "  xcode-select --install"
        exit 1
    fi
done

print "==> Building and installing HideFront (Command+H helper)"
./hide-front/build.sh --install

print "==> Building HideAll"
./hide-all/build.sh

if [[ -w /Applications ]]; then
    APP_DIR=/Applications
else
    APP_DIR="$HOME/Applications"
    mkdir -p "$APP_DIR"
fi
APP_PATH="$APP_DIR/HideAll.app"

AGENT_LABEL="com.yashwanth.hideall"
AGENT_PLIST="$HOME/Library/LaunchAgents/$AGENT_LABEL.plist"
UID_NUM="$(id -u)"

print "==> Installing HideAll.app to $APP_PATH"
# Stop the old background app before replacing its bundle.
launchctl bootout "gui/$UID_NUM/$AGENT_LABEL" >/dev/null 2>&1 || true
pkill -x HideAll >/dev/null 2>&1 || true
for _ in {1..20}; do
    pgrep -x HideAll >/dev/null 2>&1 || break
    sleep 0.05
done
rm -rf "$APP_PATH"
cp -R "hide-all/build/HideAll.app" "$APP_PATH"

print "==> Installing LaunchAgent $AGENT_PLIST"
mkdir -p "$HOME/Library/LaunchAgents"
python3 - "$APP_PATH" "hide-all/com.yashwanth.hideall.plist" "$AGENT_PLIST" <<'PY'
import sys
from pathlib import Path

app_path, source, destination = sys.argv[1:4]
text = Path(source).read_text(encoding="utf-8")
Path(destination).write_text(
    text.replace("/Applications/HideAll.app", app_path), encoding="utf-8"
)
PY
chmod 644 "$AGENT_PLIST"

launchctl bootout "gui/$UID_NUM/$AGENT_LABEL" >/dev/null 2>&1 || true
if ! launchctl bootstrap "gui/$UID_NUM" "$AGENT_PLIST"; then
    sleep 0.5
    launchctl bootstrap "gui/$UID_NUM" "$AGENT_PLIST"
fi

print "==> Adding Command+H rule to Karabiner-Elements"
if [[ ! -d "/Applications/Karabiner-Elements.app" ]]; then
    print -u2 "warning: Karabiner-Elements is not installed in /Applications."
    print -u2 "         Install it with: brew install --cask karabiner-elements"
    print -u2 "         Then open Karabiner-Elements once and approve its permissions."
fi
python3 karabiner/manage_rule.py install

print ""
print "Done."
print ""
print "Next steps:"
print "  1. Open Karabiner-Elements once and approve its permissions if you have not already."
print "  2. Press Option+Z with a Finder window open. When macOS asks whether HideAll"
print "     may control Finder, click OK."
print "  3. Command+H hides the frontmost app. Option+Z closes Finder windows and hides"
print "     all other apps."
