#!/bin/bash
# Build, bundle into Shark.app, and relaunch.
set -e
cd "$(dirname "$0")/.."
# -interposable + implicit-dynamic let InjectionIII swap code into the running app.
swift build -Xswiftc -Xfrontend -Xswiftc -enable-implicit-dynamic -Xlinker -interposable "$@"
mkdir -p Shark.app/Contents/MacOS
cp Resources/Info.plist Shark.app/Contents/
scripts/make-icon.sh
mkdir -p Shark.app/Contents/Resources/Icons
cp -R Assets/Icons/ Shark.app/Contents/Resources/Icons/
[ -f Resources/GoogleService-Info.plist ] && cp Resources/GoogleService-Info.plist Shark.app/Contents/Resources/
cp .build/debug/Shark Shark.app/Contents/MacOS/Shark
# Sparkle (the direct-download updater) loads from Contents/Frameworks.
if [ -d .build/debug/Sparkle.framework ]; then
    mkdir -p Shark.app/Contents/Frameworks
    rm -rf Shark.app/Contents/Frameworks/Sparkle.framework
    ditto .build/debug/Sparkle.framework Shark.app/Contents/Frameworks/Sparkle.framework
    install_name_tool -add_rpath @executable_path/../Frameworks Shark.app/Contents/MacOS/Shark
fi
# Bundle.module resolves localized SwiftPM resources from the app resource directory.
for bundle in .build/debug/Shark_*.bundle; do
    [ -d "$bundle" ] || continue
    rm -rf "Shark.app/Contents/Resources/$(basename "$bundle")"
    cp -R "$bundle" Shark.app/Contents/Resources/
    # SwiftUI string literals resolve from the app's own Resources, so expose the .lproj folders there too.
    resource_dir="$bundle/Contents/Resources"
    [ -d "$resource_dir" ] || resource_dir="$bundle"
    cp -R "$resource_dir"/*.lproj Shark.app/Contents/Resources/
done
# Sign with the release Developer ID when it's here, so a Full Disk Access or Automation grant
# made for /Applications/Shark.app also covers this build (macOS keys grants to the signing team).
# Otherwise the stable "Shark Dev" cert keeps grants across builds; ad hoc as a last resort.
identities=$(security find-identity -v -p codesigning)
if id=$(grep -o '"Developer ID Application: [^"]*"' <<<"$identities" | head -1 | tr -d '"') && [ -n "$id" ]; then :
elif grep -q "Shark Dev" <<<"$identities"; then id="Shark Dev"
else id=-; fi
# codesign waits on a keychain prompt when the key isn't unlocked for it; give up after 20s instead of hanging.
sign() {
    codesign --force --deep --timestamp=none --sign "$1" Shark.app & local pid=$!
    ( sleep 20; kill "$pid" 2>/dev/null ) & local watcher=$!
    wait "$pid"; local status=$?
    kill "$watcher" 2>/dev/null
    return $status
}
if ! sign "$id"; then
    echo "Signing with \"$id\" did not finish (keychain prompt? choose Always Allow). Falling back." >&2
    grep -q "Shark Dev" <<<"$identities" && sign "Shark Dev" || sign -
fi
pkill -x Shark 2>/dev/null || true
sleep 0.5
open Shark.app
