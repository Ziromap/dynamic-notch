#!/bin/zsh
# Builds "build/Dynamic Notch.app": a real app, so macOS shows permission prompts in its name.
# Usage: scripts/bundle.sh [--open | --install | --dmg]
#   --install: copies it to /Applications and opens it there (the login item points to that copy).
#   --dmg:     builds build/Dynamic-Notch-<version>.dmg to share: drag the app onto Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
NAME="Dynamic Notch"
APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Isla" "$APP/Contents/MacOS/$NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -R Resources/en.lproj Resources/es.lproj "$APP/Contents/Resources/" # permission prompts per language
cp Resources/limpieza-mac.sh "$APP/Contents/Resources/limpieza-mac.sh" # the cleaner Sistema runs
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns" # drawn by scripts/make-icon.swift
cp LICENSE "$APP/Contents/Resources/LICENSE" # MIT: the notice travels with every copy of the app
cp Resources/Author.png "$APP/Contents/Resources/Author.png" # GitHub photo, shipped so About never goes online
# Liquid Glass icon (light, dark, tinted, clear) from Assets.car on macOS 26; macOS 15 takes a flat render of it
# from the same file. Optional: without a working actool (no Xcode 26) the app keeps AppIcon.icns everywhere.
ICONS=$(mktemp -d)
if xcrun actool Resources/AppIcon.icon --compile "$ICONS" --platform macosx --minimum-deployment-target 15.0 \
     --app-icon AppIcon --output-partial-info-plist "$ICONS/partial.plist" >"$ICONS/log" 2>&1 && [[ -f "$ICONS/Assets.car" ]]; then
  cp "$ICONS/Assets.car" "$APP/Contents/Resources/Assets.car"
else
  echo "Aviso: sin Assets.car (actool no disponible o falló); se usa solo AppIcon.icns." >&2
fi
rm -rf "$ICONS"
# macOS remembers permissions (calendar, camera…) per signer. With your Apple Development certificate the
# signer is the same on every rebuild, so it asks only once; an ad-hoc signature ("-") changes with every
# build and makes it ask again. The DMG is always ad-hoc: a development certificate means nothing on other
# Macs and would put your name and team in the download.
IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}' || true)
[[ "${1:-}" == --dmg ]] && IDENTITY=-
# Hardened runtime with only the permissions it uses: no other program can inject code and borrow them.
codesign --force --options runtime --entitlements Resources/DynamicNotch.entitlements --sign "${IDENTITY:--}" "$APP"
echo "Listo: $APP"
case "${1:-}" in
  --open) open "$APP" ;;
  --install)
    pkill -x "$NAME" 2>/dev/null || true
    pkill -x Isla 2>/dev/null || true # versions before 0.15 were called Isla
    sleep 0.5
    rm -rf /Applications/Isla.app "/Applications/$NAME.app"
    cp -R "$APP" "/Applications/$NAME.app"
    open "/Applications/$NAME.app"
    echo "Instalada en /Applications/$NAME.app" ;;
  --dmg)
    VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
    STAGE=build/dmg
    rm -rf "$STAGE"; mkdir -p "$STAGE"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications" # drag the app onto this
    DMG="build/Dynamic-Notch-$VERSION.dmg"
    rm -f "$DMG"
    hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
    rm -rf "$STAGE"
    echo "DMG: $DMG" ;;
  "") ;;
  *) echo "Opción desconocida: $1 (usa --open, --install o --dmg)" >&2; exit 1 ;;
esac
