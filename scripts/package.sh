#!/usr/bin/env bash
# Build a universal app and DMG installer. Public downloads require Developer ID notarization.
# Usage: scripts/package.sh MAJOR.MINOR.PATCH[-PRERELEASE]
set -euo pipefail

cd "$(dirname "$0")/.."

version="${1:-1.0.0}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || { echo "Version must be MAJOR.MINOR.PATCH or semver prerelease (e.g. 1.0.0-alpha)" >&2; exit 1; }
identity="${SIGN_IDENTITY:--}"
notarize=0
if [[ "${REQUIRE_NOTARIZATION:-0}" == 1 || -n "${NOTARY_APPLE_ID:-}${NOTARY_TEAM_ID:-}${NOTARY_PASSWORD:-}" ]]; then
  [[ "$identity" != - && -n "$identity" ]] || { echo "Notarization requires SIGN_IDENTITY." >&2; exit 1; }
  : "${NOTARY_APPLE_ID:?Set NOTARY_APPLE_ID}"
  : "${NOTARY_TEAM_ID:?Set NOTARY_TEAM_ID}"
  : "${NOTARY_PASSWORD:?Set NOTARY_PASSWORD}"
  # Sparkle ignores everything after "-", so alpha.6 and alpha.7 look equal without a build number.
  [[ "${BUILD_NUMBER:-}" =~ ^[0-9]+$ ]] || { echo "Set BUILD_NUMBER to an increasing integer." >&2; exit 1; }
  notarize=1
fi

# stapler talks to Apple's CloudKit, which drops connections now and then.
retry() { local n; for n in 1 2 3 4 5; do "$@" && return 0; echo "Attempt $n failed: $*" >&2; sleep $((n * 10)); done; return 1; }

echo "Packaging Shark v$version..."

# Keep release products separate from the development app and hot reload flags.
build_args=(-c release --arch arm64 --arch x86_64 --scratch-path "${SHARK_BUILD_PATH:-.build/package}")
# The Mac App Store updates the app itself: build without Sparkle there.
[[ "${APP_SANDBOX:-0}" == 1 ]] && build_args+=(--disable-default-traits)
swift build "${build_args[@]}"
bin=$(swift build "${build_args[@]}" --show-bin-path)
architectures=" $(lipo -archs "$bin/Shark") "
[[ "$architectures" == *" arm64 "* && "$architectures" == *" x86_64 "* ]] || { echo "Expected an arm64 + x86_64 executable" >&2; exit 1; }

mkdir -p dist
staging=$(mktemp -d "$PWD/dist/.package.XXXXXX")
trap 'rm -rf "$staging"' EXIT

app="$staging/Shark.app"
archive="$staging/notarize.zip" # submission only, never shipped
dmg="$staging/Shark-$version.dmg"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
[ -f Resources/GoogleService-Info.plist ] && cp Resources/GoogleService-Info.plist "$app/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" -c "Set :CFBundleVersion ${BUILD_NUMBER:-$version}" "$app/Contents/Info.plist"
cp "$bin/Shark" "$app/Contents/MacOS/"
if [[ "${APP_SANDBOX:-0}" == 1 ]]; then
  # The App Store build sends no Apple Events (App Review refused the Finder exception), so it declares no use for them.
  /usr/libexec/PlistBuddy -c "Delete :SUFeedURL" -c "Delete :SUPublicEDKey" -c "Delete :NSAppleEventsUsageDescription" "$app/Contents/Info.plist"
else
  [[ -d "$bin/Sparkle.framework" ]] || { echo "Sparkle.framework missing from $bin" >&2; exit 1; }
  mkdir -p "$app/Contents/Frameworks"
  ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
  install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/Shark"
fi
cp -R Assets/Icons "$app/Contents/Resources/Icons"
# SwiftPM's resource bundle backs L10n (and Bundle.module, which traps if missing); the same
# .lproj folders in the app's own Resources let SwiftUI string literals resolve.
for bundle in "$bin"/Shark_*.bundle; do
    [ -d "$bundle" ] || continue
    cp -R "$bundle" "$app/Contents/Resources/"
    cp -R "$bundle"/Contents/Resources/*.lproj "$app/Contents/Resources/"
done
scripts/make-icon.sh "$app"

# Extract release dSYM debug symbols for crash reporting
dsymutil "$bin/Shark" -o "$staging/Shark.app.dSYM"

# Embed provisioning profile if provided or if packaging sandboxed app with Entitlements/Shark.provisionprofile
profile_path=""
if [[ -n "${PROVISIONING_PROFILE:-}" && -f "${PROVISIONING_PROFILE}" ]]; then
  profile_path="${PROVISIONING_PROFILE}"
elif [[ "${APP_SANDBOX:-0}" == 1 && -f "Entitlements/Shark.provisionprofile" ]]; then
  profile_path="Entitlements/Shark.provisionprofile"
fi

if [[ -n "$profile_path" ]]; then
  echo "==> Embedding provisioning profile: $profile_path"
  cp "$profile_path" "$app/Contents/embedded.provisionprofile"
fi

# Strip all extended attributes (e.g. com.apple.quarantine) before codesigning.
# App Store and TestFlight validation reject bundles with com.apple.quarantine (ITMS-91109).
xattr -cr "$app"

entitlements_args=()
if [[ "${APP_SANDBOX:-0}" == 1 ]]; then
  entitlements_file="$staging/Shark.entitlements"
  cp Entitlements/Shark.entitlements "$entitlements_file"
  # App Review rejects temporary exceptions (guideline 2.4.5(i)); fail here instead of in review.
  if grep -q "temporary-exception" "$entitlements_file"; then
    echo "Entitlements/Shark.entitlements holds a temporary exception, which App Review refuses." >&2; exit 1
  fi

  # Ensure application-identifier and developer team-identifier match embedded provisioning profile (ITMS-90886)
  if [[ -f "$app/Contents/embedded.provisionprofile" ]]; then
    profile_entitlements="$staging/profile-entitlements.plist"
    if security cms -D -i "$app/Contents/embedded.provisionprofile" | plutil -extract "Entitlements" xml1 -o "$profile_entitlements" - 2>/dev/null; then
      prof_app_id=$(/usr/libexec/PlistBuddy -c "Print :com.apple.application-identifier" "$profile_entitlements" 2>/dev/null || true)
      prof_team_id=$(/usr/libexec/PlistBuddy -c "Print :com.apple.developer.team-identifier" "$profile_entitlements" 2>/dev/null || true)
      if [[ -n "$prof_app_id" ]]; then
        /usr/libexec/PlistBuddy -c "Delete :com.apple.application-identifier" "$entitlements_file" 2>/dev/null || true
        /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $prof_app_id" "$entitlements_file"
      fi
      if [[ -n "$prof_team_id" ]]; then
        /usr/libexec/PlistBuddy -c "Delete :com.apple.developer.team-identifier" "$entitlements_file" 2>/dev/null || true
        /usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $prof_team_id" "$entitlements_file"
      fi
    fi
  fi
  entitlements_args=(--entitlements "$entitlements_file")
elif [[ -f "Entitlements/Shark-Direct.entitlements" ]]; then
  entitlements_args=(--entitlements Entitlements/Shark-Direct.entitlements)
fi

# Remove any ad-hoc signature applied during compilation so codesign generates a clean signature
codesign --remove-signature "$app/Contents/MacOS/Shark" 2>/dev/null || true

timestamp_args=()
if [[ "$notarize" == 1 || "${REQUIRE_TIMESTAMP:-0}" == 1 ]]; then
  timestamp_args=(--timestamp)
elif curl -s --connect-timeout 2 http://timestamp.apple.com/ts01 >/dev/null 2>&1; then
  timestamp_args=(--timestamp)
fi

# Sparkle's helpers are signed inside out before the app (Sparkle's documented order).
sparkle="$app/Contents/Frameworks/Sparkle.framework"
if [[ -d "$sparkle" ]]; then
  sign_args=(--force --sign "$identity")
  [[ "$identity" != - ]] && sign_args+=(--options runtime ${timestamp_args[@]+"${timestamp_args[@]}"})
  codesign "${sign_args[@]}" "$sparkle/Versions/B/XPCServices/Installer.xpc"
  codesign "${sign_args[@]}" --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
  codesign "${sign_args[@]}" "$sparkle/Versions/B/Autoupdate"
  codesign "${sign_args[@]}" "$sparkle/Versions/B/Updater.app"
  codesign "${sign_args[@]}" "$sparkle"
fi

if [[ "$identity" == - ]]; then
  codesign --force ${entitlements_args[@]+"${entitlements_args[@]}"} --sign - "$app"
else
  codesign --force --options runtime ${timestamp_args[@]+"${timestamp_args[@]}"} ${entitlements_args[@]+"${entitlements_args[@]}"} --sign "$identity" "$app"
fi
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" "$archive"

if [[ "$notarize" == 1 ]]; then
  echo "Submitting $archive to Apple Notary Service..."
  xcrun notarytool submit "$archive" --wait \
    --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD"
  echo "Notarization completed successfully. Stapling ticket..."
  retry xcrun stapler staple "$app"
  retry xcrun stapler validate "$app"
  spctl --assess --type execute --verbose=2 "$app"
fi
# Drag-to-Applications installer, built from the final (stapled) app.
dmg_src="$staging/dmg"
mkdir "$dmg_src"
cp -R "$app" "$dmg_src/Shark.app"
ln -s /Applications "$dmg_src/Applications"
hdiutil create -volname "Shark" -srcfolder "$dmg_src" -ov -format UDZO "$dmg" >/dev/null
if [[ "$identity" != - ]]; then
  codesign --force ${timestamp_args[@]+"${timestamp_args[@]}"} --sign "$identity" "$dmg"
fi
if [[ "$notarize" == 1 ]]; then
  xcrun notarytool submit "$dmg" --wait \
    --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD"
  retry xcrun stapler staple "$dmg"
  retry xcrun stapler validate "$dmg"
fi

# Replace only this package, leaving other release artifacts intact.
rm -rf dist/Shark.app dist/Shark.app.dSYM
mv "$app" dist/Shark.app
mv "$staging/Shark.app.dSYM" dist/Shark.app.dSYM
mv "$dmg" "dist/Shark-$version.dmg"
(cd dist && shasum -a 256 "Shark-$version.dmg" > "Shark-$version.dmg.sha256")

# Sparkle feed for the DMG, signed with SPARKLE_PRIVATE_KEY (CI) or the key in the login keychain.
if [[ "${APP_SANDBOX:-0}" != 1 ]]; then
  sign_update="${SHARK_BUILD_PATH:-.build/package}/artifacts/sparkle/Sparkle/bin/sign_update"
  if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
    signature=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign_update" --ed-key-file - "dist/Shark-$version.dmg")
  elif ! signature=$("$sign_update" "dist/Shark-$version.dmg" 2>/dev/null); then
    signature=""
    echo "No Sparkle signing key: dist/appcast.xml not written." >&2
  fi
  if [[ -n "$signature" ]]; then
    notes=$(bash scripts/extract-release-notes.sh "$version" --user-only 2>/dev/null \
      | sed -E 's/&/\&amp;/g; s/</\&lt;/g; s/\*\*([^*]+)\*\*/<b>\1<\/b>/g; s/^- (.*)/<li>\1<\/li>/' || true)
    minimum=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" Resources/Info.plist)
    cat > dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Shark</title>
    <item>
      <title>Shark $version</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>${BUILD_NUMBER:-$version}</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/andronasef/shark/releases/tag/v$version</sparkle:fullReleaseNotesLink>
      <description><![CDATA[<ul>$notes</ul>]]></description>
      <enclosure url="https://github.com/andronasef/shark/releases/download/v$version/Shark-$version.dmg" type="application/octet-stream" $signature/>
    </item>
  </channel>
</rss>
XML
  fi
fi

if [[ "${UPLOAD_CRASHLYTICS_SYMBOLS:-0}" == 1 ]]; then
  scripts/upload-symbols.sh "dist/Shark.app.dSYM"
fi

echo "dist/Shark-$version.dmg"
