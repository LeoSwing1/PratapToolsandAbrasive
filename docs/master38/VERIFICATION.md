# Master 38 · Verification and launch checks

Base archive supplied as Pratap-Tools-Master-37(1).zip. Migration 065 is additive. Existing migration files 001–064 are preserved. No live migration, credential changes, provider calls or deployment were performed in this release.

| Check | Observed result |
|---|---|
| Automated tests | 505 passed, 0 failed, 0 skipped |
| TypeScript and Next.js | Typecheck and production build passed locally |
| Migration manifest | Version 65 passed sync check |
| PostgreSQL 16 | All 65 migrations in sequence and a second empty database using FRESH_INSTALL.sql each produced 103 public tables |
| Workflow | Both installations passed workflow-test.sql, which rolls back fixture records |
| PDF | Generation, parsing, A4 dimensions, pagination, unsupported characters and alternate manual formats passed |
| Chromium | 35 storefront viewport checks with no measured layout errors. Admin widths 320, 400, 768 and 1260 had no document overflow. Select all selected 169 models |
| Photo audit | 108 of 169 private candidates passed file integrity checks, including 66 additions. 61 missing. No new approvals granted |

Database tests used local PostgreSQL with emulated Supabase roles, auth and storage objects. The transaction exercises receipt, missing category and photo blocks, publication, protection against stale imports, mixed FIFO warranty snapshots and invoice delivery records. Never run the test on the live database.

Screenshots in screens/ show local Chromium with simulated database responses and a simulated admin session. They demonstrate layout and controls only. Home uses one short reveal, with reduced motion and owner opt-out. The Drills dropdown can show matching public model references while commercial inventory is empty. These references carry no promise of price or availability.

The GST register and download use the same paged data path with Indian local dates. Invoice rendering for A4 includes warranty terms when all allocated units can be traced. Earlier issued snapshots are preserved. Email acceptance is separate from a download and does not establish inbox delivery.

Cashfree refund checks include partial amounts, pending refunds, provider identity and retry keys. The old standalone lab page is retired. Local development testing is under owner Integrations, subject to sandbox guards. Automated provider checks use simulated responses. Before retrying a refund already started under an earlier release, reconcile the original provider record and job ID.

## Before opening checkout

- Confirm real commercial data, approved photography, stock, seller contact, GST details and billing settings with the owner. Test a full guest order and cross-device stock updates on staging.
- Verify the PNB and Cashfree merchant status independently. Confirm sandbox payment, signed webhook replay, refund and reconciliation without commercial effects. Leave production disabled until verified.
- Verify Shiprocket serviceability, COD, labels, pickup, tracking, returns and remittances with the merchant account. Confirm packer access, scheduler execution, Brevo delivery and physical 4×6 printing. These services were not exercised live here.
- Check website performance on the deployed host. Local fixture timing cannot predict provider latency or real-device speed.
