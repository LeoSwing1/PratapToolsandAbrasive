# Master 28 — Storefront catalogue correction

Based on Master 27, with no schema change. The original public shop, category and brand routes only read active commercial products. The earlier reference preview was separate from the shopping main, and the default five categories did not have fallback artwork. This release integrates owner-published references in the shopping routes and adds five original, model-independent editorial category illustrations. No private/unapproved model records, fabricated prices, stock, or unverified photographs are published by this release.

## Windows CMD

Stop the local server. Extract the entire ZIP directly into `C:\CURRENT-PROJECTS\pratap-ecom`, keeping `.env.local`, `.git`, existing lockfile and installed dependencies.

```
cd /d C:\CURRENT-PROJECTS\pratap-ecom
npm run typecheck
npm test
npm run build
npm run dev
```

Master 28 does not add a migration. If the installed database remains at 054, migration 055 from Master 27 is still required for the commercial release and receiving modules; verify the target and backup before `npm run db:migrate`.

## Make actual catalogue models visible

1. Open `/admin/reference-catalogue`; if not yet imported, import the client references once.
2. Review identities and publication permission; use Select all matching only for a fully reviewed filtered group. Confirm permission and publish selected references. Their visibility is a database-backed owner decision, not a seed or device preference.
3. Review actual photos. The 42 previous photo candidates remain private and need explicit exact-model and permission confirmation. Upload verified images using the existing exact-SKU bulk uploader. No new exact-model photos were sourced in this release.
4. Check `/`, `/shop`, `/shop/category/drills`, `/shop/brand/makita` and search by model. Review-only records have distinct labels; they do not enter cart or claim stock.
5. For real purchase buttons, use `/admin/catalogue/handover/bulk`, stock receiving and `/admin/catalogue/release`. Actual prices, taxes, inventory, images and shipment profile must be approved; checkout still requires business configuration.

## Read-only live checks

```sql
SELECT 'Imported references' AS metric, COUNT(*) AS total FROM public.catalogue_references
UNION ALL SELECT 'Public references', COUNT(*) FROM public.catalogue_references WHERE visible
UNION ALL SELECT 'Public references with images', COUNT(*) FROM public.catalogue_references WHERE visible AND image_path IS NOT NULL
UNION ALL SELECT 'Commercial product records', COUNT(*) FROM public.products
UNION ALL SELECT 'Published commercial products', COUNT(*) FROM public.products WHERE active
UNION ALL SELECT 'Published products in stock', COUNT(*) FROM public.products WHERE active AND stock > 0;
```

## Verification
313/313 automated Node tests passed (four added). 275 TS/TSX sources parsed without syntax diagnostics. Full typecheck and build attempted, blocked by missing dependencies. Browser acceptance, live DB results and cross-device sync not verified here. The existing Realtime invalidation paths and owner publication guard remain in use. All 55 previous migration files are unchanged. Existing commercial integration and activation gates are retained; no external calls, credentials, production deployment, or database writes performed.
