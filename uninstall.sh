#!/bin/zsh
# Removes HideKit, any legacy HideAll leftovers, HideKit's Karabiner rules,
# and the helper scripts installed into ~/.config/karabiner.
# Custom Karabiner rules in karabiner.json are left in place; restore a backup
# next to karabiner.json to roll those back as well.
set -euo pipefail
cd "${0:A:h}"

KARABINER_CONFIG="${KARABINER_JSON:-$HOME/.config/karabiner/karabiner.json}"
KARABINER_CONFIG="${KARABINER_CONFIG:A}"
KARABINER_DIR="${KARABINER_CONFIG:h}"
export KARABINER_JSON="$KARABINER_CONFIG"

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
rm -f "$KARABINER_DIR/bin/hide-front" "$HOME/.config/karabiner/bin/hide-front"
rmdir "$KARABINER_DIR/bin" "$HOME/.config/karabiner/bin" 2>/dev/null || true

print "==> Removing Karabiner helper scripts"
rm -f \
    "$KARABINER_DIR/kb-backlight.sh" \
    "$KARABINER_DIR/kb-brightness" \
    "$KARABINER_DIR/toggle-app.sh"

print ""
print "Done. Karabiner config backups were left next to karabiner.json."
