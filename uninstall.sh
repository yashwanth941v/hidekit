#!/bin/zsh
# Removes HideAll, its LaunchAgent, the HideFront helper, and its Karabiner rule.
set -euo pipefail
cd "${0:A:h}"

UID_NUM="$(id -u)"
AGENT_LABEL="com.yashwanth.hideall"
AGENT_PLIST="$HOME/Library/LaunchAgents/$AGENT_LABEL.plist"

print "==> Stopping and removing HideAll"
launchctl bootout "gui/$UID_NUM/$AGENT_LABEL" >/dev/null 2>&1 || true
pkill -x HideAll >/dev/null 2>&1 || true
rm -f "$AGENT_PLIST"
rm -rf "/Applications/HideAll.app" "$HOME/Applications/HideAll.app"

print "==> Removing Command+H rule and helper"
python3 karabiner/manage_rule.py uninstall
rm -f "$HOME/.config/karabiner/bin/hide-front"
rmdir "$HOME/.config/karabiner/bin" 2>/dev/null || true

print ""
print "Done. Karabiner config backups were left next to karabiner.json."
