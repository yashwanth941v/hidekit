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

# Use a stable signing identity when available so macOS keeps Automation
# permission across rebuilds. Fall back to ad-hoc otherwise.
IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -nE 's/^ *[0-9]+\) [0-9A-F]+ "((Apple Development|Developer ID Application|Mac Developer):.*)"$/\1/p' \
    | sed -n '1p' || true)
if [[ -n "$IDENTITY" ]]; then
    echo "Signing with: $IDENTITY"
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "warning: no Apple Development, Developer ID Application, or Mac Developer identity found; signing ad-hoc." >&2
    echo "warning: ad-hoc builds get a new code identity after every rebuild, so macOS may drop Finder Automation permission after reinstalls." >&2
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
