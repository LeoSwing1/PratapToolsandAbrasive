# Layout harness

A local PostgREST-shaped fixture server, so the storefront can be rendered and screenshotted
without a Supabase project.

```
node tools/layout-harness/server.mjs
```

Then point a scratch shell at it:

```
set NEXT_PUBLIC_SUPABASE_URL=http://127.0.0.1:54321
set NEXT_PUBLIC_SUPABASE_ANON_KEY=harness-anon-key
set SUPABASE_SERVICE_ROLE_KEY=harness-service-key
npx next dev
```

## What it is, and what it is not

Model names, brands, categories and reference prices come from
`private-catalogue/catalogue.json`, which is the client's own price sheet data.

**Stock levels and the published subset are fixtures.** Nothing this server returns is business
data, and nothing it does proves that Supabase, Cashfree, Shiprocket, Brevo or printing work. It
proves that pages render and that layout holds at a given viewport. Never point a deployed
environment at it.

## Screenshots

```
python3 tools/layout-harness/shots.py <output-dir>
```

Captures every major public page at 320, 360, 375, 390, 414, 768 and 1440 px, reports horizontal
overflow per page, and writes `report.json`. Set `WIDTHS` or `PAGES` to narrow the sweep.
