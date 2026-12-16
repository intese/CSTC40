#!/bin/zsh
# Baut CSTC40Monitor.app als Universal-Binary (arm64 + x86_64), ad-hoc signiert.
set -e
cd "$(dirname "$0")"
APP=CSTC40Monitor.app
MIN=13.0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
rm -rf $APP; mkdir -p $APP/Contents/MacOS
for arch in arm64 x86_64; do
  swiftc -O -target $arch-apple-macos$MIN Sources/*.swift -o "$TMP/$arch"
done
lipo -create "$TMP/arm64" "$TMP/x86_64" -output $APP/Contents/MacOS/CSTC40Monitor
cp Info.plist $APP/Contents/Info.plist
mkdir -p $APP/Contents/Resources
cp Resources/AppIcon.icns $APP/Contents/Resources/
codesign --force --sign - $APP >/dev/null 2>&1 || true
echo "Gebaut: $PWD/$APP ($(lipo -archs $APP/Contents/MacOS/CSTC40Monitor))"
