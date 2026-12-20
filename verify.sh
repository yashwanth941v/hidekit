#!/bin/zsh
# Verifies that HideKit is installed on this Mac.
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

APP_PATH=""
if [[ -n "${HIDEKIT_APP_DIR:-}" ]]; then
    APP_PATH="${HIDEKIT_APP_DIR:A}/HideKit.app"
else
    for candidate in "/Applications/HideKit.app" "$HOME/Applications/HideKit.app"; do
        if [[ -d "$candidate" ]]; then
            APP_PATH="$candidate"
            break
        fi
    done
fi
BIN="$APP_PATH/Contents/MacOS/HideKit"

if [[ -n "$APP_PATH" && -d "$APP_PATH" ]]; then
    ok "HideKit app installed: $APP_PATH"
else
    bad "HideKit.app not found in /Applications or ~/Applications"
fi

if [[ -x "$BIN" ]]; then
    ok "HideKit executable: $BIN"
    if version="$("$BIN" --version 2>/dev/null)"; then
        ok "HideKit responds ($version)"
    else
        bad "HideKit executable does not respond to --version"
    fi
else
    bad "HideKit executable missing or not executable: $BIN"
fi

CONFIG="$HOME/.config/karabiner/karabiner.json"
cmd_h=no
option_z=no
if [[ -f "$CONFIG" ]]; then
    result="$(python3 - "$CONFIG" "$BIN" <<'PY'
import json
import shlex
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
binary = Path(sys.argv[2]).expanduser()
app_path = str(binary.parent.parent.parent)
data = json.loads(config_path.read_text(encoding="utf-8"))
profiles = data.get("profiles")
if not isinstance(profiles, list) or not profiles:
    raise SystemExit("no Karabiner profiles found")

description_map = {
    "Command + H: hide the frontmost app, including the last visible app": "hide-front",
    "Option + Z: close Finder windows and hide all other apps": "hide-all",
}
found = {value: False for value in description_map.values()}

for profile in profiles:
    if not isinstance(profile, dict) or profile.get("selected") is not True:
        continue
    rules = profile.get("complex_modifications", {}).get("rules", [])
    if not isinstance(rules, list):
        continue
    for rule in rules:
        if not isinstance(rule, dict):
            continue
        expected_arg = description_map.get(rule.get("description"))
        if expected_arg is None:
            continue
        for manipulator in rule.get("manipulators", []):
            if not isinstance(manipulator, dict):
                continue
            events = []
            for key in ("to", "to_if_alone", "to_if_held_down"):
                events.extend(manipulator.get(key) or [])
            for event in events:
                command = event.get("shell_command") if isinstance(event, dict) else None
                if not isinstance(command, str):
                    continue
                try:
                    parts = shlex.split(command)
                except ValueError:
                    continue
                paths = [str(Path(part).expanduser()) for part in parts]
                if expected_arg == "hide-front":
                    matched = paths == [str(binary), "hide-front"]
                else:
                    matched = paths == [
                        "/usr/bin/open",
                        "-g",
                        "-n",
                        "-a",
                        app_path,
                        "--args",
                        "hide-all",
                    ]
                if matched:
                    found[expected_arg] = True
    break
else:
    raise SystemExit("no selected Karabiner profile found")

print(f"hide-front={'yes' if found['hide-front'] else 'no'}")
print(f"hide-all={'yes' if found['hide-all'] else 'no'}")
PY
)"
    rc=$?
    if [[ $rc -ne 0 ]]; then
        bad "Karabiner config check failed: $CONFIG"
    else
        while IFS='=' read -r key value; do
            case "$key" in
                hide-front) cmd_h="$value" ;;
                hide-all) option_z="$value" ;;
            esac
        done <<< "$result"
        if [[ "$cmd_h" == yes && "$option_z" == yes ]]; then
            if python3 - "$CONFIG" "$BIN" <<'PY'
import json
import shlex
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
binary = str(Path(sys.argv[2]).expanduser())
data = json.loads(config_path.read_text(encoding="utf-8"))
rule = next(
    (
        item
        for profile in data.get("profiles", [])
        if isinstance(profile, dict) and profile.get("selected") is True
        for item in (profile.get("complex_modifications", {}).get("rules") or [])
        if isinstance(item, dict)
        and item.get("description") == "Command + H: hide the frontmost app, including the last visible app"
    ),
    None,
)
if rule is None:
    raise SystemExit("missing Command+H rule")
finder_branch = False
non_finder_branch = False
for manipulator in rule.get("manipulators", []):
    if not isinstance(manipulator, dict):
        continue
    conditions = {
        condition.get("type"): condition
        for condition in (manipulator.get("conditions") or [])
        if isinstance(condition, dict)
    }
    finder_condition = conditions.get("frontmost_application_if")
    non_finder_condition = conditions.get("frontmost_application_unless")
    to_events = [event for event in (manipulator.get("to") or []) if isinstance(event, dict)]
    if isinstance(finder_condition, dict) and "^com\\.apple\\.finder$" in (finder_condition.get("bundle_identifiers") or []):
        app_path = str(Path(binary).parent.parent.parent)
        expected_hide = f"{shlex.quote(binary)} hide-front"
        expected_close = (
            f"else /usr/bin/open -g -n -a {shlex.quote(app_path)} --args hide-all; fi"
        )
        for event in to_events:
            command = event.get("shell_command")
            if not isinstance(command, str):
                continue
            checks_visible = (
                'count (every application process whose background only is false '
                'and visible is true and name is not "Finder")' in command
            )
            hides_when_other_visible = f"then {expected_hide}; else " in command
            closes_windows_when_last = expected_close in command
            if (
                checks_visible
                and hides_when_other_visible
                and closes_windows_when_last
                and "keystroke" not in command
            ):
                finder_branch = True
    if isinstance(non_finder_condition, dict) and "^com\\.apple\\.finder$" in (non_finder_condition.get("bundle_identifiers") or []):
        for event in to_events:
            command = event.get("shell_command")
            if not isinstance(command, str):
                continue
            try:
                parts = shlex.split(command)
            except ValueError:
                continue
            if len(parts) == 2 and str(Path(parts[0]).expanduser()) == binary and parts[1] == "hide-front":
                non_finder_branch = True
if not finder_branch:
    raise SystemExit("Command+H rule is missing the Finder deny-last-app branch")
if not non_finder_branch:
    raise SystemExit("Command+H rule is missing the non-Finder HideKit hide-front branch")
PY
            then
                mode=karabiner
                ok "Karabiner rules loaded and point at HideKit (Command+H, Option+Z)"
                ok "Finder Command+H hides Finder when another app is visible and closes Finder windows when Finder is the last visible app"
            else
                mode=broken
                bad "Command+H rule is missing the Finder or non-Finder branch"
            fi
        elif [[ "$cmd_h" == no && "$option_z" == no ]]; then
            mode=standalone
            ok "No HideKit Karabiner rules (standalone mode)"
        else
            mode=broken
            bad "only one HideKit Karabiner rule is present (Command+H=$cmd_h, Option+Z=$option_z)"
        fi
    fi
else
    mode=standalone
fi

OLD_PLIST="$HOME/Library/LaunchAgents/com.yashwanth.hideall.plist"
NEW_PLIST="$HOME/Library/LaunchAgents/com.yashwanth.hidekit.plist"

if [[ -f "$OLD_PLIST" ]]; then
    bad "legacy HideAll LaunchAgent still present: $OLD_PLIST"
else
    ok "legacy HideAll LaunchAgent removed"
fi
if launchctl print "gui/$(id -u)/com.yashwanth.hideall" >/dev/null 2>&1; then
    bad "legacy HideAll LaunchAgent is still loaded"
else
    ok "legacy HideAll LaunchAgent not loaded"
fi
if pgrep -x HideAll >/dev/null 2>&1; then
    bad "legacy HideAll process is still running"
else
    ok "legacy HideAll process not running"
fi
LEGACY_APP_FOUND=0
if [[ -n "${HIDEKIT_APP_DIR:-}" ]]; then
    [[ -d "${HIDEKIT_APP_DIR:A}/HideAll.app" ]] && LEGACY_APP_FOUND=1
else
    [[ -d "/Applications/HideAll.app" || -d "$HOME/Applications/HideAll.app" ]] && LEGACY_APP_FOUND=1
fi
if [[ "$LEGACY_APP_FOUND" -eq 1 ]]; then
    bad "legacy HideAll.app is still installed"
else
    ok "legacy HideAll.app removed"
fi

if [[ "${mode:-}" == karabiner ]]; then
    if [[ -f "$NEW_PLIST" ]]; then
        bad "HideKit standalone LaunchAgent present in Karabiner mode: $NEW_PLIST"
    else
        ok "no HideKit LoginAgent (Karabiner mode uses no background process)"
    fi
    if launchctl print "gui/$(id -u)/com.yashwanth.hidekit" >/dev/null 2>&1; then
        bad "HideKit standalone agent is loaded in Karabiner mode (would double-fire Option+Z)"
    else
        ok "HideKit standalone agent not loaded"
    fi
    if pgrep -x HideKit >/dev/null 2>&1; then
        bad "HideKit daemon is running in Karabiner mode"
    else
        ok "no HideKit daemon process running"
    fi
elif [[ "${mode:-}" == standalone ]]; then
    if [[ -f "$NEW_PLIST" ]]; then
        ok "HideKit standalone LaunchAgent file present"
    else
        bad "HideKit standalone LaunchAgent missing: $NEW_PLIST"
    fi
    if launchctl print "gui/$(id -u)/com.yashwanth.hidekit" >/dev/null 2>&1; then
        ok "HideKit standalone LaunchAgent loaded"
    else
        bad "HideKit standalone LaunchAgent is not loaded"
    fi
    if pgrep -x HideKit >/dev/null 2>&1; then
        ok "HideKit daemon process is running"
    else
        bad "HideKit daemon process is not running"
    fi
fi

print ""
print "Manual permission checks (macOS does not expose these to scripts):"
if [[ "$mode" == "karabiner" ]]; then
    print "  - Karabiner-Elements needs Input Monitoring and its driver approved."
fi
print "  - Option+Z needs Finder Automation approved for HideKit."

if [[ "$fail" -ne 0 ]]; then
    print -u2 ""
    print -u2 "Verification failed."
    exit 1
fi

print ""
print "All automated checks passed."
