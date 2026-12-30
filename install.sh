#!/bin/bash
# Builds Graved, installs it in ~/Applications and opens it.
# Usage: ./install.sh                build, install and open
#        ./install.sh --build-only   build into build/, without installing
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in "" | --build-only) ;; *) echo "Usage: ./install.sh [--build-only]"; exit 2 ;; esac
[ "$UID" != 0 ] || { echo "Run it without sudo: ./install.sh"; exit 1; }

swift build -c release --product Graved || {
    [[ "$(xcode-select -p)" == *.app/* ]] || echo "The full Xcode is missing: get it from the App Store and run: sudo xcode-select -s /Applications/Xcode.app"
    exit 1
}
app=build/Graved.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Graved" "$app/Contents/MacOS/"
cp App/Info.plist "$app/Contents/"
cp -R App/Icone.icns App/pt-BR.lproj "$app/Contents/Resources/"
codesign --force --options runtime --entitlements App/Graved.entitlements --sign - "$app"
codesign --verify --strict "$app"
[ "${1:-}" = "--build-only" ] && { echo "Built in $app"; exit 0; }

target="$HOME/Applications/Graved.app"
# The version that is open saves whatever it is recording before it quits. Only yours: another account on this Mac may have its own.
if pkill -TERM -U "$UID" -x Graved; then
    for _ in $(seq 60); do pgrep -U "$UID" -x Graved >/dev/null || break; sleep 0.2; done
    pgrep -U "$UID" -x Graved >/dev/null && { echo "The open app did not quit. Quit it from its menu and run this again."; exit 1; }
fi
mkdir -p "$HOME/Applications"
rm -rf "$target"
cp -R "$app" "$target"
open "$target"
echo "Installed in $target"
echo
echo "From now on, Graved records on its own everything the microphone picks up while any app is using it."
echo "To stop it: Pause Recording or Quit Graved, in its menu bar icon. Details in PRIVACY.md."
