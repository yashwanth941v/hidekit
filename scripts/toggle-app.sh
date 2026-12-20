#!/bin/bash
# Toggle an app: hide it when frontmost, otherwise launch or bring it forward.
# Usage: toggle-app.sh "/Applications/WhatsApp Web.app"
set -euo pipefail

APP_PATH="${1:-}"

if [[ -z "$APP_PATH" ]]; then
  echo "Usage: $0 /path/to/App.app" >&2
  exit 64
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "App not found: $APP_PATH" >&2
  exit 66
fi

INFO_PLIST="${APP_PATH%/}/Contents/Info.plist"
if [[ ! -f "$INFO_PLIST" ]]; then
  echo "Info.plist not found: $INFO_PLIST" >&2
  exit 66
fi

APP_BUNDLE_ID="$(/usr/bin/defaults read "$INFO_PLIST" CFBundleIdentifier)"
if [[ -z "$APP_BUNDLE_ID" ]]; then
  echo "Empty CFBundleIdentifier in: $INFO_PLIST" >&2
  exit 65
fi

if ! FRONT_APP_BUNDLE_ID="$(/usr/bin/osascript \
  -e 'tell application "System Events" to get bundle identifier of first application process whose frontmost is true')"; then
  echo "Could not query the frontmost application via System Events." >&2
  echo "Grant Karabiner-Elements and karabiner_console_user_server Automation and Accessibility access." >&2
  exit 1
fi

if [[ "$FRONT_APP_BUNDLE_ID" == "$APP_BUNDLE_ID" ]]; then
  /usr/bin/osascript - "$APP_BUNDLE_ID" <<'APPLESCRIPT'
on run argv
  set targetBundleID to item 1 of argv
  tell application "System Events"
    set targetProcess to first application process whose bundle identifier is targetBundleID
    set visible of targetProcess to false
  end tell
end run
APPLESCRIPT
else
  /usr/bin/open "$APP_PATH"
fi
