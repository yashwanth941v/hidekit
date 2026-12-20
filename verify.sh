#!/bin/zsh
# Verifies that mac-hide-tools is installed on this Mac.
# Exit code 0 means all automated checks passed.
set -u

cd "${0:A:h}"

fail=0
ok() { print "ok: $*" }
bad() { print -u2 "FAIL: $*"; fail=1 }

if [[ "$(uname -s)" != "Darwin" ]]; then
    bad "this installer only supports macOS"
    exit 1
fi

HELPER="$HOME/.config/karabiner/bin/hide-front"
if [[ -x "$HELPER" ]]; then
    ok "helper executable: $HELPER"
else
    bad "helper missing or not executable: $HELPER"
fi

KARABINER_JSON="$HOME/.config/karabiner/karabiner.json"
if [[ -f "$KARABINER_JSON" ]]; then
    if python3 - "$KARABINER_JSON" "$HELPER" <<'PY'
import json
import shlex
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
expected_helper = Path(sys.argv[2]).expanduser()
data = json.loads(config_path.read_text(encoding="utf-8"))
profiles = data.get("profiles")
if not isinstance(profiles, list) or not profiles:
    raise SystemExit("no Karabiner profiles found")

description = "Command + H: hide the frontmost app, including the last visible app"
found = False
for profile in profiles:
    if not isinstance(profile, dict) or profile.get("selected") is not True:
        continue
    rules = profile.get("complex_modifications", {}).get("rules", [])
    for rule in rules:
        if not isinstance(rule, dict) or rule.get("description") != description:
            continue
        for manipulator in rule.get("manipulators", []):
            events = (manipulator.get("to") or []) + (manipulator.get("to_if_alone") or []) + (manipulator.get("to_if_held_down") or [])
            for event in events:
                command = event.get("shell_command") if isinstance(event, dict) else None
                if not command:
                    continue
                parts = shlex.split(command)
                if parts and Path(parts[0]).expanduser() == expected_helper:
                    found = True
    if not found:
        raise SystemExit("selected profile does not contain the Command+H HideFront rule")
    break
else:
    raise SystemExit("no selected Karabiner profile found")

if not found:
    raise SystemExit("Command+H rule does not invoke the expected helper")
PY
    then
        ok "Karabiner rule loaded and points at the helper"
    else
        bad "Karabiner rule missing or points somewhere else in $KARABINER_JSON"
    fi
else
    bad "Karabiner config missing: $KARABINER_JSON"
fi

APP="/Applications/HideAll.app"
[[ -d "$APP" ]] || APP="$HOME/Applications/HideAll.app"
if [[ -d "$APP" ]]; then
    ok "HideAll app installed: $APP"
else
    bad "HideAll.app not found in /Applications or ~/Applications"
fi

PLIST="$HOME/Library/LaunchAgents/com.yashwanth.hideall.plist"
if [[ -f "$PLIST" ]]; then
    ok "HideAll LaunchAgent file present"
else
    bad "HideAll LaunchAgent missing: $PLIST"
fi

if launchctl print "gui/$(id -u)/com.yashwanth.hideall" >/dev/null 2>&1; then
    ok "HideAll LaunchAgent loaded"
else
    bad "HideAll LaunchAgent is not loaded in gui/$(id -u)"
fi

if pgrep -x HideAll >/dev/null 2>&1; then
    ok "HideAll process is running"
else
    bad "HideAll process is not running"
fi

print ""
print "Manual permission checks (macOS does not expose these to scripts):"
print "  - Karabiner-Elements needs Input Monitoring and its driver approved."
print "  - Option+Z with a Finder window open must have HideAll Finder Automation approved."

if [[ "$fail" -ne 0 ]]; then
    print -u2 ""
    print -u2 "Verification failed."
    exit 1
fi

print ""
print "All automated checks passed."
