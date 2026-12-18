# Master 36 | Verification

## Changes

The homepage shares a single request for branding between its footer and main content. Product lists, campaigns, rankings, settings, reviews and navigation start independent reads together. The active product list supplies brand visibility and approved reference targets in the same render. There is no new shared cache for prices or stock.

The home animation runs for 680 ms and starts as soon as branding and motion preferences are ready. It no longer waits for a session flag or a separate full-screen logo. The CSS ends independently of client hydration. The owner settings, reduced motion, Escape and Skip remain available. Other navigation uses a compact logo on pending routes. A slow database can still leave content placeholders visible. The animation duration does not guarantee a specific network response time.

Header controls share SVG artwork and positioning. The cart hides a zero badge and caps large counts at 99+. On very narrow authenticated layouts the wishlist takes the header tracking slot while tracking remains in the utility bar and bottom navigation. The mobile banner grows with its text, and carousel controls occupy a separate row. The limited-time badge now requires a timed coupon campaign. Cards align prices and actions, use consistent scroll tracks, and show a shorter enquiry label on phones. Purchase, commissioning, payment, tax, shipping and billing rules remain those of Master 35.

## Local results

- Node 24.24.0, Next.js 16.5.3, Chromium 158.0.8127.0. 466 of 466 Node tests passed, including updated expectations for the new loading behaviour. This suite includes source checks and fixture tests.
- TypeScript passed. Next production build generated 42 of 42 static pages. PDF checks passed for A4, pagination and alternate formats.
- Migration manifest current at 63. All migration files and FRESH_INSTALL.sql compared byte for byte with the uploaded ZIP. No SQL was applied.
- Browser layout checks passed in 35 combinations. The reference homepage covered 15 widths from 320 to 1366 px, the populated homepage covered 12, Shop covered four, and a long campaign with nine carousel positions covered four. See layout-results.txt. At 400 × 608 the upper banner label cleared the header by 22 px and the model cards were about 275 px high.
- Cold visit, reload and Shop → Home displayed the reveal. Shop showed the smaller logo. The full welcome was suppressed both when disabled by the owner and under reduced motion. Menu, search and cart dialogs opened and closed at 320, 400 and 768 px. The repeatable home36.py browser check also passed 13 viewport widths.
- Screens in this directory come from local browser rendering. The model names came from the supplied catalogue. Visibility, pricing, stock, campaigns and any other test responses are isolated fixtures. No test orders were placed and no fixture data was written to a business database.

## Speed comparison

For each production build, the same local test server served a reference-only catalogue with an artificial delay of 125 ms per data request. One warm-up was excluded, then five new 400 × 608 Chromium contexts were measured. Times below are medians from navigation, using animation frames to check the hero and the visibility of each loader.

| Measurement | Master 35 | Master 36 |
| --- | ---: | ---: |
| Hero present in the rendered layout | 675 ms | 404 ms |
| Hero visible after the welcome cleared | 3192 ms | 1121 ms |

The second measure counts the time until both the welcome and any loading logo have cleared. It is a local experience measurement, distinct from Core Web Vitals. See timing-results.txt. Live performance on Vercel and Supabase will vary.

## Boundaries

No live deployment, Supabase migration, external service verification or production activation occurred. No images, approvals, prices, GST details or stock were added to the business catalogue. The prior business commissioning requirements still apply.

## Repeat the local browser check

Use an isolated local test copy with the existing layout harness described in tools/layout-harness/README.md. Set HARNESS_BASE to the local Next URL. Install Python Playwright and its Chromium browser for this optional test, or set CHROME_PATH to a compatible executable. Run `python tools\layout-harness\home36.py`. This check expects the home reveal to be enabled and a populated, configured test site. Never deploy the fixture server.
