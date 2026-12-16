#!/bin/zsh
# Erzeugt Resources/AppIcon.icns aus tools/make-icon.swift (nur nötig, wenn das Icon geändert wird).
set -e
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/AppIcon.iconset" Resources
swiftc -O tools/make-icon.swift -o "$TMP/make-icon"
"$TMP/make-icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
echo "Icon: $PWD/Resources/AppIcon.icns"
