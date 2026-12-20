#!/bin/zsh
# Installs HideKit and the complete custom Karabiner-Elements setup:
#   - HideKit.app (Command+H and Option+Z helpers)
#   - 12 Karabiner rules (Command+H, Option+Z, Finder Command+Q, Safari,
#     Hyper Key, Fn tap, keyboard backlight), Fn function keys and preferences
#   - kb-backlight.sh, toggle-app.sh, and the locally built kb-brightness
# For Macs without Karabiner, --standalone runs HideKit as an invisible
# LoginAgent that listens for Option+Z (no Dock icon, no menu bar icon).
set -euo pipefail
cd "${0:A:h}"

usage() {
    print "Usage: ./install.sh [--karabiner | --standalone | --app-only]"
    print ""
    print "  --karabiner   Install HideKit.app and the complete custom Karabiner setup"
    print "                (scripts, kb-brightness, 12 rules: 10 custom + Command+H"
    print "                and Option+Z). No HideKit process stays running. This is"
    print "                the default when Karabiner-Elements (or its config) is present."
    print "  --standalone  Install HideKit.app as an invisible Option+Z LoginAgent."
    print "                No HideKit Karabiner rules are installed. This is the"
    print "                default when Karabiner-Elements is absent."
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

KARABINER_CONFIG="${KARABINER_JSON:-$HOME/.config/karabiner/karabiner.json}"
KARABINER_CONFIG="${KARABINER_CONFIG:A}"
KARABINER_DIR="${KARABINER_CONFIG:h}"
export KARABINER_JSON="$KARABINER_CONFIG"

if [[ "$MODE" == "auto" ]]; then
    if [[ -d "/Applications/Karabiner-Elements.app" || -f "$KARABINER_CONFIG" ]]; then
        MODE=karabiner
    else
        MODE=standalone
    fi
fi

TOOLS=(swiftc python3 codesign)
if [[ "$MODE" == "karabiner" ]]; then
    TOOLS+=(clang)
fi
for tool in "${TOOLS[@]}"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        print -u2 "error: $tool not found. Install Xcode Command Line Tools first:"
        print -u2 "  xcode-select --install"
        exit 1
    fi
done

print "==> Building HideKit"
./hidekit/build.sh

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
rm -rf "$APP_PATH"
cp -R "hidekit/build/HideKit.app" "$APP_PATH"
chmod +x "$HIDEKIT_BIN"
export HIDEKIT_BIN

case "$MODE" in
    karabiner)
        print "==> Installing helper scripts into $KARABINER_DIR"
        mkdir -p "$KARABINER_DIR"
        install -m 755 scripts/kb-backlight.sh "$KARABINER_DIR/kb-backlight.sh"
        install -m 755 scripts/toggle-app.sh "$KARABINER_DIR/toggle-app.sh"

        print "==> Building kb-brightness"
        clang -fobjc-arc -O2 -framework Foundation \
            -o "$KARABINER_DIR/kb-brightness" scripts/kb-brightness.m
        chmod 755 "$KARABINER_DIR/kb-brightness"

        print "==> Installing Karabiner configuration (12 rules)"
        python3 karabiner/install_config.py \
            "$KARABINER_CONFIG" karabiner/karabiner.json.template "$HIDEKIT_BIN"

        if [[ ! -d "/Applications/Karabiner-Elements.app" ]]; then
            print -u2 "warning: Karabiner-Elements is not installed in /Applications."
            print -u2 "         Install it with: brew install --cask karabiner-elements"
            print -u2 "         Then open Karabiner-Elements once and approve its permissions."
        fi
        ;;
    standalone)
        print "==> Removing HideKit rules from Karabiner config (standalone mode)"
        python3 karabiner/manage_rules.py uninstall
        print "==> Installing Option+Z LoginAgent $NEW_PLIST"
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
        print "Mode: Karabiner (12 rules; no HideKit process runs in the background)"
        print ""
        print "Next steps:"
        print "  1. Open Karabiner-Elements once and approve Input Monitoring and driver"
        print "     prompts if you have not already."
        print "  2. Allow karabiner_console_user_server to control System Events when macOS"
        print "     asks (needed for Finder Command+Q)."
        print "  3. With a Finder window open, press Option+Z. When macOS asks whether HideKit"
        print "     may control Finder, click OK."
        print "  4. Run ./verify.sh"
        ;;
    standalone)
        print "Mode: standalone (Option+Z via an invisible LoginAgent; no Dock or menu bar icon)"
        print ""
        print "Next steps:"
        print "  1. With a Finder window open, press Option+Z. When macOS asks whether HideKit"
        print "     may control Finder, click OK."
        print "  2. Command+H needs Karabiner-Elements. Install it, then re-run:"
        print "       ./install.sh --karabiner"
        print "     to install the full setup and switch from the LoginAgent to Karabiner rules."
        print "  3. Run ./verify.sh"
        ;;
    app-only)
        print "HideKit.app is installed at $APP_PATH."
        print "No hotkeys were wired by this mode."
        ;;
esac
