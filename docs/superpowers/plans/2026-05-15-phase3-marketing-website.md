# Phase 3: Marketing Website Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build out the `sidetrack-web` Next.js app into a complete marketing and support site covering the full customer journey from discovery through purchase, download, and support.

**Architecture:** Next.js 16 App Router with React Server Components by default. Two dynamic API routes handle contact form email delivery (Resend) and license key recovery (Paddle API). Paddle checkout runs as a client-side overlay loaded via a `PaddleProvider` client component. The `/download` page fetches the latest GitHub Release at request time with a 1-hour cache.

**Tech Stack:** Next.js 16, React 19, TypeScript, Tailwind CSS 4, Resend SDK, Paddle Billing JS, Vercel.

**Working directory for all commands:** `sidetrack-web/`

---

## File Map

| File | Action |
|---|---|
| `src/components/Nav.tsx` | Create — site navigation |
| `src/components/Footer.tsx` | Create — site footer |
| `src/components/PaddleProvider.tsx` | Create — Paddle Billing client init |
| `src/app/layout.tsx` | Modify — add Nav, Footer, PaddleProvider, Paddle script |
| `src/app/page.tsx` | Modify — full landing page |
| `src/app/pricing/page.tsx` | Create — pricing page |
| `src/app/download/page.tsx` | Create — download page (GitHub Releases API) |
| `src/app/support/page.tsx` | Create — FAQ + contact form |
| `src/app/contact/page.tsx` | Create — contact form |
| `src/app/license-recovery/page.tsx` | Create — license recovery form |
| `src/app/terms/page.tsx` | Create — terms of service |
| `src/app/privacy/page.tsx` | Create — privacy policy |
| `src/app/api/contact/route.ts` | Create — email delivery via Resend |
| `src/app/api/license-recovery/route.ts` | Create — Paddle license resend |

---

### Task 1: Install dependencies

**Files:** `package.json`

- [ ] **Step 1: Install Resend SDK**

```bash
cd sidetrack-web
npm install resend
```

- [ ] **Step 2: Verify dev server starts**

```bash
npm run dev
```
Open `http://localhost:3000` — confirm the default Next.js page loads. Stop with Ctrl+C.

- [ ] **Step 3: Set up environment variables**

Create `sidetrack-web/.env.local` (never commit this file):
```
NEXT_PUBLIC_PADDLE_VENDOR_ID=your-paddle-vendor-id
NEXT_PUBLIC_PADDLE_PRICE_ID=your-paddle-price-id
PADDLE_API_KEY=your-paddle-api-key
RESEND_API_KEY=your-resend-api-key
CONTACT_EMAIL=your@email.com
```

Get these values from:
- Paddle dashboard → Seller profile (vendor ID) and Catalog → Prices (price ID)
- Paddle dashboard → Developer → API Keys
- Resend dashboard → API Keys (create one scoped to send)

- [ ] **Step 4: Commit package changes**

```bash
git add package.json package-lock.json
git commit -m "feat: add Resend dependency"
```

---

### Task 2: Create Nav and Footer components

**Files:**
- Create: `src/components/Nav.tsx`
- Create: `src/components/Footer.tsx`

- [ ] **Step 1: Create the Nav component**

`src/components/Nav.tsx`:
```tsx
import Link from 'next/link'

export default function Nav() {
  return (
    <nav className="border-b border-gray-200 bg-white">
      <div className="mx-auto max-w-4xl px-6 py-4 flex items-center justify-between">
        <Link href="/" className="font-semibold text-gray-900 text-lg">
          Sidetrack
        </Link>
        <div className="flex items-center gap-6 text-sm text-gray-600">
          <Link href="/download" className="hover:text-gray-900">Download</Link>
          <Link href="/pricing" className="hover:text-gray-900">Pricing</Link>
          <Link href="/support" className="hover:text-gray-900">Support</Link>
          <Link
            href="/pricing"
            className="bg-blue-600 text-white px-4 py-1.5 rounded-full hover:bg-blue-700 transition-colors"
          >
            Buy Now
          </Link>
        </div>
      </div>
    </nav>
  )
}
```

- [ ] **Step 2: Create the Footer component**

`src/components/Footer.tsx`:
```tsx
import Link from 'next/link'

export default function Footer() {
  return (
    <footer className="border-t border-gray-200 bg-white mt-auto">
      <div className="mx-auto max-w-4xl px-6 py-8">
        <div className="flex flex-col sm:flex-row items-center justify-between gap-4 text-sm text-gray-500">
          <p>© {new Date().getFullYear()} Sidetrack. All rights reserved.</p>
          <div className="flex gap-6">
            <Link href="/terms" className="hover:text-gray-900">Terms</Link>
            <Link href="/privacy" className="hover:text-gray-900">Privacy</Link>
            <Link href="/support" className="hover:text-gray-900">Support</Link>
            <Link href="/contact" className="hover:text-gray-900">Contact</Link>
            <Link href="/license-recovery" className="hover:text-gray-900">License Recovery</Link>
          </div>
        </div>
      </div>
    </footer>
  )
}
```

- [ ] **Step 3: Commit**

```bash
git add src/components/Nav.tsx src/components/Footer.tsx
git commit -m "feat: add Nav and Footer components"
```

---

### Task 3: Create PaddleProvider and update layout

**Files:**
- Create: `src/components/PaddleProvider.tsx`
- Modify: `src/app/layout.tsx`

- [ ] **Step 1: Create PaddleProvider**

`src/components/PaddleProvider.tsx`:
```tsx
'use client'

import { useEffect } from 'react'
import Script from 'next/script'

declare global {
  interface Window {
    Paddle?: {
      Setup: (options: { vendor: number; eventCallback?: (event: unknown) => void }) => void
      Checkout: { open: (options: { items: { priceId: string; quantity: number }[] }) => void }
      Environment: { set: (env: string) => void }
    }
  }
}

export function PaddleScript() {
  return (
    <Script
      src="https://cdn.paddle.com/paddle/v2/paddle.js"
      strategy="afterInteractive"
      onLoad={() => {
        if (window.Paddle) {
          window.Paddle.Setup({ vendor: Number(process.env.NEXT_PUBLIC_PADDLE_VENDOR_ID) })
        }
      }}
    />
  )
}

export function openPaddleCheckout() {
  window.Paddle?.Checkout.open({
    items: [{ priceId: process.env.NEXT_PUBLIC_PADDLE_PRICE_ID!, quantity: 1 }],
  })
}
```

- [ ] **Step 2: Update layout.tsx**

Read the current `src/app/layout.tsx` first, then replace with:
```tsx
import type { Metadata } from 'next'
import { Geist, Geist_Mono } from 'next/font/google'
import './globals.css'
import Nav from '@/components/Nav'
import Footer from '@/components/Footer'
import { PaddleScript } from '@/components/PaddleProvider'

const geistSans = Geist({ variable: '--font-geist-sans', subsets: ['latin'] })
const geistMono = Geist_Mono({ variable: '--font-geist-mono', subsets: ['latin'] })

export const metadata: Metadata = {
  title: 'Sidetrack — Download files without leaving your flow',
  description: 'A macOS menu bar app that intercepts download links and handles them quietly in the background.',
  metadataBase: new URL('https://sidetrack.timeheart.org'),
  openGraph: {
    title: 'Sidetrack',
    description: 'Download files without leaving your flow.',
    url: 'https://sidetrack.timeheart.org',
    siteName: 'Sidetrack',
    locale: 'en_US',
    type: 'website',
  },
}

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body className={`${geistSans.variable} ${geistMono.variable} antialiased flex flex-col min-h-screen`}>
        <PaddleScript />
        <Nav />
        <main className="flex-1">{children}</main>
        <Footer />
      </body>
    </html>
  )
}
```

- [ ] **Step 3: Verify dev server**

```bash
npm run dev
```
Open `http://localhost:3000` — confirm Nav and Footer appear. Stop with Ctrl+C.

- [ ] **Step 4: Commit**

```bash
git add src/components/PaddleProvider.tsx src/app/layout.tsx
git commit -m "feat: add PaddleProvider and update root layout with Nav/Footer"
```

---

### Task 4: Build the landing page

**Files:**
- Modify: `src/app/page.tsx`

- [ ] **Step 1: Replace the landing page**

`src/app/page.tsx`:
```tsx
import Link from 'next/link'
import { openPaddleCheckout } from '@/components/PaddleProvider'

function BuyButton() {
  'use client'
  return (
    <button
      onClick={openPaddleCheckout}
      className="bg-blue-600 text-white px-8 py-3 rounded-full text-lg font-medium hover:bg-blue-700 transition-colors"
    >
      Buy Sidetrack — $9
    </button>
  )
}

const features = [
  {
    icon: '⚡',
    title: 'Works with any link',
    description: 'Register once. Every http:// and https:// link on your Mac routes through Sidetrack automatically.',
  },
  {
    icon: '🔕',
    title: 'Stays out of your way',
    description: 'Lives in your menu bar. No Dock icon, no windows, no interruptions.',
  },
  {
    icon: '🔄',
    title: 'Auto-updates',
    description: 'Sparkle-powered silent updates. You always have the latest version.',
  },
  {
    icon: '💳',
    title: 'One-time purchase',
    description: 'Pay once, own it forever. No subscriptions, no recurring charges.',
  },
]

export default function HomePage() {
  return (
    <div className="mx-auto max-w-4xl px-6">
      {/* Hero */}
      <section className="py-24 text-center">
        <h1 className="text-5xl font-bold text-gray-900 mb-6">
          Download files without<br />leaving your flow
        </h1>
        <p className="text-xl text-gray-600 mb-10 max-w-2xl mx-auto">
          Sidetrack is a macOS menu bar app that intercepts download links and handles them
          quietly in the background — so you never lose your place.
        </p>
        <div className="flex flex-col sm:flex-row items-center justify-center gap-4">
          <Link
            href="/download"
            className="border border-gray-300 text-gray-700 px-8 py-3 rounded-full text-lg font-medium hover:bg-gray-50 transition-colors"
          >
            Download Free Trial
          </Link>
          <BuyButton />
        </div>
        <p className="text-sm text-gray-500 mt-4">5 free downloads · macOS 14+ · One-time purchase</p>
      </section>

      {/* Features */}
      <section className="py-16 border-t border-gray-100">
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-8">
          {features.map((f) => (
            <div key={f.title} className="flex gap-4">
              <span className="text-2xl">{f.icon}</span>
              <div>
                <h3 className="font-semibold text-gray-900 mb-1">{f.title}</h3>
                <p className="text-gray-600 text-sm">{f.description}</p>
              </div>
            </div>
          ))}
        </div>
      </section>

      {/* How it works */}
      <section className="py-16 border-t border-gray-100">
        <h2 className="text-2xl font-bold text-gray-900 mb-8 text-center">How it works</h2>
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-8 text-center">
          {[
            { step: '1', title: 'Install', body: 'Download the app and drag it to Applications.' },
            { step: '2', title: 'Register', body: 'Sidetrack registers itself as your URL handler automatically on first launch.' },
            { step: '3', title: 'Click links', body: 'Every download link on your Mac is handled by Sidetrack. Files appear in your Downloads folder.' },
          ].map((s) => (
            <div key={s.step}>
              <div className="w-10 h-10 bg-blue-600 text-white rounded-full flex items-center justify-center font-bold mx-auto mb-3">
                {s.step}
              </div>
              <h3 className="font-semibold text-gray-900 mb-1">{s.title}</h3>
              <p className="text-gray-600 text-sm">{s.body}</p>
            </div>
          ))}
        </div>
      </section>

      {/* Pricing */}
      <section className="py-16 border-t border-gray-100 text-center">
        <h2 className="text-2xl font-bold text-gray-900 mb-4">Pricing</h2>
        <div className="inline-block border border-gray-200 rounded-2xl p-8 max-w-sm">
          <p className="text-4xl font-bold text-gray-900 mb-2">$9</p>
          <p className="text-gray-500 mb-6">One-time · Lifetime license</p>
          <BuyButton />
          <p className="text-xs text-gray-400 mt-4">
            Try free with 5 downloads — no account needed.
          </p>
        </div>
      </section>
    </div>
  )
}
```

- [ ] **Step 2: Verify in browser**

```bash
npm run dev
```
Open `http://localhost:3000`. Check: hero, features grid, how it works steps, pricing card all render correctly. Stop with Ctrl+C.

- [ ] **Step 3: Commit**

```bash
git add src/app/page.tsx
git commit -m "feat: build landing page with hero, features, how it works, and pricing"
```

---

### Task 5: Build the pricing page

**Files:**
- Create: `src/app/pricing/page.tsx`

- [ ] **Step 1: Create pricing page**

```bash
mkdir -p src/app/pricing
```

`src/app/pricing/page.tsx`:
```tsx
import type { Metadata } from 'next'
import { openPaddleCheckout } from '@/components/PaddleProvider'

export const metadata: Metadata = { title: 'Pricing — Sidetrack' }

function BuyButton() {
  'use client'
  return (
    <button
      onClick={openPaddleCheckout}
      className="w-full bg-blue-600 text-white py-3 rounded-full font-medium hover:bg-blue-700 transition-colors"
    >
      Buy Sidetrack — $9
    </button>
  )
}

export default function PricingPage() {
  return (
    <div className="mx-auto max-w-md px-6 py-24 text-center">
      <h1 className="text-3xl font-bold text-gray-900 mb-4">Simple pricing</h1>
      <p className="text-gray-600 mb-10">One price. No subscriptions. Yours forever.</p>

      <div className="border border-gray-200 rounded-2xl p-8">
        <p className="text-5xl font-bold text-gray-900 mb-1">$9</p>
        <p className="text-gray-500 mb-8">One-time purchase · Lifetime license</p>

        <ul className="text-sm text-gray-600 text-left space-y-2 mb-8">
          {[
            'Works with any download link on your Mac',
            'Menu bar app — no Dock icon, no interruptions',
            'Auto-updates via Sparkle',
            'License recovery if you lose your key',
            'Email support',
          ].map((item) => (
            <li key={item} className="flex gap-2">
              <span className="text-blue-600">✓</span> {item}
            </li>
          ))}
        </ul>

        <BuyButton />
        <p className="text-xs text-gray-400 mt-4">
          Try free — 5 downloads, no account needed.
        </p>
      </div>

      <p className="text-sm text-gray-500 mt-8">
        Already purchased?{' '}
        <a href="/license-recovery" className="text-blue-600 hover:underline">
          Recover your license key
        </a>
      </p>
    </div>
  )
}
```

- [ ] **Step 2: Verify in browser**

```bash
npm run dev
```
Navigate to `http://localhost:3000/pricing`. Stop with Ctrl+C.

- [ ] **Step 3: Commit**

```bash
git add src/app/pricing/
git commit -m "feat: add pricing page with Paddle checkout"
```

---

### Task 6: Build the download page

**Files:**
- Create: `src/app/download/page.tsx`

- [ ] **Step 1: Create download page**

```bash
mkdir -p src/app/download
```

`src/app/download/page.tsx`:
```tsx
import type { Metadata } from 'next'
import Link from 'next/link'

export const metadata: Metadata = { title: 'Download — Sidetrack' }

interface GitHubAsset {
  name: string
  browser_download_url: string
  size: number
}

interface GitHubRelease {
  tag_name: string
  published_at: string
  assets: GitHubAsset[]
}

async function getLatestRelease(): Promise<GitHubRelease | null> {
  try {
    const res = await fetch(
      'https://api.github.com/repos/markphilpot/sidetrack/releases/latest',
      {
        headers: { Accept: 'application/vnd.github+json' },
        next: { revalidate: 3600 },
      }
    )
    if (!res.ok) return null
    return res.json()
  } catch {
    return null
  }
}

function formatBytes(bytes: number): string {
  return `${(bytes / 1024 / 1024).toFixed(1)} MB`
}

function formatDate(iso: string): string {
  return new Date(iso).toLocaleDateString('en-US', {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
  })
}

export default async function DownloadPage() {
  const release = await getLatestRelease()
  const dmg = release?.assets.find((a) => a.name.endsWith('.dmg'))

  return (
    <div className="mx-auto max-w-lg px-6 py-24 text-center">
      <h1 className="text-3xl font-bold text-gray-900 mb-4">Download Sidetrack</h1>
      <p className="text-gray-600 mb-10">macOS 14 Sonoma or later required.</p>

      {dmg && release ? (
        <div className="border border-gray-200 rounded-2xl p-8">
          <a
            href={dmg.browser_download_url}
            className="block w-full bg-blue-600 text-white py-3 rounded-full font-medium hover:bg-blue-700 transition-colors mb-4"
          >
            Download for macOS
          </a>
          <p className="text-sm text-gray-500">
            Version {release.tag_name.replace('v', '')} · {formatBytes(dmg.size)} · Released{' '}
            {formatDate(release.published_at)}
          </p>
        </div>
      ) : (
        <div className="border border-gray-200 rounded-2xl p-8 text-gray-500">
          Download unavailable — please check back shortly.
        </div>
      )}

      <div className="mt-10 text-sm text-gray-500 text-left space-y-3">
        <h2 className="font-semibold text-gray-900">Installation</h2>
        <ol className="list-decimal list-inside space-y-2">
          <li>Open the DMG and drag Sidetrack to your Applications folder.</li>
          <li>
            Double-click to launch. If macOS warns you, right-click the app and choose{' '}
            <strong>Open</strong> — this is a one-time step for apps from outside the App Store.
          </li>
          <li>Sidetrack appears in your menu bar and registers as your URL handler.</li>
        </ol>
      </div>

      <p className="text-sm text-gray-500 mt-8">
        <Link href="/pricing" className="text-blue-600 hover:underline">
          Buy a license
        </Link>{' '}
        or try free with 5 downloads — no account needed.
      </p>
    </div>
  )
}
```

Note: replace `markphilpot/sidetrack` with the actual GitHub owner/repo if different.

- [ ] **Step 2: Verify in browser**

```bash
npm run dev
```
Navigate to `http://localhost:3000/download`. If the GitHub repo has a release, the DMG download button should appear with correct version and size. Stop with Ctrl+C.

- [ ] **Step 3: Commit**

```bash
git add src/app/download/
git commit -m "feat: add download page with GitHub Releases API integration"
```

---

### Task 7: Create API routes (contact + license recovery)

**Files:**
- Create: `src/app/api/contact/route.ts`
- Create: `src/app/api/license-recovery/route.ts`

- [ ] **Step 1: Create the contact API route**

```bash
mkdir -p src/app/api/contact src/app/api/license-recovery
```

`src/app/api/contact/route.ts`:
```ts
import { NextRequest, NextResponse } from 'next/server'
import { Resend } from 'resend'

const resend = new Resend(process.env.RESEND_API_KEY)

export async function POST(req: NextRequest) {
  const body = await req.json().catch(() => null)
  if (!body) {
    return NextResponse.json({ error: 'Invalid request' }, { status: 400 })
  }

  const { name, email, subject, message } = body as Record<string, string>

  if (!name?.trim() || !email?.trim() || !message?.trim()) {
    return NextResponse.json({ error: 'Name, email, and message are required.' }, { status: 400 })
  }

  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
  if (!emailRegex.test(email)) {
    return NextResponse.json({ error: 'Invalid email address.' }, { status: 400 })
  }

  try {
    await resend.emails.send({
      from: 'Sidetrack Contact <noreply@sidetrack.timeheart.org>',
      to: process.env.CONTACT_EMAIL!,
      replyTo: email,
      subject: `[Sidetrack] ${subject?.trim() || 'Contact form submission'} — from ${name}`,
      text: `Name: ${name}\nEmail: ${email}\n\n${message}`,
    })
    return NextResponse.json({ ok: true })
  } catch {
    return NextResponse.json({ error: 'Failed to send message. Please try again.' }, { status: 500 })
  }
}
```

- [ ] **Step 2: Create the license recovery API route**

`src/app/api/license-recovery/route.ts`:
```ts
import { NextRequest, NextResponse } from 'next/server'

export async function POST(req: NextRequest) {
  const body = await req.json().catch(() => null)
  if (!body) {
    return NextResponse.json({ error: 'Invalid request' }, { status: 400 })
  }

  const { email } = body as { email: string }
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
  if (!email?.trim() || !emailRegex.test(email)) {
    return NextResponse.json({ error: 'Valid email required.' }, { status: 400 })
  }

  // Paddle Billing: send a license resend request.
  // Reference: https://developer.paddle.com/api-reference/overview
  // This calls Paddle's API to find the customer by email and trigger a key resend.
  // The exact endpoint depends on your Paddle Billing setup.
  // Replace the URL and logic below once you have confirmed your Paddle API key works.
  try {
    const response = await fetch('https://api.paddle.com/customers?email=' + encodeURIComponent(email.trim()), {
      headers: {
        Authorization: `Bearer ${process.env.PADDLE_API_KEY}`,
        'Content-Type': 'application/json',
      },
    })

    // We always return success to prevent email enumeration.
    // If no customer found, we silently do nothing.
    if (response.ok) {
      const data = await response.json()
      const customers = data.data ?? []
      if (customers.length > 0) {
        // Trigger Paddle to resend the license email.
        // Exact mechanism depends on your Paddle product configuration.
        // Paddle Billing may require a custom webhook or email flow.
        // Log for manual follow-up if the API doesn't support direct resend.
        console.log(`License recovery requested for ${email} — customer found in Paddle.`)
      }
    }
  } catch {
    // Swallow errors — always return success to client
    console.error('Paddle API error during license recovery')
  }

  // Always return success (prevents email enumeration)
  return NextResponse.json({ ok: true })
}
```

Note: The exact Paddle Billing API for triggering a license resend requires confirming against your specific product configuration in the Paddle dashboard. Update the route once confirmed.

- [ ] **Step 3: Commit**

```bash
git add src/app/api/
git commit -m "feat: add contact and license-recovery API routes"
```

---

### Task 8: Build support, contact, license-recovery, terms, and privacy pages

**Files:**
- Create: `src/app/support/page.tsx`
- Create: `src/app/contact/page.tsx`
- Create: `src/app/license-recovery/page.tsx`
- Create: `src/app/terms/page.tsx`
- Create: `src/app/privacy/page.tsx`

- [ ] **Step 1: Create a shared ContactForm component**

```bash
mkdir -p src/components src/app/support src/app/contact src/app/license-recovery src/app/terms src/app/privacy
```

`src/components/ContactForm.tsx`:
```tsx
'use client'

import { useState } from 'react'

interface ContactFormProps {
  defaultSubject?: string
}

export default function ContactForm({ defaultSubject = '' }: ContactFormProps) {
  const [name, setName] = useState('')
  const [email, setEmail] = useState('')
  const [subject, setSubject] = useState(defaultSubject)
  const [message, setMessage] = useState('')
  const [status, setStatus] = useState<'idle' | 'sending' | 'sent' | 'error'>('idle')
  const [errorMsg, setErrorMsg] = useState('')

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setStatus('sending')
    setErrorMsg('')
    try {
      const res = await fetch('/api/contact', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name, email, subject, message }),
      })
      const data = await res.json()
      if (!res.ok) { setStatus('error'); setErrorMsg(data.error); return }
      setStatus('sent')
    } catch {
      setStatus('error')
      setErrorMsg('Network error. Please try again.')
    }
  }

  if (status === 'sent') {
    return <p className="text-green-600 text-sm">Message sent — we'll get back to you soon.</p>
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-4">
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">Name</label>
          <input
            type="text" required value={name} onChange={e => setName(e.target.value)}
            className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
          />
        </div>
        <div>
          <label className="block text-sm font-medium text-gray-700 mb-1">Email</label>
          <input
            type="email" required value={email} onChange={e => setEmail(e.target.value)}
            className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
          />
        </div>
      </div>
      <div>
        <label className="block text-sm font-medium text-gray-700 mb-1">Subject</label>
        <input
          type="text" value={subject} onChange={e => setSubject(e.target.value)}
          className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
      </div>
      <div>
        <label className="block text-sm font-medium text-gray-700 mb-1">Message</label>
        <textarea
          required rows={5} value={message} onChange={e => setMessage(e.target.value)}
          className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
      </div>
      {status === 'error' && <p className="text-red-600 text-sm">{errorMsg}</p>}
      <button
        type="submit" disabled={status === 'sending'}
        className="bg-blue-600 text-white px-6 py-2 rounded-full text-sm font-medium hover:bg-blue-700 disabled:opacity-50 transition-colors"
      >
        {status === 'sending' ? 'Sending…' : 'Send Message'}
      </button>
    </form>
  )
}
```

- [ ] **Step 2: Create support page**

`src/app/support/page.tsx`:
```tsx
import type { Metadata } from 'next'
import ContactForm from '@/components/ContactForm'

export const metadata: Metadata = { title: 'Support — Sidetrack' }

const faqs = [
  {
    q: 'macOS says "Sidetrack cannot be opened because the developer cannot be verified."',
    a: 'Right-click (or Control-click) the Sidetrack app icon in Applications and choose Open. Click Open in the dialog. You only need to do this once.',
  },
  {
    q: 'How do I change my download folder?',
    a: 'Click the Sidetrack menu bar icon → gear icon → Settings. Use the folder picker to choose a custom download location.',
  },
  {
    q: 'How does the URL routing work?',
    a: 'Sidetrack registers itself as the handler for http:// and https:// links. When another app opens a link, macOS routes it through Sidetrack. Sidetrack checks whether the link is a direct file download (via a HEAD request) and either downloads it or opens it in your browser.',
  },
  {
    q: 'What happens when my trial ends?',
    a: 'After 5 completed downloads, Sidetrack shows a purchase prompt when you try to download another file. Buy a license key from the prompt or at sidetrack.timeheart.org/pricing.',
  },
  {
    q: 'How do I move my license to a new Mac?',
    a: 'Open Settings → License → Deactivate on your old Mac. Then enter your license key on the new Mac via Settings → License → Enter Key. If you no longer have access to the old Mac, just enter your key on the new Mac — for a one-time purchase we don\'t enforce strict device limits.',
  },
  {
    q: 'I lost my license key. How do I get it back?',
    a: 'Visit sidetrack.timeheart.org/license-recovery and enter your purchase email. We\'ll resend your key.',
  },
]

export default function SupportPage() {
  return (
    <div className="mx-auto max-w-2xl px-6 py-16">
      <h1 className="text-3xl font-bold text-gray-900 mb-2">Support</h1>
      <p className="text-gray-600 mb-12">Frequently asked questions and contact form.</p>

      <section className="mb-16">
        <h2 className="text-xl font-semibold text-gray-900 mb-6">FAQ</h2>
        <div className="space-y-8">
          {faqs.map((faq) => (
            <div key={faq.q}>
              <h3 className="font-medium text-gray-900 mb-2">{faq.q}</h3>
              <p className="text-gray-600 text-sm">{faq.a}</p>
            </div>
          ))}
        </div>
      </section>

      <section>
        <h2 className="text-xl font-semibold text-gray-900 mb-6">Still need help?</h2>
        <ContactForm defaultSubject="Support request" />
      </section>
    </div>
  )
}
```

- [ ] **Step 3: Create contact page**

`src/app/contact/page.tsx`:
```tsx
import type { Metadata } from 'next'
import ContactForm from '@/components/ContactForm'

export const metadata: Metadata = { title: 'Contact — Sidetrack' }

export default function ContactPage() {
  return (
    <div className="mx-auto max-w-lg px-6 py-16">
      <h1 className="text-3xl font-bold text-gray-900 mb-2">Contact</h1>
      <p className="text-gray-600 mb-10">Questions, feedback, or just want to say hi.</p>
      <ContactForm />
    </div>
  )
}
```

- [ ] **Step 4: Create license recovery page**

`src/app/license-recovery/page.tsx`:
```tsx
'use client'

import { useState } from 'react'

export default function LicenseRecoveryPage() {
  const [email, setEmail] = useState('')
  const [status, setStatus] = useState<'idle' | 'sending' | 'sent' | 'error'>('idle')
  const [errorMsg, setErrorMsg] = useState('')

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setStatus('sending')
    try {
      const res = await fetch('/api/license-recovery', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email }),
      })
      const data = await res.json()
      if (!res.ok) { setStatus('error'); setErrorMsg(data.error); return }
      setStatus('sent')
    } catch {
      setStatus('error')
      setErrorMsg('Network error. Please try again.')
    }
  }

  return (
    <div className="mx-auto max-w-md px-6 py-16">
      <h1 className="text-3xl font-bold text-gray-900 mb-2">License Recovery</h1>
      <p className="text-gray-600 mb-10">
        Enter the email address you used to purchase Sidetrack and we'll resend your license key.
      </p>

      {status === 'sent' ? (
        <p className="text-green-600">
          Check your email — if a purchase was found, your license key is on its way.
          If you don't receive it within a few minutes,{' '}
          <a href="/contact" className="underline">contact support</a>.
        </p>
      ) : (
        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-gray-700 mb-1">Purchase email</label>
            <input
              type="email" required value={email} onChange={e => setEmail(e.target.value)}
              placeholder="you@example.com"
              className="w-full border border-gray-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
            />
          </div>
          {status === 'error' && <p className="text-red-600 text-sm">{errorMsg}</p>}
          <button
            type="submit" disabled={status === 'sending'}
            className="bg-blue-600 text-white px-6 py-2 rounded-full text-sm font-medium hover:bg-blue-700 disabled:opacity-50 transition-colors"
          >
            {status === 'sending' ? 'Sending…' : 'Send my key'}
          </button>
        </form>
      )}
    </div>
  )
}
```

- [ ] **Step 5: Create terms page**

`src/app/terms/page.tsx`:
```tsx
import type { Metadata } from 'next'

export const metadata: Metadata = { title: 'Terms of Service — Sidetrack' }

export default function TermsPage() {
  return (
    <div className="mx-auto max-w-2xl px-6 py-16 prose prose-gray">
      <h1>Terms of Service</h1>
      <p className="text-gray-500 text-sm">Last updated: May 15, 2026</p>

      <h2>License Grant</h2>
      <p>
        Upon purchase, you are granted a non-exclusive, non-transferable license to install and use
        Sidetrack on macOS devices that you own or control. This license is for personal or
        commercial use by a single user.
      </p>

      <h2>Restrictions</h2>
      <p>You may not:</p>
      <ul>
        <li>Redistribute, sell, or sublicense the software</li>
        <li>Reverse-engineer or decompile the application</li>
        <li>Remove or alter any proprietary notices</li>
      </ul>

      <h2>Refunds</h2>
      <p>
        We offer refunds within 30 days of purchase if the software does not work as described.
        Contact us at the support page with your order details.
      </p>

      <h2>No Warranty</h2>
      <p>
        Sidetrack is provided "as is" without warranty of any kind, express or implied. We do not
        warrant that the software will be error-free or uninterrupted.
      </p>

      <h2>Limitation of Liability</h2>
      <p>
        In no event shall the developer be liable for any indirect, incidental, special, or
        consequential damages arising from your use of the software.
      </p>

      <h2>Governing Law</h2>
      <p>
        These terms are governed by the laws of the United States. Any disputes shall be resolved
        in the courts of competent jurisdiction.
      </p>

      <h2>Contact</h2>
      <p>
        Questions about these terms? <a href="/contact">Contact us</a>.
      </p>
    </div>
  )
}
```

- [ ] **Step 6: Create privacy page**

`src/app/privacy/page.tsx`:
```tsx
import type { Metadata } from 'next'

export const metadata: Metadata = { title: 'Privacy Policy — Sidetrack' }

export default function PrivacyPage() {
  return (
    <div className="mx-auto max-w-2xl px-6 py-16 prose prose-gray">
      <h1>Privacy Policy</h1>
      <p className="text-gray-500 text-sm">Last updated: May 15, 2026</p>

      <h2>The App</h2>
      <p>
        Sidetrack does not collect, transmit, or store any personally identifiable information.
        No account is required to use the app.
      </p>
      <p>
        Sidetrack uses <a href="https://telemetrydeck.com" target="_blank" rel="noopener">TelemetryDeck</a> for
        privacy-preserving anonymous usage analytics. TelemetryDeck does not store IP addresses or
        personal identifiers. User identifiers are double-hashed with a rotating daily salt before
        being recorded. See{' '}
        <a href="https://telemetrydeck.com/privacy" target="_blank" rel="noopener">TelemetryDeck's privacy policy</a>.
      </p>

      <h2>Purchases</h2>
      <p>
        Payments are processed by <a href="https://paddle.com" target="_blank" rel="noopener">Paddle</a>,
        our merchant of record. Paddle collects and processes your payment information and email
        address. We receive your email address to deliver your license key. See{' '}
        <a href="https://paddle.com/privacy-buyers/" target="_blank" rel="noopener">Paddle's buyer privacy policy</a>.
      </p>

      <h2>This Website</h2>
      <p>
        This website does not use tracking cookies or third-party analytics. The contact form
        collects your name and email address solely to respond to your inquiry. This information
        is not stored beyond email delivery.
      </p>

      <h2>Contact</h2>
      <p>
        Privacy questions? <a href="/contact">Contact us</a>.
      </p>
    </div>
  )
}
```

- [ ] **Step 7: Verify all pages in browser**

```bash
npm run dev
```
Visit each route and confirm it renders without errors:
- `http://localhost:3000/support`
- `http://localhost:3000/contact`
- `http://localhost:3000/license-recovery`
- `http://localhost:3000/terms`
- `http://localhost:3000/privacy`

Stop with Ctrl+C.

- [ ] **Step 8: Commit**

```bash
git add src/components/ContactForm.tsx \
        src/app/support/ src/app/contact/ src/app/license-recovery/ \
        src/app/terms/ src/app/privacy/
git commit -m "feat: add support, contact, license-recovery, terms, and privacy pages"
```

---

### Task 9: Deploy to Vercel

- [ ] **Step 1: Connect repo to Vercel**

1. Go to [vercel.com](https://vercel.com) → New Project → Import Git Repository
2. Select the `sidetrack` monorepo
3. Set **Root Directory** to `sidetrack-web`
4. Vercel auto-detects Next.js — accept the defaults

- [ ] **Step 2: Add environment variables in Vercel**

In Vercel dashboard → project → Settings → Environment Variables, add all variables from `.env.local`:
- `NEXT_PUBLIC_PADDLE_VENDOR_ID`
- `NEXT_PUBLIC_PADDLE_PRICE_ID`
- `PADDLE_API_KEY`
- `RESEND_API_KEY`
- `CONTACT_EMAIL`

- [ ] **Step 3: Deploy**

Trigger a deployment (Vercel deploys automatically on push, or click "Redeploy" in the dashboard).

- [ ] **Step 4: Verify the deployed site**

Visit the Vercel preview URL and confirm:
- All pages load
- Nav and Footer appear on every page
- Contact form submits (check developer inbox for the test email)
- `/appcast.xml` returns the XML file
- `/download` shows the latest release DMG link

- [ ] **Step 5: Verify TypeScript and lint pass**

```bash
npm run build
```
Expected: no TypeScript errors, build succeeds.

- [ ] **Step 6: Commit any fixes from build**

```bash
git add -A
git commit -m "fix: resolve any TypeScript or build errors from Vercel deployment"
```
(Only needed if there were issues — skip if build was clean.)
