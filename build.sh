#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Mehr"
PRODUCT="Mehr"
DIST="$ROOT/dist"
APP="$DIST/${APP_NAME}.app"
INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"

cd "$ROOT"
swift build -c release --product "$PRODUCT"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/.build/release/$PRODUCT" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$ROOT/Resources/mehr-logo.png" ]]; then
  cp "$ROOT/Resources/mehr-logo.png" "$APP/Contents/Resources/mehr-logo.png"
fi
for hero in "$ROOT"/Resources/hero-*.png; do
  if [[ -f "$hero" ]]; then
    cp "$hero" "$APP/Contents/Resources/"
  fi
done
chmod +x "$APP/Contents/MacOS/$APP_NAME"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

DMG="$DIST/${APP_NAME}.dmg"
STAGE="$DIST/dmg"
RW_DMG="$DIST/${APP_NAME}-rw.dmg"
rm -rf "$STAGE" "$DMG" "$RW_DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/${APP_NAME}.app"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDRW "$RW_DMG" >/dev/null
if [[ -d "/Volumes/$APP_NAME" ]]; then
  hdiutil detach "/Volumes/$APP_NAME" -quiet || true
fi
hdiutil attach "$RW_DMG" -quiet
osascript <<EOF || true
tell application "Finder"
  tell disk "$APP_NAME"
    open
    delay 1
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {240, 180, 780, 520}
    set theViewOptions to icon view options of container window
    set arrangement of theViewOptions to not arranged
    set icon size of theViewOptions to 96
    set position of item "${APP_NAME}.app" of container window to {150, 190}
    set position of item "Applications" of container window to {410, 190}
    delay 1
    close
  end tell
end tell
EOF
sync
hdiutil detach "/Volumes/$APP_NAME" -quiet
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -f "$RW_DMG"
rm -rf "$STAGE"

mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_DIR/MacCare.app"
rm -rf "$INSTALL_DIR/Apollo.app"
rm -rf "$INSTALL_DIR/${APP_NAME}.app"
cp -R "$APP" "$INSTALL_DIR/${APP_NAME}.app"

echo "Built $APP"
echo "Built $DMG"
echo "Installed $INSTALL_DIR/${APP_NAME}.app"
