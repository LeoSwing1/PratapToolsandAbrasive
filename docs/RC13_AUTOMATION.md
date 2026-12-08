# RC13: execution and verification improvements

- Migration 034 supports multiple inspected partial-quantity returns for the same invoice line. Each processed prepaid refund must equal the historical discounted unit price multiplied by the returned quantity. Cumulative GST and CGST/SGST/IGST allocations cannot exceed the original invoice; integer-paise rounding reconciles when all units are refunded. The existing explicit tax approval and statutory timing gate remain. Partial-value refunds, COD credit notes, B2B/GSTIN recipient cases, and fee adjustments still need separate accounting review. Draft creation is automatic; issuance is approved.
- Migration 035 adds an audited correction operation for unresolved aggregate settlement batches. It shares the same advisory lock as matching and verifies the exact sum, direction, evidence, date, unique unused entries and consistent settlement type. Old allocations are preserved in the audit detail. Matched batches cannot be rewritten. No bank feeds or provider evidence are fabricated.
- Migration 036 adds a reusable exact-SKU packing profile from an already measured confirmed order. Save the physical package on the order detail page, then approve its reuse with courier IDs and the quote cap. Future identical baskets can be automatically approved; arbitrary unmeasured baskets still require packing measurement. The original shipment is not changed.
- Setup now runs actual invoice/credit-note PDF generation and parse checks before Next.js compilation. Documents with unsupported glyphs fail rather than corrupt names. The built-in Helvetica font does not support Indic scripts; proper multilingual font rendering remains a release limitation. This test does not confirm physical print delivery.
- Legacy schema adoption markers now cover all 36 migrations. Only use adoption after independently confirming the exact applied historical migration sequence and backing up the database.

## Terminal

Extract the project into the existing root, retain `.env.local`, and run `npm install && npm run setup`. Stop existing application and worker first. The setup applies only missing migrations. It performs source/behavior tests, PDF generation verification, Next.js type generation, typechecking and production build before startup.

Optional standalone PDF check: `npm run verify:pdf` (requires npm dependencies). No external operations are performed.

Optional database lifecycle tests on a **separate disposable staging Supabase project** with current schema, an authorized staging admin and all staging workers stopped: configure `PT_STAGING_SUPABASE_URL` and `PT_STAGING_DATABASE_URL` privately, then run `npm run verify:staging -- --confirm-disposable-staging`. The script rejects the configured live project and runs the rollback-only SQL suite. It never submits provider requests. Do not run against valuable data.

## Verification in authoring environment

152 Node tests passed (mixed behavioral fixture and source assertions). npm ping failed DNS resolution; offline install failed because @supabase/ssr is not cached. PDF execution failed because pdf-lib is unavailable. PostgreSQL executable and live credentials were unavailable. Full Next.js typecheck/build, database tests, actual PDF generation, provider calls and printer output are NOT verified here. The archive contains no credentials or seeded sample business data.
