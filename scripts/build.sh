#!/bin/zsh
# Builds build/Perch.app. Pass --run to (re)launch it afterwards.
set -euo pipefail
cd "${0:A:h}/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)/Perch"
app="build/Perch.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/Perch"
cp Resources/Info.plist "$app/Contents/Info.plist"
# Ad-hoc signature. Set PERCH_SIGN_ID to a real identity to keep permissions across rebuilds.
codesign --force --sign "${PERCH_SIGN_ID:--}" "$app"
echo "Built $app"

if [[ "${1:-}" == "--run" ]]; then
    pkill -x Perch && sleep 0.5 || true
    open "$app"
fi
