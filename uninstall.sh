#!/bin/zsh
# Removes HideKit, any legacy HideAll leftovers, and HideKit's Karabiner rules.
set -euo pipefail
cd "${0:A:h}"

UID_NUM="$(id -u)"
for label in com.yashwanth.hideall com.yashwanth.hidekit; do
    launchctl bootout "gui/$UID_NUM/$label" >/dev/null 2>&1 || true
done
pkill -x HideAll >/dev/null 2>&1 || true
pkill -x HideKit >/dev/null 2>&1 || true
rm -f \
    "$HOME/Library/LaunchAgents/com.yashwanth.hideall.plist" \
    "$HOME/Library/LaunchAgents/com.yashwanth.hidekit.plist"

print "==> Removing HideKit and legacy HideAll apps"
if [[ -n "${HIDEKIT_APP_DIR:-}" ]]; then
    APP_DIR="${HIDEKIT_APP_DIR:A}"
    rm -rf "$APP_DIR/HideKit.app" "$APP_DIR/HideAll.app"
else
    rm -rf \
        "/Applications/HideKit.app" "/Applications/HideAll.app" \
        "$HOME/Applications/HideKit.app" "$HOME/Applications/HideAll.app"
fi

print "==> Removing HideKit Karabiner rules and legacy helper"
python3 karabiner/manage_rules.py uninstall
rm -f "$HOME/.config/karabiner/bin/hide-front"
rmdir "$HOME/.config/karabiner/bin" 2>/dev/null || true

print ""
print "Done. Karabiner config backups were left next to karabiner.json."
