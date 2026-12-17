# Master 19 — reference catalogue and visual enhancement

Based on Master 18. Existing commerce, checkout, private handover, products, orders, migration 001–050 and authentication preserved. No live database operations performed.

## Scope and limitations
- 169 original client references across Bosch (45), Eastman (33), Makita (26), Endico (22), Eibenstock (22), Turtle (13), Stellar (8).
- New server-backed reference catalogue (enquiry only); all imports are private by default. Existing private catalogue remains authoritative for actual commercial approval. This release does NOT create sellable products, set prices, fabricate stock, or publish references automatically.
- Exact individual photographs have not been downloaded/verified. Existing original private PDF/photo material is retained, and image-sourcing-register.csv indexes all models and selected manufacturer source leads. Image search links are lookup aids, not verified product photographs or usage licenses. Do not publish price sheets or substitute similar models.
- Owner can approve references, bulk select filtered references, upload exact JPEG/PNG/WebP images (up to 4 MB), record source and rights confirmation, hide references, and preview the public enquiry catalogue. Image storage is private, served only when reference is visible or viewer is owner. Image metadata and visibility saved in Supabase, not browser storage. Old image replacement uses optimistic comparison. Photo upload and database write are separate operations; interrupted uploads may leave private orphan objects for manual review.
- Public catalogue receives catalogue signals via existing RouteLiveRefresh, with polling fallback. Admin receives operation signals. Pulsing model-discovery indicator is decorative, not a fake stock/sales/live-user event. Reduced motion supported. Existing homepage merchandising preserved.

## Local Windows CMD
Extract the full ZIP into the existing root, preserving .env.local and existing package-lock.json. Do not push ZIP or private-catalogue directory to public GitHub. Back up database and run in staging first.

```
cd /d C:\CURRENT-PROJECTS\pratap-ecom
npm run db:migrate
npm run typecheck
npm test
npm run build
npm run dev
```

Migration 051 adds only the reference table and private storage bucket. If the existing migration ledger reports checksum mismatch, stop; do not alter historical SQL. Existing lockfile is not shipped; npm install may be needed if the local package version/lock metadata is out of sync. No new runtime dependencies.

Open http://localhost:3000/admin/reference-catalogue as owner, click Import all client references from private handover, confirm the models with the client, select rows and publish. If private handover storage prefix is configured, the existing server-only handover loader uses that Supabase object instead of the local file. If not configured, import locally from the supplied private-catalogue folder; rows persist in the same target Supabase database. Ensure the target database is correct before importing. For approved photographs, use the owner upload UI. Public route /reference-catalogue displays reviewed references with enquiry links; /shop continues to display only approved sellable products. If no photograph is approved, a truthful text placeholder is displayed. No fake live claims.

## Verification
281 Node tests passed (including two new source-level checks). Seven changed TS/TSX files syntax-checked using transpileModule. Full typecheck/build, SQL execution, browser verification and live cross-device sync are NOT verified in this environment because runtime dependencies and live database access are absent. No new product images were fetched into this ZIP. All existing private source files retained. No production push performed.
