#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
ROOT="$PWD"

APP=build/HideKit.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O -swift-version 5 \
    -framework AppKit -framework Carbon \
    -o "$APP/Contents/MacOS/HideKit" \
    Sources/main.swift

# The icon comes from an Icon Composer document, so macOS gets the Liquid
# Glass light, dark, tinted, and clear variants compiled by actool rather
# than a flat image. actool ships with Xcode, not the command line tools;
# fall back to the checked-in .icns when only the command line tools exist.
if xcrun --find actool >/dev/null 2>&1 && [[ -d "$ROOT/Resources/AppIcon.icon" ]]; then
    ICON_OUT="$ROOT/build/icon"
    rm -rf "$ICON_OUT"
    mkdir -p "$ICON_OUT"
    xcrun actool "$ROOT/Resources/AppIcon.icon" \
        --compile "$ICON_OUT" \
        --platform macosx \
        --minimum-deployment-target 14.0 \
        --app-icon AppIcon \
        --output-partial-info-plist "$ICON_OUT/partial.plist" \
        --errors --warnings >/dev/null
    cp "$ICON_OUT/AppIcon.icns" "$ICON_OUT/Assets.car" "$APP/Contents/Resources/"
elif [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    echo "note: actool not found; using checked-in AppIcon.icns (no Liquid Glass icon variants)." >&2
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
fi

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
