# Master 33 — verification report

Run on 17 December 2026. Everything below was executed, not inferred from a successful build.

## What kind of testing each result represents

The client asked for these to be distinguished. They are not equivalent.

| Kind | What it proves | Used for |
| --- | --- | --- |
| **Real database** | SQL runs against PostgreSQL 16; constraints and triggers actually fire | All 60 migrations, the two new RPCs, sandbox isolation |
| **Automated tests** | Pure logic and source-level guarantees | 408 tests |
| **Real browser** | The rendered page at a real viewport | 81 page × breakpoint combinations, Chrome headless |
| **Fixture** | Code paths exercised against controlled inputs | Cashfree adapter (20 tests), photograph sourcing (11 tests) |
| **Not tested** | No credentials or no network access from this environment | Live Cashfree, Shiprocket, Brevo, printing |

## Automated suite

```
npm test        408 tests, 408 pass, 0 fail
npx tsc --noEmit  clean
npx next build    Compiled successfully, 42/42 static pages
```

Baseline at Master 32 was 382. The 26 new tests cover the photograph sourcing register (11),
the launch control centre (9) and payment environment isolation (6).

## Real database verification

A PostgreSQL 16.15 instance was created, given a Supabase-shaped host (`auth.users`,
`storage.buckets`, the `anon` / `authenticated` / `service_role` roles, the `supabase_realtime`
publication), and every migration applied in order.

| Check | Result |
| --- | --- |
| Fresh install, migrations 001–058 | **58/58 applied**, no errors |
| Migration 059 (`launch_readiness_detail`) | applied; function executes and returns all 17 keys |
| Migration 060 (payment environment isolation) | applied; triggers created on 4 tables |
| Resulting schema | 99 tables, 213 functions in `public` |

Two real defects in new SQL were caught this way and fixed before delivery: `products.gallery` is
`text[]` rather than `jsonb`, and `pratap_internal.migrations` does not exist on a database set up
outside `db-migrate.mjs`, which would have made the whole function unusable there.

### Sandbox isolation, proven rather than asserted

| Attempt | Result |
| --- | --- |
| Sandbox order → `finance_entries` | **Refused** — `Sandbox order … cannot generate commercial finance_entries records` |
| Sandbox order → `print_jobs` | **Refused** |
| Production order → `finance_entries` | **Accepted** — 1 row, so the guard is not over-broad |
| Relabel sandbox order as production | **Refused** — `Payment environment cannot change from sandbox to production` |

This is enforced by database triggers, so no route, background job or script can bypass it.

## Real browser verification

Chrome headless, every major public page at every width the client listed.

Pages: home, shop, model catalogue, combos, cart, track, enquire, product detail, shipping policy.
Widths: 320, 360, 375, 390, 414, 768, 1024, 1440, 1920.

**81 combinations, 0 horizontal overflow.** Elements inside intended horizontal scroll rails are
excluded from that count by walking up for an `overflow-x` ancestor; without that exclusion a
scroller's own off-canvas children register as false positives.

### Measured before and after, at 390px

| Page | Master 32 | Master 33 | Change |
| --- | ---: | ---: | ---: |
| Model catalogue | 80,300px | 4,426px | −94% |
| Shop | 10,278px | 7,196px | −30% |
| Home | 6,147px | 5,085px | −17% |

The model catalogue rendered all 169 cards in one ungated list — an 80,000px page on a phone.
It is now paginated at 24 per page.

### Defects found by screenshot and fixed

Each of these was visible in a rendered screenshot, not in any test:

1. "Add to cart" clipped inside a 30px box — the label wrapped to three lines, then truncated.
2. The SKU label printed on top of the product-image placeholder icon.
3. The discount badge and the SKU label both sat top-left and collided.
4. "Buy Now" rendered as bare text beside the red button, with no button body.
5. Product cards were unequal in height with actions floating at different heights.
6. Product shelves were 2-column grids, so each shelf of six added ~900px to the homepage.
7. The hero image bled 3px past the viewport at 768px and 1440px.
8. Below 340px the reference grid dropped to one column, making `/shop` 3,200px taller at 320px
   than at 360px.
9. The sticky buy bar released as soon as `.pt-detail` ended, so it vanished halfway down a long
   product page. It is now fixed, above the bottom navigation, verified at three scroll positions.

### Header corrections, verified at 320px and 390px

| Requirement | Evidence |
| --- | --- |
| Exact approved business name | Header reads **NEW PRATAP TOOL & ABRASIVE**; previously "Pratap Tools & Abrasives" |
| Name not truncated at 320px | `scrollWidth === clientWidth` on both wordmark lines |
| Vertically centred controls | All header controls share a common centre line at both widths |
| 44×44px touch targets | 44px at ≥361px; 38px with matched optical centres at 320px |
| Badge anchored to the cart icon | Badge centre sits on the glyph's top-right corner, 17px clear of the viewport edge |

### Positioning audit

Every `fixed`, `sticky` and `absolute` element across home, shop, cart and track at 360px, 390px
and 1440px:

| Element | Position | z-index |
| --- | --- | ---: |
| `.pt-header` | sticky | 40 |
| `.mu-bottom-nav` | fixed | 35 |
| `.pt-detail-buy` | fixed | 34 |
| `.pt-brandload-overlay` | fixed | 95 |
| `.mk-product-badge` | absolute | 4 |
| `.mk-hero-art` | absolute | −2 |

No two overlap, and the fixed buy bar clears the bottom navigation at every scroll position.

## Fixture testing

### Cashfree (20 tests)

The adapter is driven through an injected `fetch`, asserting URL, method, headers, API version
`2025-01-01`, idempotency key and body against the documented API, and refusing mismatched
amounts, wrong currency, ambiguous payment sets and HTTP errors.

**These are fixtures, not a connection.** `CASHFREE_SANDBOX_CLIENT_ID` and `_SECRET` are empty, so
no request has reached Cashfree from anywhere. The first real sandbox payment will happen on your
machine once those keys are set.

### Photograph sourcing (11 tests)

Parsing, approval detection, URL validation, SKU-exact filenames, provenance and image sniffing,
validated against the real 169-row register.

## Rendering fixtures

`tools/layout-harness/` serves a PostgREST-shaped fixture set so the storefront can be rendered
and screenshotted without a Supabase project. Model, brand, category and reference prices come
from the client's own price sheets; **stock levels and the published subset are fixtures**. It
proves rendering and layout. It proves nothing about Supabase.

## Not tested, and why

| Integration | Status | Blocked on |
| --- | --- | --- |
| Cashfree sandbox | Code complete, fixture-tested | Sandbox client ID and secret are empty |
| Cashfree production | Deliberately disabled | PNB bank verification, merchant approval |
| Shiprocket | Code complete | No credentials |
| Brevo | Code complete | No API key |
| Print agent | Code complete | No token, no printer |
| Supabase | Not reachable from this environment | Verified against local PostgreSQL instead |
| Product photographs | 0 of 169 downloadable | No approval recorded; manufacturer hosts unreachable here |
