#!/bin/sh
# Builds Tidy.app into ~/Applications. If Finder access stops working after a rebuild:
#   tccutil reset AppleEvents com.local.tidy
set -e
cd "$(dirname "$0")"
swift build -c release
app="$HOME/Applications/Tidy.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
rm -rf "$app/Contents/Resources/Tidy_TidyCore.bundle"
cp -R "$(swift build -c release --show-bin-path)/Tidy_TidyCore.bundle" "$app/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/Tidy" "$app/Contents/MacOS/Tidy"
cp Resources/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $app"
