# Phase 3: Marketing Website

**Date:** 2026-05-15
**Status:** Approved

## Overview

Build out the `sidetrack-web` Next.js application into a complete marketing and support site for Sidetrack. The site handles the full customer journey: discovery → purchase → download → support → license recovery.

## Tech Stack

- **Framework:** Next.js 16 (App Router, React Server Components by default)
- **Styling:** Tailwind CSS 4
- **Deployment:** Vercel (connected to `sidetrack-web` repo)
- **Email delivery:** Resend (for contact form and license recovery relay)
- **Payments:** Paddle Billing JavaScript overlay

## Pages

### `/` — Landing Page

The primary conversion page. Sections (top to bottom):

1. **Nav** — Logo, "Download", "Pricing", "Support" links; "Buy Now" CTA button
2. **Hero** — Tagline, one-sentence description, screenshot or short screen recording of the popover in action, "Download Free Trial" + "Buy Now" buttons
3. **Features** — 3–4 highlights (e.g., "Works with any link", "Stays out of your way", "Auto-updates", "One-time purchase")
4. **How it works** — 3-step flow: install → register URL scheme → click any download link
5. **Pricing** — Single price card, "Buy Now" triggers Paddle overlay, trial callout ("Try free — 5 downloads, no account needed")
6. **Footer** — Links to all pages, copyright

### `/pricing`

Minimal page: price, one-sentence value prop, "Buy Now" button (Paddle overlay), trial callout. Exists as a standalone destination for direct links and ads.

### `/download`

Fetches the latest GitHub Release via the GitHub REST API at request time (using `next: { revalidate: 3600 }` cache). Renders:
- Current version number and release date
- "Download for macOS" button linking directly to the DMG asset URL
- System requirement (macOS 14+)
- Brief Gatekeeper installation note ("Right-click → Open on first launch if macOS warns you")

Implementation: a Next.js API route or RSC that calls `https://api.github.com/repos/[owner]/sidetrack/releases/latest` and extracts the DMG asset download URL.

### `/support`

- FAQ covering: installation/Gatekeeper, how the URL scheme works, custom download folder, what happens when the trial ends, how to move license to a new Mac
- Contact form at the bottom (name, email, message) — submits to `/api/contact`

### `/license-recovery`

- Single email input field and "Send my key" button
- Submits to `/api/license-recovery`
- Success state: "Check your email — we've sent your license key to [email]"
- Error state: "No purchase found for that address. Try another email or contact support."

### `/terms`

Static page. Standard terms of service covering: license grant (single user, non-transferable), no warranty, limitation of liability, governing law. Generated from a reputable template and customized.

### `/privacy`

Static page. Covers:
- The app itself collects no personal data
- TelemetryDeck collects privacy-preserving anonymous usage signals (link to TelemetryDeck privacy policy)
- Paddle collects payment and billing data (link to Paddle privacy policy)
- The website uses no tracking cookies
- Contact form data is used only to respond and not stored beyond email delivery

### `/contact`

Contact form (name, email, subject, message) submitting to `/api/contact`. Same handler as the support page form — subject line differentiates the source.

## API Routes

### `POST /api/contact`

Validates fields (non-empty name, valid email format, non-empty message). Sends an email to the developer's address via Resend. Returns 200 on success, 400 on validation failure, 500 on delivery failure.

No database — emails go directly to the developer's inbox. Rate-limit: 5 submissions per IP per hour via Vercel Edge Middleware (stateless serverless functions cannot use in-memory stores; use Vercel KV or omit rate-limiting in v1 and rely on Resend's own abuse protection).

### `POST /api/license-recovery`

Accepts `{ email: string }`. Calls Paddle's API to look up purchases by email and trigger a license key resend. Returns a generic success message regardless of whether the email matched (prevents email enumeration). On Paddle API error, returns 500 with a message directing the user to contact support.

## Paddle Checkout Integration

Load the Paddle JavaScript snippet in `layout.tsx`:

```tsx
<Script src="https://cdn.paddle.com/paddle/v2/paddle.js" />
```

Initialize with the Paddle environment and vendor ID in a client component (`PaddleProvider`). "Buy Now" buttons call:

```ts
Paddle.Checkout.open({ items: [{ priceId: '[PADDLE_PRICE_ID]', quantity: 1 }] })
```

On checkout success, Paddle emails the license key directly to the customer — no webhook handling required for the website (webhook handling is Phase 4).

`NEXT_PUBLIC_PADDLE_VENDOR_ID` and `NEXT_PUBLIC_PADDLE_PRICE_ID` are stored as Vercel environment variables. `PADDLE_API_KEY` (server-side only) is used by the license-recovery API route.

## Environment Variables

| Variable | Side | Description |
|---|---|---|
| `NEXT_PUBLIC_PADDLE_VENDOR_ID` | Client | Paddle vendor/seller ID |
| `NEXT_PUBLIC_PADDLE_PRICE_ID` | Client | Paddle price ID for the product |
| `PADDLE_API_KEY` | Server | Paddle API key for license recovery lookups |
| `RESEND_API_KEY` | Server | Resend API key for contact form email delivery |
| `CONTACT_EMAIL` | Server | Developer email address for contact form delivery |

## Static Assets

- `public/appcast.xml` — generated and committed by the Phase 1 GitHub Actions release workflow; served at `/appcast.xml` for Sparkle
- `public/Sidetrack-latest.dmg` — optional redirect alias; simpler to use the GitHub Release direct URL
- App screenshots and hero image in `public/images/`

## Deployment

Connect the `sidetrack-web` GitHub repo to Vercel. Production branch: `main`. Preview deployments on all PRs.

Custom domain configured in Vercel dashboard (DNS setup is Phase 4). Until the domain is live, the Vercel-assigned `.vercel.app` URL is used for testing.

## Testing

- Verify Paddle overlay opens and completes a test purchase in sandbox mode
- Verify `/download` page resolves the correct DMG URL from the GitHub Releases API
- Verify `/api/contact` delivers email to the developer inbox
- Verify `/api/license-recovery` returns a generic success for both matched and unmatched emails
- Verify `appcast.xml` is accessible at `/appcast.xml`
- Verify all pages render without JavaScript (RSC / progressive enhancement)
