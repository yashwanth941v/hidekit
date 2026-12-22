#!/bin/zsh
# Installs HideKit, one native macOS tool with:
#   Command+H -> HideKit hide-front  (Karabiner-Elements, one-shot)
#   Option+Q  -> HideKit hide-all    (Karabiner-Elements, one-shot)
# For Macs without Karabiner, --standalone runs HideKit as an invisible
# LoginAgent that listens for Option+Q (no Dock icon, no menu bar icon).
set -euo pipefail
cd "${0:A:h}"

usage() {
    print "Usage: ./install.sh [--karabiner | --standalone | --app-only]"
    print ""
    print "  --karabiner   Install HideKit.app and wire both shortcuts through Karabiner."
    print "                No HideKit process stays running. This is the default when"
    print "                Karabiner-Elements (or its config) is present."
    print "  --standalone  Install HideKit.app as an invisible Option+Q LoginAgent."
    print "                No Karabiner rules are installed. This is the default when"
    print "                Karabiner-Elements is absent."
    print "  --app-only    Install HideKit.app only, without editing Karabiner rules"
    print "                or installing a LoginAgent."
}

MODE=auto
for arg in "$@"; do
    case "$arg" in
        --karabiner|--standalone|--app-only) MODE="${arg#--}" ;;
        -h|--help) usage; exit 0 ;;
        *) print -u2 "error: unknown argument: $arg"; usage; exit 64 ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    print -u2 "error: HideKit only supports macOS."
    exit 1
fi

for tool in swiftc python3 codesign; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        print -u2 "error: $tool not found. Install Xcode Command Line Tools first:"
        print -u2 "  xcode-select --install"
        exit 1
    fi
done

if [[ "$MODE" == "auto" ]]; then
    if [[ -d "/Applications/Karabiner-Elements.app" || -f "$HOME/.config/karabiner/karabiner.json" ]]; then
        MODE=karabiner
    else
        MODE=standalone
    fi
fi

print "==> Building HideKit"
./hidekit/build.sh
if codesign -dv "hidekit/build/HideKit.app" 2>&1 | grep "Signature=adhoc" >/dev/null 2>&1; then
    print -u2 "warning: HideKit.app was signed ad-hoc."
    print -u2 "         macOS may drop Finder Automation permission after every rebuild; add an"
    print -u2 "         Apple Development, Developer ID Application, or Mac Developer identity to keep it."
fi

if [[ -n "${HIDEKIT_APP_DIR:-}" ]]; then
    APP_DIR="${HIDEKIT_APP_DIR:A}"
    mkdir -p "$APP_DIR"
elif [[ -w /Applications ]]; then
    APP_DIR=/Applications
else
    APP_DIR="$HOME/Applications"
    mkdir -p "$APP_DIR"
fi
APP_PATH="$APP_DIR/HideKit.app"
HIDEKIT_BIN="$APP_PATH/Contents/MacOS/HideKit"

# Stage the new bundle before stopping anything or replacing the old app, so a
# failed copy leaves the existing HideKit.app (and Karabiner rules) working.
STAGED_APP="$APP_DIR/.HideKit.app.stage.$$"
BACKUP_APP="$APP_DIR/.HideKit.app.old.$$"
cleanup() { rm -rf "$STAGED_APP" "$BACKUP_APP"; }
trap cleanup EXIT
rm -rf "$STAGED_APP" "$BACKUP_APP"
print "==> Staging HideKit.app"
cp -R "hidekit/build/HideKit.app" "$STAGED_APP"
chmod +x "$STAGED_APP/Contents/MacOS/HideKit"

UID_NUM="$(id -u)"
OLD_LABEL="com.yashwanth.hideall"
NEW_LABEL="com.yashwanth.hidekit"
OLD_PLIST="$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
NEW_PLIST="$HOME/Library/LaunchAgents/$NEW_LABEL.plist"

print "==> Stopping legacy HideAll and any running HideKit agent"
for label in "$OLD_LABEL" "$NEW_LABEL"; do
    launchctl bootout "gui/$UID_NUM/$label" >/dev/null 2>&1 || true
done
pkill -x HideAll >/dev/null 2>&1 || true
pkill -x HideKit >/dev/null 2>&1 || true
for _ in {1..20}; do
    if ! pgrep -x HideAll >/dev/null 2>&1 && ! pgrep -x HideKit >/dev/null 2>&1; then
        break
    fi
    sleep 0.05
done
rm -f "$OLD_PLIST" "$NEW_PLIST"
rm -rf "$APP_DIR/HideAll.app"
if [[ -z "${HIDEKIT_APP_DIR:-}" ]]; then
    rm -rf "$HOME/Applications/HideAll.app"
fi
rm -f "$HOME/.config/karabiner/bin/hide-front"

print "==> Installing HideKit.app to $APP_PATH"
if [[ -e "$APP_PATH" ]]; then
    mv "$APP_PATH" "$BACKUP_APP"
fi
if ! mv "$STAGED_APP" "$APP_PATH"; then
    if [[ -e "$BACKUP_APP" && ! -e "$APP_PATH" ]]; then
        mv "$BACKUP_APP" "$APP_PATH"
    fi
    print -u2 "error: failed to install HideKit.app to $APP_PATH"
    exit 1
fi
rm -rf "$BACKUP_APP"
chmod +x "$HIDEKIT_BIN"
export HIDEKIT_BIN

case "$MODE" in
    karabiner)
        print "==> Adding Command+H and Option+Q rules to Karabiner-Elements"
        python3 karabiner/manage_rules.py install
        if [[ ! -d "/Applications/Karabiner-Elements.app" ]]; then
            print -u2 "warning: Karabiner-Elements is not installed in /Applications."
            print -u2 "         Install it with: brew install --cask karabiner-elements"
            print -u2 "         Then open Karabiner-Elements once and approve its permissions."
        fi
        ;;
    standalone)
        print "==> Removing HideKit rules from Karabiner config (standalone mode)"
        python3 karabiner/manage_rules.py uninstall
        print "==> Installing Option+Q LoginAgent $NEW_PLIST"
        mkdir -p "$HOME/Library/LaunchAgents"
        python3 - "$APP_PATH" "hidekit/com.yashwanth.hidekit.plist" "$NEW_PLIST" <<'PY'
import sys
from pathlib import Path
from xml.sax.saxutils import escape

app_path, source, destination = sys.argv[1:4]
text = Path(source).read_text(encoding="utf-8")
text = text.replace(
    "/Applications/HideKit.app",
    escape(app_path, {'"': "&quot;"}),
)
Path(destination).write_text(text, encoding="utf-8")
PY
        chmod 644 "$NEW_PLIST"
        launchctl bootout "gui/$UID_NUM/$NEW_LABEL" >/dev/null 2>&1 || true
        loaded=0
        for _ in 1 2 3; do
            if launchctl bootstrap "gui/$UID_NUM" "$NEW_PLIST" >/dev/null 2>&1; then
                loaded=1
                break
            fi
            sleep 0.5
        done
        if [[ "$loaded" -ne 1 ]] || ! launchctl print "gui/$UID_NUM/$NEW_LABEL" >/dev/null 2>&1; then
            print -u2 "error: could not load HideKit LaunchAgent $NEW_PLIST"
            exit 1
        fi
        ;;
    app-only)
        print "==> App-only mode: no Karabiner rules or LoginAgent installed"
        ;;
esac

print ""
print "Done."
print ""
case "$MODE" in
    karabiner)
        print "Mode: Karabiner (no HideKit process runs in the background)"
        print ""
        print "Next steps:"
        print "  1. Open Karabiner-Elements once and approve its permissions if you have not already."
        print "  2. With a Finder window open, press Option+Q. When macOS asks whether HideKit"
        print "     may control Finder, click OK."
        print "  3. Command+H hides the frontmost app. Option+Q hides every other app"
        print "     and closes Finder windows, leaving Finder in front."
        print "  4. In Finder, Command+H hides Finder when another app is visible; when"
        print "     Finder is the last visible app it closes all Finder windows (Finder"
        print "     stays visible as the desktop)."
        ;;
    standalone)
        print "Mode: standalone (Option+Q via an invisible LoginAgent; no Dock or menu bar icon)"
        print ""
        print "Next steps:"
        print "  1. With a Finder window open, press Option+Q. When macOS asks whether HideKit"
        print "     may control Finder, click OK."
        print "  2. Command+H needs Karabiner-Elements. Install it, then re-run:"
        print "       ./install.sh --karabiner"
        print "     to switch from the LoginAgent to Karabiner rules."
        ;;
    app-only)
        print "HideKit.app is installed at $APP_PATH."
        print "No hotkeys were wired by this mode."
        ;;
esac
