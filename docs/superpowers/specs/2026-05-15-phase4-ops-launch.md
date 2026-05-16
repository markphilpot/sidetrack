# Phase 4: Ops & Launch

**Date:** 2026-05-15
**Status:** Approved

## Overview

Wire together the outputs of Phases 1–3 into a live, publicly accessible product. Configure DNS, validate the end-to-end purchase and update flows, handle Paddle edge cases, and execute the launch checklist.

## Prerequisites

- Phase 1 complete: notarized DMG published to GitHub Releases, `appcast.xml` committed to `sidetrack-web/public/`
- Phase 2 complete: licensing and TelemetryDeck integrated and tested
- Phase 3 complete: Vercel deployment live on the `.vercel.app` preview URL

## Domain & DNS

Point the production domain to Vercel:

1. Add the domain in the Vercel project dashboard → "Domains"
2. Create an `A` record pointing to Vercel's IP (`76.76.21.21`) at the apex (`@`)
3. Create a `CNAME` record for `www` pointing to `cname.vercel-dns.com`
4. Vercel provisions a TLS certificate automatically via Let's Encrypt

Once DNS propagates, verify:
- `https://sidetrack.timeheart.org/appcast.xml` is reachable (critical — Sparkle in shipped builds points here)
- `https://sidetrack.timeheart.org/download` resolves to the correct DMG link
- Paddle checkout works on the production domain (Paddle requires domain allowlisting in the dashboard)

**Update `Info.plist`:** Ensure `SUFeedURL` in the app points to the production domain before the first public release is built. This value is baked into the binary and cannot be changed after distribution.

## Paddle Webhook

Add a Paddle webhook listener at `/api/paddle-webhook` in the Next.js app (Phase 3 API routes).

**Required events to handle:**

| Event | Action |
|---|---|
| `transaction.completed` | Log for records; Paddle handles key delivery via email automatically |
| `transaction.refunded` | Log; no automatic in-app revocation for v1 (acceptable for a low-priced one-time purchase) |
| `customer.updated` | No action required |

**Webhook signature validation:** Verify the `Paddle-Signature` header on every request using the webhook secret from the Paddle dashboard. Reject any request that fails validation with HTTP 401.

`PADDLE_WEBHOOK_SECRET` stored as a Vercel environment variable (server-side only).

For v1, refund handling is manual: if a customer requests a refund and then contacts support to use the app anyway, handle case-by-case. Full automatic license revocation is out of scope.

## End-to-End Validation

Run through the complete user journey before announcing:

1. Fresh Mac (or VM) with no prior Sidetrack installation
2. Visit the landing page → click "Download Free Trial" → install DMG → confirm Gatekeeper clears
3. Register the `sidetrack://` URL scheme by launching the app
4. Trigger 5 downloads → confirm trial counter increments → confirm paywall sheet appears on the 6th
5. Click "Buy Now" → complete a real Paddle purchase → receive license key email
6. Enter key in the paywall sheet → confirm activation → confirm further downloads work
7. Quit and relaunch the app → confirm licensed state persists (Keychain survives relaunch)
8. Delete and reinstall the app → confirm trial counter persists (Keychain survives reinstall)
9. Trigger a Sparkle update check (temporarily point `SUFeedURL` at an appcast with a higher version) → confirm update sheet appears and update installs cleanly

## Gatekeeper Verification

This is the most common friction point for direct-download apps. Verify on a clean machine:

```bash
spctl --assess --type exec --verbose /Applications/Sidetrack.app
```

Expected output: `source=Notarized Developer ID`. If it shows any warning, the notarization or stapling step in the GitHub Actions workflow has an issue.

Also verify the DMG itself:
```bash
spctl --assess --type open --verbose Sidetrack-1.0.0.dmg
```

## Launch Checklist

### Before announcing

- [ ] `SUFeedURL` points to production domain in the shipped binary
- [ ] Paddle domain allowlist includes production domain
- [ ] All website pages live and linked correctly
- [ ] Privacy policy and terms linked from the footer
- [ ] Contact form delivers to developer inbox
- [ ] License recovery form returns a response (success or graceful error)
- [ ] TelemetryDeck signals appearing in dashboard from a test run
- [ ] Gatekeeper clears on a clean machine
- [ ] Sparkle update flow tested end-to-end

### Submission to directories

Submit to the following after launch:

- **MacUpdate** (`macupdate.com/app/submit`) — largest dedicated Mac app directory
- **AlternativeTo** — list Sidetrack as an alternative to common download managers
- **Product Hunt** — schedule a launch for a Tuesday–Thursday for best visibility

### Optional (post-launch)

- **Setapp** — separate distribution model (subscription-based, ~30% revenue share); worth revisiting after validating direct sales
- **Website analytics** — add Fathom or Plausible to the Next.js site once baseline traffic justifies it (deferred from v1)

## Ongoing Operations

After launch, the release cadence is:
1. Bump `MARKETING_VERSION` in Xcode
2. Push to `main`
3. GitHub Actions builds, notarizes, publishes the DMG to GitHub Releases, and updates `appcast.xml`
4. Sparkle notifies existing users automatically on their next daily check

No manual steps required per release after the pipeline is validated.
