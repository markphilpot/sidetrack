# Phase 1: Build & Distribution Pipeline Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transition Sidetrack to Developer ID direct distribution with a fully automated GitHub Actions pipeline that builds, notarizes, packages a DMG, creates a GitHub Release, and publishes an updated appcast.xml on every push to `main`.

**Architecture:** Remove MAS sandbox, add Sparkle 2.x via SPM for auto-updates, create a single GitHub Actions workflow that handles the complete release pipeline end-to-end. The appcast.xml lives in `sidetrack-web/public/` so Vercel serves it at the Sparkle feed URL.

**Tech Stack:** Xcode 15+, Sparkle 2.x (SPM), `xcrun notarytool`, `create-dmg`, GitHub Actions macOS runner, GitHub Releases API.

---

## File Map

| File | Action |
|---|---|
| `Sidetrack/Sidetrack/Sidetrack.entitlements` | Create — release entitlements (no sandbox) |
| `Sidetrack/Sidetrack/Sidetrack-Debug.entitlements` | Create — debug entitlements |
| `Sidetrack/Sidetrack/Info.plist` | Modify — add Sparkle keys |
| `Sidetrack/Sidetrack/AppDelegate.swift` | Modify — add SPUStandardUpdaterController |
| `Sidetrack/ExportOptions.plist` | Create — Developer ID export config for xcodebuild |
| `.github/workflows/release.yml` | Create — full release pipeline |
| `sidetrack-web/public/appcast.xml` | Create — initial Sparkle feed |

---

### Task 1: Create entitlements files

The project has no entitlements file yet. We need one for release (Developer ID, no sandbox) and one for debug builds.

**Files:**
- Create: `Sidetrack/Sidetrack/Sidetrack.entitlements`
- Create: `Sidetrack/Sidetrack/Sidetrack-Debug.entitlements`

- [ ] **Step 1: Create the release entitlements file**

`Sidetrack/Sidetrack/Sidetrack.entitlements`:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-write</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 2: Create the debug entitlements file**

`Sidetrack/Sidetrack/Sidetrack-Debug.entitlements`:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-write</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 3: Wire entitlements in Xcode**

In Xcode → select the `Sidetrack` target → Build Settings → search "Code Signing Entitlements":
- Debug: set to `Sidetrack/Sidetrack-Debug.entitlements`
- Release: set to `Sidetrack/Sidetrack.entitlements`

Also set:
- Code Signing Style: `Manual` (both Debug and Release)
- Code Signing Identity (Release): `Developer ID Application`
- Code Signing Identity (Debug): `Sign to Run Locally` (or your personal team)
- Development Team: your Apple Developer team ID

- [ ] **Step 4: Verify build still succeeds**

```bash
cd Sidetrack
xcodebuild build -project Sidetrack.xcodeproj -scheme Sidetrack -configuration Debug 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add Sidetrack/Sidetrack/Sidetrack.entitlements Sidetrack/Sidetrack/Sidetrack-Debug.entitlements Sidetrack/Sidetrack.xcodeproj/project.pbxproj
git commit -m "build: add Developer ID entitlements, remove MAS sandbox"
```

---

### Task 2: Add Sparkle via SPM

**Files:**
- Modify: `Sidetrack/Sidetrack.xcodeproj` (via Xcode UI)
- Modify: `Sidetrack/Sidetrack/AppDelegate.swift`
- Modify: `Sidetrack/Sidetrack/Info.plist`

- [ ] **Step 1: Add Sparkle package in Xcode**

In Xcode → File → Add Package Dependencies:
- URL: `https://github.com/sparkle-project/Sparkle`
- Version rule: Up to Next Major Version, starting from `2.0.0`
- Add `Sparkle` library to the `Sidetrack` target

- [ ] **Step 2: Generate the EdDSA key pair**

After the package resolves, Sparkle's tools are in the package cache. Run:
```bash
$(find ~/Library/Developer/Xcode/DerivedData -name "generate_keys" 2>/dev/null | head -1)
```
If not found via DerivedData, build once and check:
```bash
find . -name "generate_keys" 2>/dev/null
```

This outputs:
```
Private key saved. PUBLIC KEY (add to Info.plist):
<base64 string here>
```

Save the public key string for Step 4. The private key is saved to your macOS Keychain automatically. **Also export it** for GitHub Actions:
```bash
$(find ~/Library/Developer/Xcode/DerivedData -name "generate_keys" 2>/dev/null | head -1) --export-private-key
```
Save the output as the `SPARKLE_PRIVATE_KEY` GitHub Secret value.

- [ ] **Step 3: Add Sparkle keys to Info.plist**

`Sidetrack/Sidetrack/Info.plist` — add inside the root `<dict>`:
```xml
<key>SUFeedURL</key>
<string>https://sidetrack.timeheart.org/appcast.xml</string>
<key>SUPublicEDKey</key>
<string>PASTE_PUBLIC_KEY_FROM_STEP_2_HERE</string>
<key>SUEnableAutomaticChecks</key>
<true/>
<key>SUScheduledCheckInterval</key>
<integer>86400</integer>
```

- [ ] **Step 4: Wire SPUStandardUpdaterController into AppDelegate**

`Sidetrack/Sidetrack/AppDelegate.swift` — add import and property:
```swift
import AppKit
import SwiftUI
import UserNotifications
import Sparkle

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    // ... rest unchanged
```

- [ ] **Step 5: Verify build**

```bash
cd Sidetrack
xcodebuild build -project Sidetrack.xcodeproj -scheme Sidetrack -configuration Debug 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 6: Commit**

```bash
git add Sidetrack/Sidetrack/Info.plist Sidetrack/Sidetrack/AppDelegate.swift Sidetrack/Sidetrack.xcodeproj/
git commit -m "feat: integrate Sparkle 2.x auto-updater"
```

---

### Task 3: Create ExportOptions.plist

This file tells `xcodebuild -exportArchive` to use Developer ID signing for direct distribution.

**Files:**
- Create: `Sidetrack/ExportOptions.plist`

- [ ] **Step 1: Create the file**

`Sidetrack/ExportOptions.plist`:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>developer-id</string>
    <key>teamID</key>
    <string>YOUR_APPLE_TEAM_ID</string>
    <key>signingStyle</key>
    <string>manual</string>
    <key>signingCertificate</key>
    <string>Developer ID Application</string>
    <key>stripSwiftSymbols</key>
    <true/>
</dict>
</plist>
```

Replace `YOUR_APPLE_TEAM_ID` with your 10-character Apple Developer team ID (visible in developer.apple.com → Membership).

- [ ] **Step 2: Commit**

```bash
git add Sidetrack/ExportOptions.plist
git commit -m "build: add Developer ID export options plist"
```

---

### Task 4: Create the initial appcast.xml

This placeholder file will be overwritten by the GitHub Actions workflow on each release. It needs to exist in the repo so Vercel serves it immediately on deploy.

**Files:**
- Create: `sidetrack-web/public/appcast.xml`

- [ ] **Step 1: Create the file**

`sidetrack-web/public/appcast.xml`:
```xml
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatriculon.com/xml/rss/sparkle/2.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">
    <channel>
        <title>Sidetrack</title>
        <description>Sidetrack release feed</description>
        <language>en</language>
    </channel>
</rss>
```

- [ ] **Step 2: Commit**

```bash
git add sidetrack-web/public/appcast.xml
git commit -m "feat: add initial empty appcast.xml for Sparkle feed"
```

---

### Task 5: Create the GitHub Actions release workflow

**Files:**
- Create: `.github/workflows/release.yml`

- [ ] **Step 1: Create the workflow directory**

```bash
mkdir -p .github/workflows
```

- [ ] **Step 2: Create the workflow file**

`.github/workflows/release.yml`:
```yaml
name: Release

on:
  push:
    branches: [main]

jobs:
  release:
    runs-on: macos-15
    permissions:
      contents: write

    steps:
      - name: Checkout
        uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Get version
        id: version
        run: |
          VERSION=$(xcodebuild -project Sidetrack/Sidetrack.xcodeproj \
            -scheme Sidetrack \
            -showBuildSettings 2>/dev/null \
            | grep "MARKETING_VERSION" | head -1 | awk '{print $3}')
          echo "version=$VERSION" >> $GITHUB_OUTPUT
          echo "tag=v$VERSION" >> $GITHUB_OUTPUT

      - name: Check if tag exists
        run: |
          if git rev-parse "${{ steps.version.outputs.tag }}" >/dev/null 2>&1; then
            echo "Tag ${{ steps.version.outputs.tag }} already exists. Bump MARKETING_VERSION to release."
            exit 1
          fi

      - name: Import certificate
        env:
          DEVELOPER_ID_CERTIFICATE_P12: ${{ secrets.DEVELOPER_ID_CERTIFICATE_P12 }}
          CERTIFICATE_PASSWORD: ${{ secrets.CERTIFICATE_PASSWORD }}
        run: |
          echo "$DEVELOPER_ID_CERTIFICATE_P12" | base64 --decode > /tmp/certificate.p12
          security create-keychain -p "" build.keychain
          security default-keychain -s build.keychain
          security unlock-keychain -p "" build.keychain
          security import /tmp/certificate.p12 -k build.keychain \
            -P "$CERTIFICATE_PASSWORD" -T /usr/bin/codesign
          security set-key-partition-list -S apple-tool:,apple: -s -k "" build.keychain

      - name: Import notarization key
        env:
          NOTARIZATION_API_KEY: ${{ secrets.NOTARIZATION_API_KEY }}
        run: |
          mkdir -p ~/.private_keys
          echo "$NOTARIZATION_API_KEY" | base64 --decode \
            > ~/.private_keys/AuthKey_${{ secrets.NOTARIZATION_API_KEY_ID }}.p8

      - name: Build archive
        run: |
          xcodebuild archive \
            -project Sidetrack/Sidetrack.xcodeproj \
            -scheme Sidetrack \
            -configuration Release \
            -archivePath $RUNNER_TEMP/Sidetrack.xcarchive \
            CODE_SIGN_STYLE=Manual \
            "CODE_SIGN_IDENTITY=Developer ID Application" \
            DEVELOPMENT_TEAM=${{ secrets.APPLE_TEAM_ID }}

      - name: Export archive
        run: |
          xcodebuild -exportArchive \
            -archivePath $RUNNER_TEMP/Sidetrack.xcarchive \
            -exportOptionsPlist Sidetrack/ExportOptions.plist \
            -exportPath $RUNNER_TEMP/export \
            DEVELOPMENT_TEAM=${{ secrets.APPLE_TEAM_ID }}

      - name: Create DMG
        run: |
          brew install create-dmg
          create-dmg \
            --volname "Sidetrack" \
            --window-pos 200 120 \
            --window-size 660 400 \
            --icon-size 100 \
            --icon "Sidetrack.app" 180 190 \
            --hide-extension "Sidetrack.app" \
            --app-drop-link 480 185 \
            "$RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg" \
            "$RUNNER_TEMP/export/"

      - name: Sign DMG
        run: |
          codesign --sign "Developer ID Application" \
            --timestamp \
            "$RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg"

      - name: Notarize DMG
        run: |
          xcrun notarytool submit \
            "$RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg" \
            --key ~/.private_keys/AuthKey_${{ secrets.NOTARIZATION_API_KEY_ID }}.p8 \
            --key-id ${{ secrets.NOTARIZATION_API_KEY_ID }} \
            --issuer ${{ secrets.NOTARIZATION_API_ISSUER_ID }} \
            --wait

      - name: Staple DMG
        run: |
          xcrun stapler staple \
            "$RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg"

      - name: Sign update (Sparkle EdDSA)
        id: sparkle_sign
        env:
          SPARKLE_PRIVATE_KEY: ${{ secrets.SPARKLE_PRIVATE_KEY }}
        run: |
          # Find Sparkle's sign_update tool in the SPM cache
          SIGN_UPDATE=$(find ~/Library/Developer/Xcode/DerivedData -name "sign_update" 2>/dev/null | head -1)
          if [ -z "$SIGN_UPDATE" ]; then
            # Build Sparkle tools if not cached
            cd Sidetrack
            xcodebuild -resolvePackageDependencies -project Sidetrack.xcodeproj -scheme Sidetrack
            SIGN_UPDATE=$(find ~/Library/Developer/Xcode/DerivedData -name "sign_update" 2>/dev/null | head -1)
          fi

          # Write private key to temp file
          echo "$SPARKLE_PRIVATE_KEY" | base64 --decode > /tmp/sparkle_private_key

          SIGNATURE=$("$SIGN_UPDATE" \
            "$RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg" \
            --ed-key-file /tmp/sparkle_private_key)
          rm /tmp/sparkle_private_key

          LENGTH=$(stat -f%z "$RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg")
          echo "signature=$SIGNATURE" >> $GITHUB_OUTPUT
          echo "length=$LENGTH" >> $GITHUB_OUTPUT

      - name: Create GitHub Release
        id: create_release
        uses: softprops/action-gh-release@v2
        with:
          tag_name: ${{ steps.version.outputs.tag }}
          name: Sidetrack ${{ steps.version.outputs.version }}
          files: $RUNNER_TEMP/Sidetrack-${{ steps.version.outputs.version }}.dmg
          generate_release_notes: true

      - name: Update appcast.xml
        run: |
          DATE=$(date -u "+%a, %d %b %Y %H:%M:%S +0000")
          DMG_URL="${{ fromJSON(steps.create_release.outputs.assets)[0].browser_download_url }}"

          cat > sidetrack-web/public/appcast.xml << EOF
          <?xml version="1.0" encoding="utf-8"?>
          <rss version="2.0" xmlns:sparkle="http://www.andymatriculon.com/xml/rss/sparkle/2.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">
              <channel>
                  <title>Sidetrack</title>
                  <description>Sidetrack release feed</description>
                  <language>en</language>
                  <item>
                      <title>Version ${{ steps.version.outputs.version }}</title>
                      <pubDate>$DATE</pubDate>
                      <sparkle:version>$(echo ${{ steps.version.outputs.version }} | tr -d '.')</sparkle:version>
                      <sparkle:shortVersionString>${{ steps.version.outputs.version }}</sparkle:shortVersionString>
                      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
                      <enclosure
                          url="$DMG_URL"
                          length="${{ steps.sparkle_sign.outputs.length }}"
                          type="application/octet-stream"
                          sparkle:edSignature="${{ steps.sparkle_sign.outputs.signature }}"
                      />
                  </item>
              </channel>
          </rss>
          EOF

          git config user.name "github-actions[bot]"
          git config user.email "github-actions[bot]@users.noreply.github.com"
          git add sidetrack-web/public/appcast.xml
          git commit -m "release: update appcast.xml for v${{ steps.version.outputs.version }}"
          git push
```

- [ ] **Step 3: Add APPLE_TEAM_ID to GitHub Secrets**

In GitHub → repository → Settings → Secrets and variables → Actions, add:
- `APPLE_TEAM_ID` — your 10-character team ID
- `DEVELOPER_ID_CERTIFICATE_P12` — base64-encoded .p12: `base64 -i YourCert.p12 | pbcopy`
- `CERTIFICATE_PASSWORD` — .p12 export password
- `NOTARIZATION_API_KEY_ID` — from App Store Connect → Keys
- `NOTARIZATION_API_ISSUER_ID` — from App Store Connect → Keys
- `NOTARIZATION_API_KEY` — base64-encoded .p8: `base64 -i AuthKey_KEYID.p8 | pbcopy`
- `SPARKLE_PRIVATE_KEY` — from `generate_keys --export-private-key` in Task 2 Step 2

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/release.yml
git commit -m "ci: add GitHub Actions release workflow"
```

---

### Task 6: Verify the pipeline

- [ ] **Step 1: Push to main and watch the Actions run**

```bash
git push origin main
```

Open GitHub → Actions → the triggered run. Monitor each step.

- [ ] **Step 2: Verify notarization cleared**

After the workflow completes, download the DMG from the GitHub Release and run:

```bash
spctl --assess --type open --verbose /path/to/Sidetrack-1.0.0.dmg
```
Expected output includes: `source=Notarized Developer ID`

- [ ] **Step 3: Verify Gatekeeper on a clean machine**

On a Mac not signed into your developer account, mount the DMG and drag the app to Applications. Double-click to launch — macOS should open it without a "cannot verify developer" warning (you may see "downloaded from the internet" prompt; clicking Open is normal).

- [ ] **Step 4: Verify appcast.xml is committed and accessible**

```bash
curl https://sidetrack.timeheart.org/appcast.xml
```
(Once Vercel is deployed — may need to wait for Phase 3/4 for this step.)

Locally, verify the file was committed correctly:
```bash
cat sidetrack-web/public/appcast.xml
```
Expected: contains the version, DMG URL, and EdDSA signature from the just-completed run.
