#!/bin/sh
# Builds Tidy.app into ~/Applications, or into $DEST.
# $SWIFT_FLAGS is passed to swift build. If Finder access stops working after a rebuild:
#   tccutil reset AppleEvents com.local.tidy
set -e
cd "$(dirname "$0")"
swift build -c release $SWIFT_FLAGS
bin="$(swift build -c release $SWIFT_FLAGS --show-bin-path)"
app="${DEST:-$HOME/Applications}/Tidy.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
rm -rf "$app/Contents/Resources/Tidy_TidyCore.bundle"
cp -R "$bin/Tidy_TidyCore.bundle" "$app/Contents/Resources/"
cp "$bin/TidyApp" "$app/Contents/MacOS/Tidy"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/Tidy.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
echo "Built $app"
