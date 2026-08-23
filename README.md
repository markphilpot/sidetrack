# Sidetrack

A macOS background app for sideloading video content. It runs invisibly — no Dock icon, no menu bar item — and shows its window when you open it from /Applications, Finder, or a launcher.

## Release Process

Releases are triggered by pushing a version tag to GitHub. The CI workflow then builds, signs, notarizes, creates a GitHub Release, and updates the Sparkle appcast automatically.

### Prerequisites

The following secrets must be configured in the GitHub repository (`Settings → Secrets and variables → Actions`):

| Secret | Description |
|---|---|
| `DEVELOPER_ID_CERTIFICATE_P12` | Base64-encoded Developer ID Application certificate (`.p12`) |
| `CERTIFICATE_PASSWORD` | Password for the `.p12` certificate |
| `APPLE_TEAM_ID` | Apple Developer Team ID (e.g. `SLU8SJJA8K`) |
| `NOTARIZATION_API_KEY` | Base64-encoded App Store Connect API key (`.p8`) |
| `NOTARIZATION_API_KEY_ID` | Key ID for the notarization API key |
| `NOTARIZATION_API_ISSUER_ID` | Issuer ID for the notarization API key |
| `SPARKLE_PRIVATE_KEY` | Base64-encoded Sparkle EdDSA private key |

To base64-encode a file for a secret:

```sh
base64 -i MyKey.p8 | pbcopy
```

### Steps to cut a release

**1. Bump the version in Xcode**

Open `Sidetrack/Sidetrack.xcodeproj`. In the project editor select the Sidetrack target, then the General tab. Update:

- **Version** (`MARKETING_VERSION`) — the user-visible version, e.g. `1.2.0`
- **Build** (`CURRENT_PROJECT_VERSION`) — increment by 1 each release

Both fields must be updated in all configurations (Debug and Release share the same values in `project.pbxproj`; Xcode updates all at once through the General tab).

**2. Commit the version bump**

```sh
git add Sidetrack/Sidetrack.xcodeproj/project.pbxproj
git commit -m "chore: bump version to 1.2.0"
git push
```

**3. Tag the release**

The tag name must match `v{MARKETING_VERSION}` exactly:

```sh
git tag v1.2.0
git push origin v1.2.0
```

Pushing the tag triggers the release workflow. Do **not** push the tag before pushing the commit — the checkout in CI checks out the tag, and the version must already be in the repo.

**4. Monitor the workflow**

Watch progress at `https://github.com/<org>/sidetrack/actions`. The full pipeline takes roughly 10–15 minutes:

1. Import signing certificate and notarization key
2. Build and archive (Release configuration, Developer ID signing)
3. Export `.app` and package as DMG
4. Sign the DMG
5. Submit to Apple for notarization (waits for approval)
6. Staple the notarization ticket
7. Sign the DMG with Sparkle EdDSA key
8. Create GitHub Release and upload the DMG
9. Regenerate `sidetrack-web/public/appcast.xml` and push to `main`

**5. Verify the release**

- Check that the GitHub Release appears with the correct tag and DMG attached.
- Check that `appcast.xml` on the website reflects the new version so existing installs receive the update prompt via Sparkle.

### Hotfix releases

Follow the same steps — bump the patch version (e.g. `1.2.0` → `1.2.1`), commit, tag, push. There is no separate hotfix branch; every release goes through `main`.
