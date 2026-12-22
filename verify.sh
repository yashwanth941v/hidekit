#!/bin/zsh
# Verifies that HideKit is installed on this Mac.
# Exit code 0 means all automated checks passed.
set -u

cd "${0:A:h}"

fail=0
mode=broken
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
option_q=no
managed=0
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
    "Option + Q: close Finder windows and hide all other apps": "hide-all",
}
legacy_option_z = "Option + Z: close Finder windows and hide all other apps"
legacy_found = False
managed = []
missing = []
any_present = False

for index, profile in enumerate(profiles, start=1):
    if not isinstance(profile, dict):
        continue
    name = profile.get("name") or f"profile {index}"
    rules = profile.get("complex_modifications", {}).get("rules", [])
    if not isinstance(rules, list):
        rules = []
    found = {value: False for value in description_map.values()}
    for rule in rules:
        if not isinstance(rule, dict):
            continue
        if rule.get("description") == legacy_option_z:
            legacy_found = True
            continue
        expected_arg = description_map.get(rule.get("description"))
        if expected_arg is None:
            continue
        any_present = True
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
    if all(found.values()):
        managed.append(name)
    else:
        missing_names = [key for key, value in found.items() if not value]
        missing.append(f"{name} (missing {', '.join(missing_names)})")

if legacy_found:
    raise SystemExit(
        "HideKit rules are outdated (old Option+Z rule found); "
        "re-run ./install.sh --karabiner"
    )

if any_present and missing:
    raise SystemExit(
        "HideKit rules are missing or outdated in profile(s): "
        + "; ".join(missing)
        + " (re-run ./install.sh --karabiner)"
    )

print(f"hide-front={'yes' if managed else 'no'}")
print(f"hide-all={'yes' if managed else 'no'}")
print(f"managed={len(managed)}")
PY
)"
    rc=$?
    if [[ $rc -ne 0 ]]; then
        mode=broken
        bad "Karabiner config check failed: $CONFIG (run ./install.sh --karabiner to update all profiles)"
    else
        while IFS='=' read -r key value; do
            case "$key" in
                hide-front) cmd_h="$value" ;;
                hide-all) option_q="$value" ;;
                managed) managed="$value" ;;
            esac
        done <<< "$result"
        if [[ "$cmd_h" == yes && "$option_q" == yes ]]; then
            if python3 - "$CONFIG" "$BIN" <<'PY'
import json
import shlex
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
binary = str(Path(sys.argv[2]).expanduser())
expected_hide = f"{shlex.quote(binary)} hide-front"
data = json.loads(config_path.read_text(encoding="utf-8"))
profiles = [
    profile
    for profile in data.get("profiles", [])
    if isinstance(profile, dict)
]
if not profiles:
    raise SystemExit("no Karabiner profiles found")

for index, profile in enumerate(profiles, start=1):
    name = profile.get("name") or f"profile {index}"
    rules = profile.get("complex_modifications", {}).get("rules") or []
    matching = [
        rule
        for rule in rules
        if isinstance(rule, dict)
        and rule.get("description") == "Command + H: hide the frontmost app, including the last visible app"
    ]
    if len(matching) != 1:
        raise SystemExit(f"profile '{name}' should have exactly one Command+H rule")
    manipulators = [m for m in (matching[0].get("manipulators") or []) if isinstance(m, dict)]
    if len(manipulators) != 1:
        raise SystemExit(f"profile '{name}': Command+H rule should have one direct hide-front manipulator")
    commands = [
        e.get("shell_command")
        for e in (manipulators[0].get("to") or [])
        if isinstance(e, dict) and isinstance(e.get("shell_command"), str)
    ]
    if commands != [expected_hide]:
        raise SystemExit(f"profile '{name}': Command+H rule does not run HideKit hide-front directly")
    conditions = manipulators[0].get("conditions") or []
    if not any(
        isinstance(condition, dict)
        and condition.get("type") == "frontmost_application_unless"
        and condition.get("bundle_identifiers")
        for condition in conditions
    ):
        raise SystemExit(f"profile '{name}': Command+H rule is missing the launcher exclusion condition")
PY
            then
                mode=karabiner
                ok "Karabiner rules point at HideKit in all $managed profile(s) (Command+H, Option+Q)"
                ok "Command+H runs HideKit hide-front directly and skips launcher/accessory apps"
                if [[ -d "/Applications/Karabiner-Elements.app" ]]; then
                    ok "Karabiner-Elements installed"
                else
                    bad "Karabiner-Elements not installed in /Applications"
                fi
                if pgrep -x Karabiner-Console-User-Server >/dev/null 2>&1 || pgrep -x karabiner_console_user_server >/dev/null 2>&1; then
                    ok "Karabiner-Elements is running"
                else
                    bad "Karabiner-Elements is not running (open Karabiner-Elements so the rules take effect)"
                fi
            else
                mode=broken
                bad "Command+H rule is not a direct HideKit hide-front command with launcher exclusions"
            fi
        elif [[ "$cmd_h" == no && "$option_q" == no ]]; then
            mode=standalone
            ok "No HideKit Karabiner rules (standalone mode)"
        else
            mode=broken
            bad "HideKit rules are missing or broken in one or more Karabiner profiles"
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
        bad "HideKit standalone agent is loaded in Karabiner mode (would double-fire Option+Q)"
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
print "  - Option+Q needs Finder Automation approved for HideKit."

if [[ "$fail" -ne 0 ]]; then
    print -u2 ""
    print -u2 "Verification failed."
    exit 1
fi

print ""
print "All automated checks passed."
