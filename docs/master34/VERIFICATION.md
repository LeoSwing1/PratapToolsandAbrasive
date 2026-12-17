# Master 34 — verification report

Run on 17 December 2026. Executed, not inferred from a successful build.

## Kinds of testing, kept distinct

| Kind | What it proves | Used for |
| --- | --- | --- |
| **Real database** | SQL runs on PostgreSQL 16; triggers actually fire | 61 migrations, fresh install, sandbox isolation |
| **Automated tests** | Pure logic and source-level guarantees | 441 tests |
| **Rendered PDF** | A parsed PDF document, not a byte count | Branded GST invoice |
| **Real browser** | The rendered page at a real viewport | Branded loading screen |
| **Fixture** | Code paths against controlled inputs | Cashfree adapter, photograph sourcing |
| **Not tested** | No credentials, or hosts unreachable here | Live Cashfree, Shiprocket, Brevo, printing |

## Suite

```
npm test          441 tests, 441 pass, 0 fail      (Master 33 baseline: 408)
npx tsc --noEmit  clean
npx next build    Compiled successfully, 42/42 static pages
```

The 33 new tests cover the pre-order sandbox isolation (3), the request deadline (8), the GST
invoice document and rendered PDF (13), and the GST register (9).

## 1. Critical payment correction, proven on a real database

**The finding.** Migration 060 barred a sandbox order from invoices, shipments, finance entries
and print jobs — but only once the order existed. `prepaidAvailable()` returned true whenever
`checkoutMode()` resolved to `sandbox`, so prepaid checkout was offered to the public, and
`/api/checkout` called `place_order_v3` — creating the order and consuming FIFO stock — before
anything knew the payment was a sandbox run.

**The correction, in three independent layers.**

1. `customerCheckoutMode()` returns `production` or `disabled` only. A sandbox environment is an
   owner test and is never a reason to offer a customer prepaid checkout.
2. The route's refusal runs **before** `place_order_v3`. A test asserts the source order of those
   two statements, so the gate cannot drift below the placement.
3. Migration 061 refuses, in the database, to insert any order whose `payment_environment` is
   `sandbox`. No route, job or script can produce one.

**Exercised against PostgreSQL 16:**

| Attempt | Result |
| --- | --- |
| Create a sandbox order | **Refused** — before any allocation |
| Create a production order | **Accepted** |
| Create a COD order | **Accepted** |
| Sandbox order → finance entry | **Refused** |
| Sandbox order → print job | **Refused** |
| Production order → finance entry | **Accepted** — the guard is not over-broad |
| Relabel a sandbox order as production | **Refused** |

Defence in depth now also covers `inventory_lot_movements` and `owner_alerts`: 7 guards in total.
All of this was re-verified on a **fresh install** built from `FRESH_INSTALL.sql`.

## 2. An unreachable database no longer hangs the page

Reported from the running site: the branded loader sat on "Loading store…" indefinitely.

The Supabase client had no request deadline, so a server-side read never settled, Next kept
streaming `loading.tsx`, and the storefront's honest "temporarily unavailable" state — which
already existed — was never reached, because nothing ever failed.

Every Supabase request is now bounded (`SUPABASE_TIMEOUT_MS`, default 8s, service-role and
session clients both). A nonsense value cannot disable the deadline. A caller's own abort is
respected and never mislabelled as a timeout.

## 3. The loading screen covers the viewport

It was rendering as a short panel above an empty skeleton box. Route-level loading states now use
the full-viewport treatment, with the covering styles inlined as well as in CSS, because a
streamed loading state can paint before the stylesheet applies in development.

Measured in Chrome: **4 of 4 cold loads full-viewport** at 1280×720, and full-viewport at 390×844,
clearing once content arrives.

## 4. GST invoices, both sides

The previous invoice was a flat list of text lines at 11pt. It is now a branded A4 document:

- Navy header with the approved logo, registered business name, address, contact and GSTIN
- Invoice number, date, financial year, order reference, place of supply
- Billed-to and shipped-to blocks, with the customer GSTIN for a registered buyer
- A line table: description, SKU, HSN/SAC, quantity, rate, discount, taxable value, GST %, and
  CGST/SGST or IGST per line
- Totals, amount in words in Indian numbering, payment method, status and reference
- The thank-you message, and a signatory block that cannot overlap it

Verified by **parsing the rendered PDF**: A4 portrait, correct document title, one page for a
normal order and more than one for a sixty-line order. A missing logo degrades to a logo-less
invoice rather than failing.

No figure is recomputed. Every amount comes from the invoice's immutable snapshot, using the same
place-of-supply rule as the text invoice; a test pins the two against each other so they cannot
diverge.

**Owner and customer download the same document** — `/api/admin/invoice/[id]` and
`/api/customer/invoice/[id]`. The customer route still proves order access first; the owner route
still offers the narrow-paper reprint from the original immutable lines.

New: **Admin → GST bills** (`/admin/billing/gst-bills`), a register of every issued invoice with
its CGST/SGST/IGST split, filterable by return period and financial year, with a CSV export for
filing. An invoice whose snapshot cannot be read is listed as unreadable rather than silently
dropped. Export cells beginning `=`, `+`, `-` or `@` are prefixed so a crafted name cannot execute
when the file is opened in a spreadsheet.

## Not tested, and why

| Integration | Status | Blocked on |
| --- | --- | --- |
| Cashfree sandbox | Fixture-tested | Sandbox client id and secret are empty |
| Cashfree production | Deliberately disabled | PNB verification, merchant approval |
| Shiprocket | Code complete | No credentials |
| Brevo | Code complete | No API key |
| Print agent | Code complete | No token, no printer |
| Product photographs | 0 of 169 downloadable | No approval recorded in the register |

## Carried forward, not re-done

Master 33's mobile overhaul, header rebuild, breakpoint sweep (81 page × breakpoint combinations,
zero overflow) and launch control centre are unchanged and still covered by their tests.
