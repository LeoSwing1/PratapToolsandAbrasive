# Master 37 — release notes

Cumulative on Master 36. No migration was added: the schema is the 64 migrations of Master 36,
re-verified from empty in this release (103 tables, 231 functions, zero errors).

## Payment provider: Razorpay removed, Cashfree is the only path

Razorpay is gone from the codebase, not merely switched off.

Removed: `src/lib/razorpay.ts`, `src/app/api/payments/verify/`, `src/app/api/payments/webhook/`,
and the Razorpay branch of the checkout page.

Rewired onto Cashfree:

- **Refunds** (`processRefund`, `recoverRefund`). A Cashfree refund is raised against the ORDER and
  the merchant supplies `refund_id`. We send the refund job's own uuid, so a retry after a timeout
  returns the original refund instead of sending the money twice. Before any refund is raised the
  capture is verified through `evidence()`, which throws unless the order is PAID with exactly one
  successful payment for the exact amount.
- **Payment reconciliation** (`syncPayment`). Cashfree carries no `amount_refunded` on a payment,
  so the refunded figure is summed from the order's own refund list. A missing refund list is
  treated as unknown and refused — never as zero. Fee and tax are recorded as null, because
  Cashfree does not return them on these endpoints and an invented fee would corrupt the ledger.
- **Order recovery** (`operation(id,'reconcile')`). Captures only when exactly one successful
  payment for the exact amount exists.

New: `src/lib/cashfree-reconciliation-core.ts`, pure and unit-tested (14 tests), plus
`payments()`, `refunds()` and `refundStatus()` on the Cashfree adapter.

Hardened along the way: `cashfree-checkout.ts` now refuses to run under `PT_PRIVATE_PREVIEW`,
a guard the removed Razorpay adapter had and this one did not.

Tests now assert the stronger fact: Razorpay credentials, the provider name `razorpay`, and the
sandbox combination all leave prepaid checkout **unavailable**.

## WhatsApp Cloud API removed; the plain support link stays

The Meta Cloud API send path is gone: `src/lib/whatsapp-core.ts`, the owner and customer message
workers, their two automation lanes, the readiness gates and the customer consent page.

Kept: the `wa.me` support link on `/enquire` and on the account page. That is a link the customer
clicks, not an integration.

The `owner_whatsapp_jobs` and `customer_whatsapp_jobs` tables and migrations 026/028/029/033 are
**untouched**. They hold real consent records and message history on a live database, and the
instruction to preserve the existing database and apply only forward-compatible migrations stands.

## Storefront performance

Measured against the fixture server, warm:

| Page | Before | After |
|---|---|---|
| Home | 15 Supabase queries | 5.3 per load, 84–150 ms |
| /shop | 11 queries | 1 query, 182 ms |
| /cart | — | 1 query, 60 ms |

The split is deliberate and is the part that matters commercially:

- **Shared between requests** (`src/lib/cached.ts`, 60 s, tag-invalidated on the owner's save):
  storefront content, brands and categories, marketplace settings and review aggregates, and the
  169 reference models. None of these carries a price or a stock figure.
- **Deduplicated within one render only**: the product catalogue. It carries live `stock` and
  `price_paise`. A stale price shown to a customer is a price they could check out against, so
  this is never served from a cross-request cache.
- **Left live**: campaign banners and offers, which are filtered against the current time on each
  request.

Admin saves call `revalidateTag(tag,{expire:0})`, so an owner sees their own edit immediately
rather than waiting out the window.

## Admin consolidated to twelve sections

The sidebar listed 54 links on every admin page. It now lists twelve sections — Orders, Products,
Purchases, Stock, Billing, Dispatch, Returns, Finance, Customers, Staff, Marketing, Settings — and
the screens of the section you are in appear as a tab row beside the content.

**No page was deleted and no route changed.** The mapping is data in
`src/lib/admin-sections-core.ts` with 9 tests, one of which asserts that every route the sidebar
offers is a real page on disk, and another that no page is reachable from two sections.

## Storefront polish

Product cards without a supplied photograph showed one generic grey cube and the text "Product
image unavailable", beside model-catalogue cards that showed a drawn category icon and looked
finished. The card placeholder now uses the same treatment: the product's own category icon from
the 17-icon drawn set, its SKU, and "Photograph pending". No image is implied or substituted.

Fixed with it: on wide cards the "Top Pick" / "NEW" badge overlapped the SKU. The SKU now sits in
its own row, right-aligned and truncating, so a badge cannot cover it.

## Verification

- 492 tests pass (`npm test`), `tsc --noEmit` clean, `next build` succeeds (40/40 static pages).
- 63 page × breakpoint combinations screenshotted in a real browser at 320 / 360 / 375 / 390 /
  414 / 768 / 1024 / 1440 / 1920: **zero pages with horizontal overflow**.
- All 64 migrations applied to an empty PostgreSQL 16 database shaped like Supabase: 103 tables,
  231 functions, exit 0. `VERIFY_INSTALL.sql` confirms anonymous has no read on `admins`,
  `invoices`, `finance_entries` and the other 15 protected tables.

## Still outstanding

- **Product photographs: 0 of 169.** The manufacturer hosts are blocked from this environment.
  `scripts/fetch-approved-photographs.mjs` downloads them on your machine once the distributor
  supplies the approval and a direct image URL per model. Nothing is guessed or substituted.
- **Production payments remain disabled** pending PNB account verification and Cashfree merchant
  approval. Preflight reports `Commercial prepaid: Blocked cashfree`.
- **The Cashfree sandbox lab page was kept**, against the earlier approval to remove it — see the
  note in the handover. It is now one tab inside Settings rather than a top-level link, so the
  sidebar-length problem it was meant to solve is already solved, and it is currently the only way
  to put a test payment through Cashfree before production is switched on.
- GST CSV dates still format in UTC rather than IST; the register page and the CSV export still
  read different row sets; Brevo attachments still use the older PDF renderer.
- Warranty months are captured per purchase line but not yet printed on the in-box invoice copy.
- The request deadline still clears when response headers arrive, so a stalled response body after
  headers is not yet covered.
