#!/bin/zsh
# Builds build/Perch.app. Pass --run to (re)launch it afterwards.
set -euo pipefail
cd "${0:A:h}/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)"
app="build/Perch.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
cp "$bin/Perch" "$app/Contents/MacOS/Perch"
cp "$bin/libPerchNowPlaying.dylib" "$app/Contents/Frameworks/"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/MenuBarIcon.pdf "$app/Contents/Resources/"
# Ad-hoc signature. Set PERCH_SIGN_ID to a real identity to keep permissions across rebuilds.
codesign --force --sign "${PERCH_SIGN_ID:--}" "$app/Contents/Frameworks/libPerchNowPlaying.dylib" "$app"
echo "Built $app"

if [[ "${1:-}" == "--run" ]]; then
    pkill -x Perch && sleep 0.5 || true
    open "$app"
fi
