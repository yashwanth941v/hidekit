#!/usr/bin/env python3
"""Add or remove HideKit's Karabiner-Elements rules (Command+H and Option+Z).

The edit is idempotent: re-running install replaces the existing HideKit rules
instead of adding duplicates, and every other rule is left untouched.

Command+H rule branches:
- Finder is frontmost and another visible regular app exists: run
  `HideKit hide-front` (normal hide behavior for Finder).
- Finder is frontmost and is the last visible app: macOS will not hide Finder,
  so launch `HideKit hide-all` via LaunchServices to close all Finder windows.
- Any other app is frontmost: run `HideKit hide-front`, which handles Finder as
  the fallback app when hiding the last visible app.
"""

from __future__ import annotations

import json
import os
import shlex
import shutil
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

CMD_H_DESCRIPTION = (
    "Command + H: hide the frontmost app, including the last visible app"
)
OPTION_Z_DESCRIPTION = "Option + Z: close Finder windows and hide all other apps"
RULE_DESCRIPTIONS = (CMD_H_DESCRIPTION, OPTION_Z_DESCRIPTION)


def default_config_path() -> Path:
    override = os.environ.get("KARABINER_JSON")
    if override:
        return Path(override).expanduser()
    return Path.home() / ".config" / "karabiner" / "karabiner.json"


def default_app_binary() -> Path:
    override = os.environ.get("HIDEKIT_BIN")
    if override:
        return Path(override).expanduser()

    app_dir_override = os.environ.get("HIDEKIT_APP_DIR")
    candidates: list[Path] = []
    if app_dir_override:
        candidates.append(Path(app_dir_override).expanduser() / "HideKit.app")
    candidates.extend([
        Path("/Applications/HideKit.app"),
        Path.home() / "Applications" / "HideKit.app",
    ])
    for app in candidates:
        binary = app / "Contents" / "MacOS" / "HideKit"
        if binary.exists():
            return binary

    if os.access("/Applications", os.W_OK):
        return Path("/Applications/HideKit.app/Contents/MacOS/HideKit")
    return Path.home() / "Applications" / "HideKit.app/Contents/MacOS/HideKit"


def app_binary() -> Path:
    return default_app_binary()


def finder_cmd_h_command(binary: Path) -> str:
    """Command+H while Finder is frontmost.

    If another visible regular app exists, use normal Command+H behavior and
    hide Finder. If Finder is the last visible app, macOS will not hide it, so
    close all Finder windows like the Finder Command+Q rule instead. That runs
    HideKit hide-all through LaunchServices so HideKit's existing Finder
    Automation permission handles the window closing without needing System
    Events keystroke permission for Karabiner.
    """
    app = app_bundle(binary)
    return (
        "if [ \"$(/usr/bin/osascript -e 'tell application \"System Events\" to "
        "count (every application process whose background only is false and "
        "visible is true and name is not \"Finder\")')\" -gt 0 ]; then "
        f"{shlex.quote(str(binary))} hide-front; "
        f"else /usr/bin/open -g -n -a {shlex.quote(str(app))} --args hide-all; fi"
    )


def command_h_from() -> dict[str, Any]:
    return {
        "key_code": "h",
        "modifiers": {
            "mandatory": ["command"],
            "optional": ["caps_lock"],
        },
    }


def make_cmd_h_rule(binary: Path) -> dict[str, Any]:
    return {
        "description": CMD_H_DESCRIPTION,
        "manipulators": [
            # Finder cannot be hidden when it is the last visible app. Only in
            # that case fall back to the Finder Command+Q behavior of closing
            # all Finder windows. Otherwise hide Finder normally via HideKit.
            {
                "conditions": [
                    {
                        "bundle_identifiers": ["^com\\.apple\\.finder$"],
                        "type": "frontmost_application_if",
                    }
                ],
                "from": command_h_from(),
                "to": [
                    {
                        "repeat": False,
                        "shell_command": finder_cmd_h_command(binary),
                    }
                ],
                "type": "basic",
            },
            {
                "conditions": [
                    {
                        "bundle_identifiers": ["^com\\.apple\\.finder$"],
                        "type": "frontmost_application_unless",
                    }
                ],
                "from": command_h_from(),
                "to": [
                    {
                        "repeat": False,
                        "shell_command": f"{shlex.quote(str(binary))} hide-front",
                    }
                ],
                "type": "basic",
            },
        ],
    }


def app_bundle(binary: Path) -> Path:
    parent = binary.parent
    if parent.name == "MacOS" and parent.parent.name == "Contents":
        return parent.parent.parent
    raise SystemExit(
        f"error: HideKit executable is not inside HideKit.app/Contents/MacOS: {binary}"
    )


def make_option_z_rule(binary: Path) -> dict[str, Any]:
    # Launch through LaunchServices so macOS attributes Finder Automation to
    # HideKit itself instead of karabiner_console_user_server.
    app = app_bundle(binary)
    command = f"/usr/bin/open -g -n -a {shlex.quote(str(app))} --args hide-all"
    return {
        "description": OPTION_Z_DESCRIPTION,
        "manipulators": [
            {
                "from": {
                    "key_code": "z",
                    "modifiers": {
                        "mandatory": ["option"],
                        "optional": ["caps_lock"],
                    },
                },
                "to": [
                    {
                        "repeat": False,
                        "shell_command": command,
                    }
                ],
                "type": "basic",
            }
        ],
    }


def is_our_rule(rule: Any) -> bool:
    return isinstance(rule, dict) and rule.get("description") in RULE_DESCRIPTIONS


def load_config(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {"profiles": []}
    try:
        with path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except json.JSONDecodeError as error:
        raise SystemExit(f"error: {path} is not valid JSON: {error}") from error
    if not isinstance(data, dict):
        raise SystemExit(f"error: {path} does not contain a JSON object")
    return data


def selected_profile(data: dict[str, Any]) -> dict[str, Any]:
    profiles = data.get("profiles")
    if not isinstance(profiles, list):
        profiles = []
        data["profiles"] = profiles

    for profile in profiles:
        if isinstance(profile, dict) and profile.get("selected") is True:
            return profile

    if profiles and isinstance(profiles[0], dict):
        profiles[0]["selected"] = True
        return profiles[0]

    profile = {"name": "Default", "selected": True}
    profiles.append(profile)
    return profile


def backup_path(path: Path) -> Path:
    stamp = time.strftime("%Y%m%d-%H%M%S")
    candidate = path.with_name(f"{path.name}.bak-before-mac-hide-tools-{stamp}")
    counter = 1
    while candidate.exists():
        candidate = path.with_name(
            f"{path.name}.bak-before-mac-hide-tools-{stamp}-{counter}"
        )
        counter += 1
    return candidate


def save_config(path: Path, data: dict[str, Any]) -> Path | None:
    path.parent.mkdir(parents=True, exist_ok=True)
    backup = None
    if path.exists():
        backup = backup_path(path)
        shutil.copy2(path, backup)

    payload = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    fd, temp_name = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(payload)
        os.chmod(temp_name, 0o600)
        os.replace(temp_name, path)
    except BaseException:
        try:
            os.unlink(temp_name)
        except FileNotFoundError:
            pass
        raise
    return backup


def install(path: Path) -> None:
    data = load_config(path)
    profile = selected_profile(data)

    complex_modifications = profile.get("complex_modifications")
    if not isinstance(complex_modifications, dict):
        complex_modifications = {}
        profile["complex_modifications"] = complex_modifications

    rules = complex_modifications.get("rules")
    if not isinstance(rules, list):
        rules = []
        complex_modifications["rules"] = rules

    binary = app_binary()
    rules[:] = [rule for rule in rules if not is_our_rule(rule)]
    rules.insert(0, make_option_z_rule(binary))
    rules.insert(0, make_cmd_h_rule(binary))

    backup = save_config(path, data)
    if backup is not None:
        print(f"Backed up Karabiner config to {backup}")
    print(f"Installed HideKit Command+H and Option+Z rules in {path}")
    print(
        f"Command+H runs: {binary} hide-front "
        "(for Finder: hides Finder if another app is visible, otherwise closes all Finder windows)"
    )
    print(f"Option+Z runs: /usr/bin/open -g -n -a {app_bundle(binary)} --args hide-all")


def uninstall(path: Path) -> None:
    if not path.exists():
        print(f"No Karabiner config at {path}; nothing to remove.")
        return

    data = load_config(path)
    profiles = data.get("profiles")
    removed = 0
    if isinstance(profiles, list):
        for profile in profiles:
            if not isinstance(profile, dict):
                continue
            complex_modifications = profile.get("complex_modifications")
            if not isinstance(complex_modifications, dict):
                continue
            rules = complex_modifications.get("rules")
            if not isinstance(rules, list):
                continue
            before = len(rules)
            rules[:] = [rule for rule in rules if not is_our_rule(rule)]
            removed += before - len(rules)

    if removed == 0:
        print("No HideKit Karabiner rules found; nothing to remove.")
        return

    backup = save_config(path, data)
    if backup is not None:
        print(f"Backed up Karabiner config to {backup}")
    print(f"Removed {removed} HideKit rule(s) from {path}")


def main(argv: list[str]) -> int:
    if len(argv) != 2 or argv[1] not in {"install", "uninstall"}:
        print(f"usage: {Path(argv[0]).name} install|uninstall", file=sys.stderr)
        return 64

    path = default_config_path()
    if argv[1] == "install":
        install(path)
    else:
        uninstall(path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
