# Master 22 — Bulk reference photography

Based on Master 21. No schema changes. Migration 051 must already be applied.

- Added exact SKU filename matching for JPEG, PNG, WebP, max 4 MiB per file. Ambiguous SKU, duplicate filenames for one model, existing photos and invalid files are excluded.
- Owner reviews mappings and confirms model identity and shared usage permission. Use separate batches for different sources. The authenticated same-origin upload API checks image signatures, private bucket and existing image state. Uploads are sequential, and existing photos are never replaced by bulk mode. Individual replacement remains available.
- Progress is reported per file; stop finishes the current upload. Uncertain results must be checked after refresh before retrying. Uploaded photos persist in Supabase; selection and progress are transient UI state. No automatic publication or commercial activation.
- Reference management has photo and visibility filters.

## Local validation
Extract at project root. Preserve .env.local and existing dependencies. Run npm run typecheck, npm test, npm run build, npm run dev. Open /admin/reference-catalogue and expand Bulk upload verified product photographs. Name approved files with the exact proposed SKU (e.g. PT-BOSCH-BH426.jpg). Review mapping, enter source, confirm permissions, upload. Verify persistence after refresh and on another authorized device. Publish only reviewed reference listings. No migration required.

## Evidence and limitations
286 Node tests passed. Four changed TS/TSX files passed transpilation syntax inspection. No full dependency-backed typecheck, browser, production build, live database, or provider test performed in this environment. No product photographs downloaded or verified by this release. No selling price, stock, or tax values invented. No production operations performed. Existing Master 21 limitations remain.
