# Releasing

Releases are signed with Developer ID, notarised and built on a maintainer's Mac. CI has no signing keys.

## One-time setup

0. The Sparkle update key (EdDSA) in the login keychain, account `cleanersnap`. Its public half is `SUPublicEDKey` in `scripts/Info.plist`. Back it up with `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account cleanersnap -x ~/Documents/cleanersnap-sparkle.key` (outside the repo, never commit it) and keep the file somewhere safe, such as a password manager. It is needed for every update; without it no installed copy can be updated.

1. A **Developer ID Application** certificate (team `W6GD3S4634`) in the login keychain.
2. Notarisation credentials stored in the keychain, using an app-specific password from account.apple.com:

   ```bash
   xcrun notarytool store-credentials cshot-notary --apple-id <apple-id> --team-id W6GD3S4634
   ```

## Each release

1. Bump `CFBundleShortVersionString` **and** `CFBundleVersion` in `scripts/Info.plist` (Sparkle compares the build number, so it must always go up), then merge to `main`.
2. `scripts/perf-gate.sh`, from a terminal that has Accessibility access, writes `docs/perf-results.md`. Leave the mouse and keyboard alone while it runs. It replaces `build/release`, so run it before the next step.
3. `scripts/release.sh` builds a universal app, checks the signature, notarises and staples the app and the DMG, and writes `build/release/CleanerSnap-<version>.dmg` and `.zip`.
   Use `--no-notarize` for a quick local signing check (it still runs the appcast step, which needs the key).
4. Tag `v<version>`, push the tag, and attach all five files (versioned and unversioned DMG/zip, plus `appcast.xml`) to the GitHub release, marked latest.
   The unversioned `CleanerSnap.dmg` keeps `https://github.com/crusell/cleanersnap/releases/latest/download/CleanerSnap.dmg` pointing at the newest release.

## Updates

Installed apps check `https://github.com/crusell/cleanersnap/releases/latest/download/appcast.xml`. Sparkle verifies the EdDSA signature on the zip before installing.
