#!/bin/zsh
# Builds a Developer ID signed, notarised CleanerSnap.dmg + CleanerSnap.zip in build/release/.
# Usage: scripts/release.sh [--no-notarize]
# SKIP_APPCAST=1 leaves out the update feed, which needs the Sparkle key (perf-gate.sh does).
# One-time setup: Developer ID Application certificate in the login keychain, and
#   xcrun notarytool store-credentials cshot-notary --apple-id <id> --team-id W6GD3S4634
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM=W6GD3S4634
PROFILE=cshot-notary
OUT=build/release
APP=$OUT/CleanerSnap.app
ID="Developer ID Application: Cristoffer Crusell ($TEAM)"
notarize=${1:-}

rm -rf $OUT && mkdir -p $OUT
BUNDLE_APP=$APP CODESIGN_IDENTITY=$ID BUILD_FLAGS="--arch arm64 --arch x86_64" SIGN_FLAGS="-o runtime --timestamp" scripts/bundle.sh

codesign -d --entitlements - $APP 2>/dev/null | grep -q get-task-allow && { echo "get-task-allow present"; exit 1; }
version=$(defaults read "$PWD/$APP/Contents/Info.plist" CFBundleShortVersionString)

submit() { xcrun notarytool submit "$1" --keychain-profile $PROFILE --wait; }

if [[ $notarize != --no-notarize ]]; then
  ditto -c -k --keepParent $APP $OUT/upload.zip
  submit $OUT/upload.zip
  rm $OUT/upload.zip
  xcrun stapler staple $APP
fi

# Zip of the stapled app, and a DMG with an Applications shortcut.
ditto -c -k --keepParent $APP "$OUT/CleanerSnap-$version.zip"
stage=$(mktemp -d)
ditto $APP $stage/CleanerSnap.app
ln -s /Applications $stage/Applications
hdiutil create -quiet -volname CleanerSnap -srcfolder $stage -format UDZO "$OUT/CleanerSnap-$version.dmg"
rm -rf $stage
codesign --sign "$ID" --timestamp "$OUT/CleanerSnap-$version.dmg"

if [[ $notarize != --no-notarize ]]; then
  submit "$OUT/CleanerSnap-$version.dmg"
  xcrun stapler staple "$OUT/CleanerSnap-$version.dmg"
  spctl -a -vv -t install "$OUT/CleanerSnap-$version.dmg"
fi
# Sparkle feed: one item pointing at this release's zip, signed with the EdDSA key in the login keychain
# (account "cleanersnap", made with generate_keys). Uploaded as a release asset; SUFeedURL points at the latest one.
if [[ -z ${SKIP_APPCAST:-} ]]; then
  feed=$(mktemp -d)
  cp "$OUT/CleanerSnap-$version.zip" $feed/
  .build/artifacts/sparkle/Sparkle/bin/generate_appcast --account cleanersnap \
    --download-url-prefix "https://github.com/crusell/cleanersnap/releases/download/v$version/" \
    --full-release-notes-url "https://github.com/crusell/cleanersnap/releases/tag/v$version" \
    --link https://github.com/crusell/cleanersnap -o $OUT/appcast.xml $feed
  rm -rf $feed
fi

# Stable names for the "latest" link: github.com/crusell/cleanersnap/releases/latest/download/CleanerSnap.dmg
cp "$OUT/CleanerSnap-$version.dmg" $OUT/CleanerSnap.dmg
cp "$OUT/CleanerSnap-$version.zip" $OUT/CleanerSnap.zip
ls -lh $OUT
