#!/bin/sh
# Construit installer/DRush-<version>-arm64.dmg (l'app et un raccourci vers Applications, à glisser-déposer),
# puis les fichiers de la mise à jour automatique : le zip de l'app et appcast.xml, signés avec la clé
# « DRush » du trousseau (generate_keys --account DRush). Les trois fichiers vont dans la release v<version>.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HERE/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

xcodebuild -project "$ROOT/PhotoDerush.xcodeproj" -scheme PhotoDerush -configuration Release \
  -derivedDataPath "$ROOT/build" -quiet build
APP="$ROOT/build/Build/Products/Release/DRush.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="$HERE/DRush-$VERSION-arm64.dmg"
VOL="DRush"

OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
mkdir "$OUT/stage"
ditto "$APP" "$OUT/stage/DRush.app"
ln -s /Applications "$OUT/stage/Applications"

# fond de fenêtre aux couleurs de l'app (1x et 2x réunis dans un TIFF)
swift "$HERE/background.swift" "$ROOT/PhotoDerush/Fonts" "$OUT"
mkdir "$OUT/stage/.background"
tiffutil -cathidpicheck "$OUT/background-1x.png" "$OUT/background-2x.png" -out "$OUT/stage/.background/background.tiff" >/dev/null

# image modifiable, mise en page de la fenêtre (icônes côte à côte), puis compression
if [ -d "/Volumes/$VOL" ]; then echo "Éjecte d'abord le volume /Volumes/$VOL" >&2; exit 1; fi
hdiutil create -srcfolder "$OUT/stage" -volname "$VOL" -fs HFS+ -format UDRW -ov "$OUT/rw.dmg" >/dev/null
hdiutil attach "$OUT/rw.dmg" -mountpoint "/Volumes/$VOL" -noautoopen >/dev/null
osascript <<APPLESCRIPT || echo "mise en page de la fenêtre ignorée (Finder indisponible) : l'image reste utilisable"
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 552}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 12
    set background picture of opts to file ".background:background.tiff"
    set position of item "DRush.app" of container window to {170, 210}
    set position of item "Applications" of container window to {470, 210}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
sync
hdiutil detach "/Volumes/$VOL" >/dev/null
hdiutil convert "$OUT/rw.dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" >/dev/null
echo "Image disque : $DMG"

# mise à jour Sparkle : le build (CFBundleVersion) doit augmenter à chaque version
mkdir "$OUT/update"
ZIP="DRush-$VERSION-arm64.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/update/$ZIP"
"$ROOT/build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" --account DRush \
  --download-url-prefix "https://github.com/Lonejyc/DRush/releases/download/v$VERSION/" \
  -o "$HERE/appcast.xml" "$OUT/update"
cp "$OUT/update/$ZIP" "$HERE/$ZIP"
echo "Mise à jour : $HERE/$ZIP et $HERE/appcast.xml"
