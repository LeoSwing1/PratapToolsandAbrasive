# Master 31 — upgrade notes

Cumulative continuation of Master 30. Extract at the existing project root (no nested folder).
`.env.local`, the Supabase CA certificate, Git branch, provider credentials, database and all
58 migrations are untouched. **No new migration is required**; migration 058 remains current.
No dependency or dependency range changed, and no lockfile is shipped.

## Windows CMD — upgrade an existing installation

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
rem stop the running dev server first (Ctrl+C in its window)
npm run clean:obsolete
npm run typecheck
npm test
npm run build
npm run dev
```

For a production run instead of the last line:

```cmd
npm run typecheck && npm run build && npm run local:start -- --production
```

Nothing in this release needs `npm install`. If `npm test` reports a missing module, run
`npm install` once and repeat.

## What changed

### Navigation
- Hover-triggered mega menus for All Categories, every top category, More, and Brands, in one
  shared panel. Click, ←/→, Enter/↓ and Escape all work; hover only applies on
  `(hover:hover) and (pointer:fine)`, so touch devices get click.
- Panels are sized by their content. The catalogue has few sub-categories, and the previous
  column-per-category grid rendered empty columns; panels now show category tiles with artwork
  and counts, sub-categories where they exist, and real products from the category.
- Brand and category lists wrap into auto-fill grids. The old single-row brand list overflowed
  the panel and cut off the last brand.
- Small screens get an expandable sheet with one scroll region, a 2-column brand grid, and
  full-screen layout below 560px.
- Counts, prices, images and brand logos come from the published catalogue. A zero count renders
  nothing rather than a fabricated number.

### Storefront motion
- A cinematic welcome screen replaces the former corner logo badge: navy gradient, logo reveal,
  expanding rings, electric-blue power lines, progress bar and Skip. It plays **once per browser
  session**, is dismissed by click, Skip or Escape, and is skipped entirely under
  `prefers-reduced-motion` or when the owner turns the splash off in `/admin/marketplace`.
- Branded route-level loading skeletons for `/shop`, brand and category landings, `/product/[id]`,
  `/combos`, `/track`, `/checkout`, `/compare` and `/reference-catalogue`.
- A navigation progress bar in the brand gradient. Decorative, `pointer-events:none`, and hidden
  under reduced motion.
- An electric-blue edge on the mega panel, a slow sheen across the hero CTA, a red glow on cart
  buttons at card hover, and smooth product image zoom in the gallery. All reduced-motion safe.

### Fixes
- **`/combos` crashed** with React error #441 when the catalogue could not be read. It now reports
  "temporarily unavailable" instead of "no published combinations yet" — those mean different
  things to a customer.
- **Offers filter did nothing.** It was read once in a mount-time effect and the `<Shop>` key did
  not include it, so moving from `/shop` to `/shop?offers=1` reused the mounted component. It is
  now a server-driven prop inside the key.
- **Database outages were shown as empty data.** `taxonomy()` swallowed failures and returned an
  empty taxonomy, so with the database down `/shop/brand/<slug>` returned **404 for a brand that
  exists**, and the menus said "being approved". Taxonomy now reports `unavailable`, landing pages
  no longer 404 during an outage, and the menus say "temporarily unavailable".
- **Site-wide typography.** `src/app/style.css`, a generic starter sheet imported first in the
  layout, set Arial and a beige page surface, so `/track`, `/checkout`, `/combos` and `/account/*`
  did not match the approved storefront. The brand font and neutral surface now apply everywhere.
  The starter sheet is left in place because its `.button`, `.bar` and `.grid` classes are still
  used by nine components.
- **Tests shelled out to `find`**, which does not exist on Windows. Replaced with a `node:fs`
  walk, plus a test that fails if any suite shells out to a POSIX utility again.

### Photograph intake
Enhanced in place — same endpoint, same one-image-per-model rule, same refusal to publish
automatically:
- folder drag-and-drop with sub-folder traversal,
- a thumbnail per file, with object URLs released on change,
- a per-file source override alongside the batch usage permission,
- a live missing-photograph queue counted from the catalogue, with a per-brand breakdown and the
  exact filename each model expects.

**Matching is by exact SKU only.** Matching on a bare model number was implemented and then
withdrawn: `tests/bulk-reference-images.test.mjs` pins "never approximate model", and it is right,
because variants share model numbers. An unmatched file now shows a rename suggestion
("Rename to PT-BOSCH-BH426 if this is the Bosch BH 426") that an operator must act on. It never
selects a model.

## Acceptance checks

1. Hover a category in the nav — the panel opens, shows that category's real products, and closes
   when the pointer leaves. Press Escape — it closes and focus returns to the trigger.
2. Open the shop on a phone-width window — the All Categories sheet expands in place with no
   sideways scrolling.
3. Click **Offers** — the catalogue loads with the discount filter already applied.
4. Load the homepage in a fresh tab — the welcome screen plays once; reload — it does not replay.
5. Set the OS to reduce motion — no welcome screen, no progress bar, no travelling lines.
6. Open `/admin/reference-catalogue` and drop a folder of photographs — each file previews, with a
   matched model or a reason, and the missing queue shows the remaining count by brand.
