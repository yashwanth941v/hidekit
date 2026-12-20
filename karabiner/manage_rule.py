#!/usr/bin/env python3
"""Add or remove the HideFront Command+H rule in Karabiner-Elements' config.

The edit is idempotent: re-running install replaces the existing HideFront
rule instead of adding a duplicate, and every other rule is left untouched.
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

RULE_DESCRIPTION = (
    "Command + H: hide the frontmost app, including the last visible app"
)


def default_config_path() -> Path:
    override = os.environ.get("KARABINER_JSON")
    if override:
        return Path(override).expanduser()
    return Path.home() / ".config" / "karabiner" / "karabiner.json"


def helper_path() -> Path:
    override = os.environ.get("HIDE_FRONT_HELPER")
    if override:
        return Path(override).expanduser()
    return Path.home() / ".config" / "karabiner" / "bin" / "hide-front"


def make_rule() -> dict[str, Any]:
    command = shlex.quote(str(helper_path()))
    return {
        "description": RULE_DESCRIPTION,
        "manipulators": [
            {
                "from": {
                    "key_code": "h",
                    "modifiers": {
                        "mandatory": ["command"],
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
    return isinstance(rule, dict) and rule.get("description") == RULE_DESCRIPTION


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

    rules[:] = [rule for rule in rules if not is_our_rule(rule)]
    rules.insert(0, make_rule())

    backup = save_config(path, data)
    if backup is not None:
        print(f"Backed up Karabiner config to {backup}")
    print(f"Installed Command+H rule in {path}")
    print(f"Rule runs: {helper_path()}")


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
        print("No HideFront Command+H rule found; nothing to remove.")
        return

    backup = save_config(path, data)
    if backup is not None:
        print(f"Backed up Karabiner config to {backup}")
    print(f"Removed {removed} Command+H rule(s) from {path}")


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
