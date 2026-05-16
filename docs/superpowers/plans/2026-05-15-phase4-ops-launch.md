# Phase 4: Ops & Launch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Connect Phases 1–3 into a live product: wire the custom domain, add a Paddle webhook listener, run the end-to-end purchase and update flows, and execute the launch checklist.

**Architecture:** DNS points the custom domain to Vercel. The `appcast.xml` in `sidetrack-web/public/` is served at the URL baked into the app binary. A single `/api/paddle-webhook` Next.js API route validates Paddle signatures and logs events. All launch validation is manual walkthroughs on a clean machine.

**Tech Stack:** Vercel (DNS + hosting), Paddle Billing webhooks, GitHub Releases, Sparkle.

**Prerequisites:** Phase 1, 2, and 3 fully deployed and working on the Vercel preview URL before starting this phase.

**Working directory for web commands:** `sidetrack-web/`

---

## File Map

| File | Action |
|---|---|
| `src/app/api/paddle-webhook/route.ts` | Create — Paddle event receiver with signature verification |

All other work in this phase is configuration (Vercel dashboard, Paddle dashboard, DNS registrar) rather than code.

---

### Task 1: Configure custom domain on Vercel

- [ ] **Step 1: Add the domain in Vercel**

Vercel dashboard → select the `sidetrack-web` project → Settings → Domains → Add Domain:
- Enter: `sidetrack.timeheart.org`
- Click Add

Vercel shows the required DNS records. Copy them.

- [ ] **Step 2: Create DNS records at your registrar**

At wherever `timeheart.org` is registered, add:

| Type | Name | Value |
|---|---|---|
| `A` | `sidetrack` | `76.76.21.21` |
| `CNAME` | `www.sidetrack` | `cname.vercel-dns.com` |

If Vercel shows a different IP or CNAME target, use those values — they take precedence over this plan.

- [ ] **Step 3: Wait for propagation and verify**

DNS propagation typically takes a few minutes to a few hours. Check:
```bash
dig sidetrack.timeheart.org A +short
```
Expected: `76.76.21.21`

Then verify TLS and routing:
```bash
curl -I https://sidetrack.timeheart.org
```
Expected: HTTP 200 with `x-vercel-id` header present.

- [ ] **Step 4: Verify appcast.xml is live**

```bash
curl https://sidetrack.timeheart.org/appcast.xml
```
Expected: the Sparkle appcast XML content. If it returns 404, confirm the file was committed to `sidetrack-web/public/appcast.xml` and the Vercel deployment is on the latest commit.

- [ ] **Step 5: Allow the production domain in Paddle**

Paddle dashboard → Paddle.js → Allowed Domains → add `sidetrack.timeheart.org`. Without this, the Paddle checkout overlay will be blocked on the production site.

---

### Task 2: Add Paddle webhook receiver

**Files:**
- Create: `src/app/api/paddle-webhook/route.ts`

- [ ] **Step 1: Get the webhook secret from Paddle**

Paddle dashboard → Developer → Notifications → create a new endpoint:
- URL: `https://sidetrack.timeheart.org/api/paddle-webhook`
- Events to subscribe: `transaction.completed`, `transaction.refunded`

Copy the webhook secret key that Paddle generates.

- [ ] **Step 2: Add the secret to Vercel environment variables**

Vercel dashboard → project → Settings → Environment Variables:
- Add `PADDLE_WEBHOOK_SECRET` with the value from Step 1

Trigger a redeployment so the new env var takes effect.

- [ ] **Step 3: Create the webhook route**

```bash
mkdir -p src/app/api/paddle-webhook
```

`src/app/api/paddle-webhook/route.ts`:
```ts
import { NextRequest, NextResponse } from 'next/server'
import crypto from 'crypto'

function verifyPaddleSignature(rawBody: string, signatureHeader: string, secret: string): boolean {
  // Paddle signature format: ts=TIMESTAMP;h1=SIGNATURE
  const parts = Object.fromEntries(
    signatureHeader.split(';').map((part) => part.split('=', 2) as [string, string])
  )
  const { ts, h1 } = parts
  if (!ts || !h1) return false

  const signed = `${ts}:${rawBody}`
  const expected = crypto.createHmac('sha256', secret).update(signed).digest('hex')
  return crypto.timingSafeEqual(Buffer.from(h1), Buffer.from(expected))
}

export async function POST(req: NextRequest) {
  const rawBody = await req.text()
  const signatureHeader = req.headers.get('paddle-signature') ?? ''
  const secret = process.env.PADDLE_WEBHOOK_SECRET

  if (!secret) {
    console.error('PADDLE_WEBHOOK_SECRET not configured')
    return NextResponse.json({ error: 'Misconfigured' }, { status: 500 })
  }

  if (!verifyPaddleSignature(rawBody, signatureHeader, secret)) {
    return NextResponse.json({ error: 'Invalid signature' }, { status: 401 })
  }

  const event = JSON.parse(rawBody) as { event_type: string; data: unknown }

  switch (event.event_type) {
    case 'transaction.completed':
      // Paddle emails the license key directly — no action required here.
      // Log for records.
      console.log('Paddle: transaction.completed', JSON.stringify(event.data))
      break

    case 'transaction.refunded':
      // Log for manual review. No automatic license revocation in v1.
      console.log('Paddle: transaction.refunded', JSON.stringify(event.data))
      break

    default:
      // Ignore other event types
      break
  }

  return NextResponse.json({ received: true })
}
```

- [ ] **Step 4: Deploy**

```bash
git add src/app/api/paddle-webhook/
git commit -m "feat: add Paddle webhook receiver with signature verification"
git push
```

Wait for Vercel to deploy (watch the Vercel dashboard or `vercel --prod` if you have the CLI).

- [ ] **Step 5: Send a test webhook from Paddle**

Paddle dashboard → Developer → Notifications → your endpoint → Send test event → select `transaction.completed`.

Check Vercel function logs (Vercel dashboard → project → Deployments → latest → Functions tab) to confirm the webhook was received and logged without a 401.

---

### Task 3: End-to-end validation walkthrough

Run through the full user journey on a clean machine (a fresh macOS VM or a Mac signed out of your developer account works well).

- [ ] **Step 1: Install and Gatekeeper check**

1. Visit `https://sidetrack.timeheart.org/download`
2. Download the DMG
3. Open the DMG, drag Sidetrack to Applications
4. Launch Sidetrack

Expected: no Gatekeeper block. If macOS shows "downloaded from the internet", click Open — this is normal. The app should NOT show "cannot verify developer".

Verify via Terminal on the test machine:
```bash
spctl --assess --type exec --verbose /Applications/Sidetrack.app
```
Expected output includes: `source=Notarized Developer ID`

- [ ] **Step 2: Trial flow**

1. Click a download link (or use the app via a test URL) five times to complete 5 downloads
2. Attempt a 6th download
3. Confirm the `LicenseSheet` paywall appears

- [ ] **Step 3: Purchase and activation flow**

1. In the paywall, click "Buy Sidetrack"
2. Complete the Paddle checkout with a real card (or use a Paddle sandbox if available)
3. Check the purchase email — confirm the license key arrived
4. Enter the key in the "I already bought it" flow
5. Confirm "Activated — thank you!" and the download proceeds

- [ ] **Step 4: License persistence across relaunch**

1. Quit Sidetrack completely (right-click menu bar icon → Quit or via Activity Monitor)
2. Relaunch Sidetrack
3. Attempt a download — confirm it proceeds without the paywall

Expected: licensed state persists via Keychain.

- [ ] **Step 5: License persistence across reinstall**

1. Delete `/Applications/Sidetrack.app`
2. Reinstall from the DMG
3. Launch and attempt a download

Expected: licensed state still active (Keychain survives app deletion).

- [ ] **Step 6: Trial persistence across reinstall**

On a separate machine (or after clearing the license via Settings → Deactivate):
1. Complete 3 trial downloads
2. Delete and reinstall the app
3. Attempt a download

Expected: trial counter shows 2 remaining (not reset to 5), confirming Keychain persistence.

- [ ] **Step 7: Sparkle update check**

To test without shipping a new version:
1. In Xcode, temporarily set `MARKETING_VERSION` to `0.9` in Debug build settings
2. Build and run the Debug app locally
3. From the menu bar → Sparkle checks `appcast.xml`, sees version 1.0, and offers an update

Expected: Sparkle presents an update sheet offering the current published version.

Revert the version change after testing:
```bash
# In Xcode project settings, restore MARKETING_VERSION to 1.0
```

---

### Task 4: Execute launch checklist

Work through this list top to bottom before announcing.

- [ ] **Verify appcast.xml feed URL in the shipped binary**

On the installed production app:
```bash
defaults read /Applications/Sidetrack.app/Contents/Info.plist SUFeedURL
```
Expected: `https://sidetrack.timeheart.org/appcast.xml`

- [ ] **Verify all website pages are live**

Open each URL and confirm it loads:
- `https://sidetrack.timeheart.org`
- `https://sidetrack.timeheart.org/pricing`
- `https://sidetrack.timeheart.org/download`
- `https://sidetrack.timeheart.org/support`
- `https://sidetrack.timeheart.org/contact`
- `https://sidetrack.timeheart.org/license-recovery`
- `https://sidetrack.timeheart.org/terms`
- `https://sidetrack.timeheart.org/privacy`
- `https://sidetrack.timeheart.org/appcast.xml`

- [ ] **Verify footer links from every page**

Check that Terms and Privacy are linked in the footer on every page.

- [ ] **Verify contact form delivers email**

Submit the contact form with a test message. Confirm delivery to your inbox within a few minutes.

- [ ] **Verify TelemetryDeck is receiving signals**

Open the TelemetryDeck dashboard. Confirm `app.launched` and at least one `download.started` signal has appeared from the validation walkthrough.

- [ ] **Submit to MacUpdate**

Go to `https://www.macupdate.com/app/submit` and submit the app listing. Required info:
- App name: Sidetrack
- Category: Utilities
- Developer: your name
- Website: `https://sidetrack.timeheart.org`
- Download URL: `https://sidetrack.timeheart.org/download`
- Description: 2–3 sentences about what the app does
- Version: 1.0
- macOS minimum: 14.0

- [ ] **Submit to AlternativeTo**

Go to `https://alternativeto.net/software/add/` and add Sidetrack as an alternative to common download managers (e.g., Downie, Folx).

- [ ] **Post to MacApps communities**

- `r/macapps` on Reddit: write a short "I made this" post with a screenshot
- Post to Hacker News as "Show HN: Sidetrack — a macOS menu bar download interceptor" (aim for Tuesday–Thursday morning PT for best visibility)

- [ ] **Tag the launch commit**

```bash
git tag -a launch -m "Public launch"
git push origin launch
```
