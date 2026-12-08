# Releasing Shark

## Choose the distribution route

The [release action](../.github/workflows/release.yml) builds a universal app for Apple silicon and Intel, signs it with Developer ID, notarizes it, staples Apple's ticket, and publishes a DMG installer and its SHA-256 checksum on GitHub Releases. Tests, signature verification, notarization acceptance, and Gatekeeper assessment must pass before publication.

**The DMG job publishes direct downloads only.** Developer ID is Apple's certificate for distribution outside the store. The separate `appstore` job in the same workflow uploads a sandboxed build to App Store Connect (see below); it never submits for review. See [Apple's distribution overview](https://developer.apple.com/macos/distribution/).

## One-time GitHub setup

1. Push this repository to GitHub. No remote is configured in this checkout yet.
2. Review `Resources/Info.plist`. The bundle identifier is set to `com.increasinglabs.shark`; keep it stable afterward.
3. In Keychain Access, export your **Developer ID Application** certificate **with its private key** as a password-protected `.p12`. An Apple Development certificate is not a substitute.
4. Open the GitHub repository's **Settings → Secrets and variables → Actions** and add these repository secrets:

| Secret | Value |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64` | Base64 contents of the exported `.p12` (`base64 -i DeveloperID.p12`, pasted as one value). |
| `DEVELOPER_ID_P12_PASSWORD` | The password you chose when exporting it. |
| `SIGN_IDENTITY` | Full identity name, such as `Developer ID Application: Your Name (TEAMID)`. |
| `NOTARY_APPLE_ID` | Your Apple Account email. |
| `NOTARY_TEAM_ID` | Your Apple Developer team ID. |
| `NOTARY_PASSWORD` | An [app-specific password](https://support.apple.com/102654) for notarization, not your account password. |
| `SPARKLE_PRIVATE_KEY` | The Sparkle EdDSA private key that signs updates. It lives in the login keychain of the Mac that ran `generate_keys`; export it with `.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-key.txt`, paste the file's one line, then delete the file. |

Keep certificates, private keys, and passwords out of Git. The action imports the certificate into a temporary keychain and removes it at the end, including on failure. Both release jobs run on the `xcode-27` Apple Silicon image with its preinstalled Xcode 27.0 explicitly selected through `DEVELOPER_DIR`, matching the local Xcode 27.0 / Swift 6.4 toolchain without installing another Xcode. The package declares Swift 6.2 as its minimum toolchain; the app still targets macOS 14+.

## Publish a version

1. Update `CHANGELOG.md` and move the release's entries under a dated version heading. Ensure `### User Changelog` contains plain-English, non-technical descriptions of what's new and improved for users. This user changelog is automatically extracted by `scripts/extract-release-notes.sh` for GitHub Releases, in-app update alerts, and App Store Connect (`dist/appstore-whats-new.txt`).
2. Build and test, then check the app on a clean Mac. Verify file access, split panes, previews, and the terminal. The universal package targets macOS 14+, but testing on supported macOS versions is still needed.
3. Commit the release, then push an unused version tag:

   ```sh
   git tag v1.0.0-alpha
   git push origin v1.0.0-alpha
   ```

The action accepts `vMAJOR.MINOR.PATCH` and semver prerelease tags (e.g. `v1.0.0-alpha`). It publishes `Shark-<version>.dmg` and `Shark-<version>.dmg.sha256` with release notes extracted from `CHANGELOG.md` featuring the User Changelog at top. A failure leaves the tag in place without publishing a new release. Fix the cause, then rerun the failed action for that tag when the code is unchanged; use a new version tag if you change the code. An existing release is never silently overwritten.

For a workflow-only repair, use **Actions › Release › Run workflow** on `main` and enter the existing version tag in `release_tag`. This uses the repaired workflow from `main` but checks out and builds the existing tag; the tag is never moved. For the hover timing regression, only `HoverPreviewTests.swift` is taken from the workflow revision; all app sources remain at the tag. Manual runs skip App Store uploads by default to avoid duplicating an already successful upload; opt in with `upload_appstore=true` when needed. CLI equivalent: `gh workflow run release.yml --ref main -f release_tag=v1.0.0-alpha.2`.

To check a download, put the file and its `.sha256` in the same directory and run:

```sh
shasum -a 256 -c Shark-1.0.0-alpha.dmg.sha256
```

## Updates (Sparkle)

Every install outside the Mac App Store, from the DMG or Homebrew, updates itself with [Sparkle](https://sparkle-project.org). The app reads its feed from `SUFeedURL` (`https://shark.andronasef.com/appcast.xml`) and trusts only updates signed with the key whose public half is `SUPublicEDKey` in `Resources/Info.plist`. Losing the private key means existing installs can never update again, so keep a backup of it outside the keychain.

`scripts/package.sh` embeds `Sparkle.framework`, signs its helpers, signs the DMG with `sign_update` and writes `dist/appcast.xml`. The release action commits that file to `website/public/appcast.xml` on `main`, and Cloudflare Pages serves it. The Homebrew cask is marked `auto_updates true` so `brew upgrade` leaves Sparkle's updates alone. The App Store build is compiled without Sparkle (`--disable-default-traits`) and drops the two `SU` keys.

Sparkle compares `CFBundleVersion`, not the marketing version, and ignores everything after a `-`. Public builds therefore need an integer `BUILD_NUMBER` higher than every earlier release (CI uses the workflow run number).

## Package locally

```sh
scripts/package.sh 1.0.0-alpha
```

This creates an **ad hoc signed development package** in `dist/`, without notarization. It is for local validation and is not suitable for public downloads. Run `bash scripts/test-package.sh` to check release validation without compiling. Release build products use `.build/package` so they do not share the live development app's hot reload build. `SHARK_BUILD_PATH` can override this scratch directory.

For a public package, first import your Developer ID certificate into your keychain, set `SIGN_IDENTITY` and the three `NOTARY_*` environment variables listed above, then run:

```sh
REQUIRE_NOTARIZATION=1 BUILD_NUMBER=100 scripts/package.sh 1.0.0-alpha
```

The script stops when credentials are missing, notarization is rejected, stapling fails, or Gatekeeper rejects the app. Never publish the local ad hoc build in place of a signed release.

## Mac App Store upload

On every `v*` tag the `appstore` job runs `scripts/package-appstore.sh`, which builds the sandboxed app (`Entitlements/Shark.entitlements`), signs it with Apple Distribution, wraps it in a Mac Installer-signed `.pkg`, and uploads it with `xcrun altool`. It does nothing until `APPSTORE_P12_BASE64` exists, so DMG-only releases keep working.

Versions: the App Store only accepts digits and dots. Because version 1.0.0 is closed in App Store Connect, prerelease tags `v1.0.0-alpha.N` map to App Store version `1.0.N` (e.g. `1.0.4` for alpha 4). The build number (`CFBundleVersion`) is the workflow run number, which always increases.

Repository secrets:

| Secret | Value |
| --- | --- |
| `APPSTORE_P12_BASE64`, `APPSTORE_P12_PASSWORD` | One `.p12` exported from Keychain Access holding both the **Apple Distribution** and **3rd Party Mac Developer Installer** certificates (select both, export), base64 encoded |
| `APPSTORE_PROFILE_BASE64` | The Mac App Store provisioning profile for `com.increasinglabs.shark` (the file kept at `Entitlements/Shark.provisionprofile`, which is git-ignored), base64 encoded |
| `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID`, `NOTARY_PASSWORD` | Already set for notarization; the upload reuses the Apple ID and app-specific password |

Encode with `base64 -i file | pbcopy`. After the upload processes in App Store Connect, pick the build on the app version, finish screenshots, privacy and review notes, and submit it yourself.

The Mac App Store build sends no Apple Events and holds no temporary exceptions. App Review refused `com.apple.security.temporary-exception.apple-events` for `com.apple.finder` (guideline 2.4.5(i)), so the Finder code (Empty Trash through Finder and the Finder listing of the Trash) compiles only with the `Sparkle` trait, `package.sh` drops `NSAppleEventsUsageDescription` from the App Store `Info.plist`, and it stops if `Entitlements/Shark.entitlements` holds any `temporary-exception` key. In the App Store build, Empty Trash deletes the items in `~/.Trash` itself after the user confirms, and it can read that folder only after the user grants it with Grant Access… (an open panel). Do not add a temporary exception back.

Before the first submission, verify the sandboxed build by running it: folder access and bookmarks across launches, the embedded terminal, and compression behave differently under App Sandbox. Run `bash scripts/package-appstore.sh 1.0.0` locally to produce the same package.
