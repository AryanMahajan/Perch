#!/bin/zsh
# Builds Perch and packs it into build/Perch-<version>.dmg.
set -euo pipefail
cd "${0:A:h}/.."

./scripts/build.sh
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
dmg="build/Perch-$version.dmg"

folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
cp -R build/Perch.app "$folder/"
ln -s /Applications "$folder/Applications"
hdiutil create -volname Perch -srcfolder "$folder" -format UDZO -ov -quiet "$dmg"
echo "Built $dmg"
