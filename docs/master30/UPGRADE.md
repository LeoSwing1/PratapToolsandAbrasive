# Master 30 — guided admin validation and catalogue shelf

This is the cumulative Master 29 project with a targeted refinement. Extract the archive directly at the existing project root (no nested project folder). Back up local custom changes first. Existing .env.local, Git branch, provider credentials, database and migrations are not replaced. Dependencies and dependency ranges are unchanged. The archive does not contain a package lock, node_modules, build files or operational credentials. No new database migration is required: migration 058 remains the current database version.

Windows CMD:

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
npm run clean:obsolete
npm run typecheck
npm test
npm run build
npm run dev
```

Stop the existing dev process before extracting. The clean command now removes the retired Claude preview-only modules/route component and assets left by an overlay extraction, in addition to obsolete demo routes. It does not delete real catalogue references or approved design assets. Typechecking, regression tests and builds automatically run the cleanup first.

## What changed

- Required fields on admin forms with native browser constraint validation have an accessible modal instead of the normal browser validation tooltip. It explains the first invalid field, moves focus and scrolls the field into view after acknowledgement, and highlights it. Text inputs are selected for easy editing.
- Reference publication/hiding, reference import, catalogue review batches, commercial draft creation and bulk photo upload have targeted guided validation. Missing model selection focuses the select-all button or the first available model checkbox; if no rows exist, a brand filter is the fallback. Publishing without approval focuses the actual confirmation input.
- Expected server validation failures in catalogue publication, review and draft actions become structured guidance messages instead of runtime errors or discarded inputs. Authorization, exact model checks, owner consent and database approval are preserved. The new UI does not check approvals or apply changes automatically. Unrelated server actions keep their existing server validation behaviour.
- Homepage reference header uses a light high-contrast background instead of inheriting the dark global header. Its eight cards form a balanced four-column desktop shelf and two-column smaller-screen layout.
- No new image claims or commercial data were added. The 42/169 verified local candidate files still require exact model and usage approval, and 127 photographs are missing. Missing photographs remain honestly marked. Existing reference visibility stays synchronized with the configured Supabase database.

## Quick acceptance

1. Open /admin/reference-catalogue and click Publish with no selected models: acknowledgement dialog focuses and highlights selection.
2. Select reviewed models and click Publish with the confirmation unchecked: acknowledgement dialog focuses the unchecked approval box.
3. Confirm only after checking actual model identities and permission; successful publication follows the existing server path.
4. In catalogue handover or a required-field form, deliberately leave a required field blank. Confirm the dialog points to the relevant field and does not silently submit.
5. Never test using a real production payment or create invented products.
