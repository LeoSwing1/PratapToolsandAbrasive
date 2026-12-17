# Master 20 — Catalogue workspace

Cumulative Master 19 upgrade. Both `/admin/catalogue/handover` and `/admin/reference-catalogue` now share a bounded scroll workspace, matching-row selection and clear controls, live selection count, sticky column headings, and accessible keyboard scrolling. Selection excludes disabled linked candidates and does not select image permission or review confirmation checkboxes. The reference image upload form is collapsed by default. Existing server actions and approval checks are retained.

No migrations added; keep 051 and existing .env.local. No changes to existing product records, images, prices or private catalogue data. Import references if the reference table is empty. A selected candidate still requires explicit confirmation before publication or review. Selection is transient, not persisted business data.

## Verification
282 Node tests passed (including a source-level test of both selection workspaces). TSX parser reported zero syntax errors in the three changed TSX files. Full Next build, browser interaction, responsive visual inspection and live Supabase writes not run in this environment. Run npm run typecheck, npm test, npm run build locally. Then verify select all, clear, individual selection, filters, sticky header, inner scrolling and actual server-side save in both panels. Existing image sourcing limitations remain.
