#!/usr/bin/env python3
"""Install the complete Karabiner-Elements configuration.

Renders the Karabiner template (the 10 custom rules, Fn keys, preferences and
helper script paths), inserts HideKit's Command+H and Option+Z rules at the top,
and writes the config atomically after backing up any existing file.

Usage:
    install_config.py <config-path> <template-path> <hidekit-binary>
"""

from __future__ import annotations

import json
import shlex
import sys
from pathlib import Path
from typing import Any

import manage_rules


PLACEHOLDER = "{{KARABINER_DIR}}"


def render_shell_command(command: str, replacements: dict[str, str]) -> str:
    for placeholder, replacement in replacements.items():
        if command.startswith(placeholder):
            head, separator, tail = command.partition(" ")
            path = head.replace(placeholder, replacement)
            rendered = shlex.quote(path)
            return rendered + (separator + tail if separator else "")
    for placeholder, replacement in replacements.items():
        if placeholder in command:
            command = command.replace(placeholder, shlex.quote(replacement))
    return command


def walk(node: Any, replacements: dict[str, str]) -> None:
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "shell_command" and isinstance(value, str):
                node[key] = render_shell_command(value, replacements)
            else:
                walk(value, replacements)
    elif isinstance(node, list):
        for item in node:
            walk(item, replacements)


def install(config_path: Path, template_path: Path, binary: Path) -> None:
    if not template_path.is_file():
        raise SystemExit(f"error: Karabiner template not found: {template_path}")

    data = json.loads(template_path.read_text(encoding="utf-8"))
    replacements = {PLACEHOLDER: str(config_path.parent)}
    walk(data, replacements)

    payload = json.dumps(data, indent=2, ensure_ascii=False)
    if PLACEHOLDER in payload:
        raise SystemExit("error: unresolved placeholder in rendered Karabiner config")

    profile = manage_rules.selected_profile(data)
    complex_modifications = profile.get("complex_modifications")
    if not isinstance(complex_modifications, dict):
        complex_modifications = {}
        profile["complex_modifications"] = complex_modifications
    rules = complex_modifications.get("rules")
    if not isinstance(rules, list):
        rules = []
        complex_modifications["rules"] = rules

    rules[:] = [rule for rule in rules if not manage_rules.is_our_rule(rule)]
    rules.insert(0, manage_rules.make_option_z_rule(binary))
    rules.insert(0, manage_rules.make_cmd_h_rule(binary))

    backup = manage_rules.save_config(config_path, data)
    if backup is not None:
        print(f"Backed up existing Karabiner config to {backup}")
    print(f"Installed {config_path}")
    print(
        f"Command+H runs: {binary} hide-front "
        "(for Finder: hides Finder if another app is visible, otherwise closes all Finder windows)"
    )
    print(f"Option+Z runs: /usr/bin/open -g -n -a {manage_rules.app_bundle(binary)} --args hide-all")


def main(argv: list[str]) -> int:
    if len(argv) != 4:
        print(
            "usage: install_config.py <config-path> <template-path> <hidekit-binary>",
            file=sys.stderr,
        )
        return 64
    config_path = Path(argv[1]).expanduser()
    template_path = Path(argv[2])
    binary = Path(argv[3]).expanduser()
    install(config_path, template_path, binary)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
