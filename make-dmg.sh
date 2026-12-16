#!/bin/zsh
# Baut die App (Universal) und packt sie mit einem /Applications-Link in CSTC40Monitor.dmg.
set -e
cd "$(dirname "$0")"
./build.sh
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R CSTC40Monitor.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f CSTC40Monitor.dmg
hdiutil create -volname "CSTC40 Monitor" -srcfolder "$STAGE" -ov -format UDZO CSTC40Monitor.dmg >/dev/null
echo "DMG: $PWD/CSTC40Monitor.dmg ($(du -h CSTC40Monitor.dmg | cut -f1))"
