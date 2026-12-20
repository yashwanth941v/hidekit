#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

APP=build/HideKit.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O -swift-version 5 \
    -framework AppKit -framework Carbon \
    -o "$APP/Contents/MacOS/HideKit" \
    Sources/main.swift

# Use a stable Apple Development identity when available so macOS keeps
# Automation permission across rebuilds. Fall back to ad-hoc otherwise.
IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/^ *[0-9][0-9]*) [0-9A-F]* "\(Apple Development:.*\)"$/\1/p' \
    | head -1)
if [[ -n "$IDENTITY" ]]; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    DEST="${2:-/Applications}"
    mkdir -p "$DEST"
    rm -rf "$DEST/HideKit.app"
    cp -R "$APP" "$DEST/"
    echo "Installed $DEST/HideKit.app"
fi
