# Phase 1: Build & Distribution Pipeline

**Date:** 2026-05-15
**Status:** Approved

## Overview

Transition Sidetrack from Mac App Store sandboxed distribution to direct-download distribution signed with a Developer ID certificate. Integrate Sparkle for in-app auto-updates and establish a GitHub Actions pipeline that builds, signs, notarizes, packages, and publishes a release DMG on every push to `main`.

## Scope

- Remove MAS sandbox entitlements; configure Developer ID entitlements
- Integrate Sparkle via Swift Package Manager
- GitHub Actions workflow: build → sign → notarize → staple → DMG → GitHub Release → appcast.xml

Out of scope: website hosting of appcast.xml (that URL is configured here but the hosting infra is Phase 4).

## Entitlements Changes

Remove the Mac App Store sandbox entitlement (`com.apple.security.app-sandbox`). The app will be distributed outside the MAS and does not need to be sandboxed.

Retain only the entitlements the app actually requires:

```xml
com.apple.security.network.client          <!-- outgoing URLSession downloads -->
com.apple.security.files.user-selected.read-write  <!-- security-scoped download folder bookmark -->
```

User notifications do not require an entitlement for direct distribution.

Two entitlements files are needed:
- `Sidetrack.entitlements` — used for release builds (Developer ID)
- `Sidetrack-Debug.entitlements` — used for debug/local builds (can retain sandbox for safety)

## Sparkle Integration

Add Sparkle via Swift Package Manager:
- Package URL: `https://github.com/sparkle-project/Sparkle`
- Version: latest stable 2.x release

**Info.plist additions:**
```
SUFeedURL = https://sidetrack.timeheart.org/appcast.xml
SUEnableAutomaticChecks = YES
SUScheduledCheckInterval = 86400   (24 hours)
```

**App integration:**
- Add `SPUStandardUpdaterController` as a stored property on `AppDelegate`
- Wire "Check for Updates…" menu item to the updater (even if the app has no menu bar menu, the updater handles the update UI sheet itself)
- No custom update UI needed — Sparkle's standard sheet is sufficient for v1

**EdDSA signing key:**
- Generate an EdDSA key pair with Sparkle's `generate_keys` tool
- Private key stored in GitHub Secrets (`SPARKLE_PRIVATE_KEY`)
- Public key embedded in `Info.plist` (`SUPublicEDKey`)
- All DMG artifacts in the appcast must be signed with the private key

## GitHub Actions Workflow

File: `.github/workflows/release.yml`
Trigger: push to `main`

### Steps

1. **Checkout** — full clone with `fetch-depth: 0` for version tag access
2. **Import certificate** — decode `DEVELOPER_ID_CERTIFICATE_P12` from base64, import into a temporary keychain with `CERTIFICATE_PASSWORD`
3. **Build** — `xcodebuild archive` with `CODE_SIGN_IDENTITY="Developer ID Application"` and `DEVELOPMENT_TEAM`
4. **Export** — `xcodebuild -exportArchive` with a `Developer ID` export options plist
5. **Notarize** — `xcrun notarytool submit` using App Store Connect API key credentials; wait for approval
6. **Staple** — `xcrun stapler staple` the notarization ticket to the `.app`
7. **Package DMG** — create a DMG with `create-dmg` (installed via Homebrew in the runner); name pattern: `Sidetrack-{version}.dmg`
8. **Sign DMG** — sign the DMG artifact with `codesign`; generate EdDSA signature with Sparkle's `sign_update` tool
9. **Create GitHub Release** — use `gh release create` tagged `v{version}`, attaching the DMG
10. **Update appcast.xml** — generate or update `sidetrack-web/public/appcast.xml` with the new release entry (version, URL, EdDSA signature, length, release notes); commit and push to trigger a Vercel redeploy

### Version scheme

Version is read from the Xcode project's `MARKETING_VERSION` (`CFBundleShortVersionString`). The workflow fails if the version tag already exists on the remote, preventing accidental duplicate releases.

### GitHub Secrets required

| Secret | Description |
|---|---|
| `DEVELOPER_ID_CERTIFICATE_P12` | Base64-encoded `.p12` export of the Developer ID Application certificate |
| `CERTIFICATE_PASSWORD` | Password for the `.p12` |
| `NOTARIZATION_API_KEY_ID` | App Store Connect API key ID |
| `NOTARIZATION_API_ISSUER_ID` | App Store Connect API issuer ID |
| `NOTARIZATION_API_KEY` | Base64-encoded `.p8` API key file |
| `SPARKLE_PRIVATE_KEY` | EdDSA private key for signing update artifacts |
| `GITHUB_TOKEN` | Automatically provided; used for release creation and appcast commit |

## appcast.xml Structure

```xml
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatriculon.com/xml/rss/sparkle/2.0/">
  <channel>
    <title>Sidetrack</title>
    <item>
      <title>Version 1.0.1</title>
      <pubDate>Thu, 15 May 2026 00:00:00 +0000</pubDate>
      <sparkle:version>10001</sparkle:version>
      <sparkle:shortVersionString>1.0.1</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure
        url="https://sidetrack.timeheart.org/releases/Sidetrack-1.0.1.dmg"
        length="[bytes]"
        type="application/octet-stream"
        sparkle:edSignature="[base64 EdDSA signature]"
      />
    </item>
  </channel>
</rss>
```

The workflow generates this file programmatically; it is committed into `sidetrack-web/public/` so Vercel serves it at the configured `SUFeedURL`.

## Testing

Before the first real release:
- Run the workflow on a branch targeting a test tag to verify all steps complete without error
- Download the produced DMG on a fresh Mac (or VM) not signed into the developer account and verify Gatekeeper clears it cleanly
- Verify Sparkle detects an update by temporarily pointing `SUFeedURL` at a local appcast with a higher version number
