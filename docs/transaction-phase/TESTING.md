# Verification evidence — transaction phase

Executed in this environment:
- `npm test`: 237/237 passing, 9 new tests. See NODE_TEST_OUTPUT.txt. New tests exercise Cashfree mocked responses (no network), stable idempotency keys, fail-closed sandbox guards, mismatched evidence, pending/refund replay behavior, settlement response sanitization and unsafe ID rejection; retail quote GST/MRP/stock guards; FIFO SQL source assertions and privacy checks. Source assertions are not database execution.
- TypeScript syntax/transpile inspection: 199 files, zero syntax errors (not full application typecheck).
- Independent strict TypeScript check of cashfree-sandbox.ts, cashfree-verification.ts and retail-quote-core.ts using installed TypeScript and Node types: passed.
- `node --check` on new CLI and migration runner: passed.
- Dependency resolution attempt: `npm install --package-lock-only --ignore-scripts --fetch-retries=0 --fetch-timeout=5000` failed EAI_AGAIN for @supabase/ssr. No dependency-backed application typecheck/build or runtime test can be claimed.
- `tests/staging/fifo_lots.sql` authored for separate disposable staging, rollback only. Not executed: no PostgreSQL executable or authorized staging connection available. Tests actual receipt approval, FIFO reservation and idempotent checkout replay, historical cost evidence, exact unpaid release, repeated release rejection, unlinked adjustment, confidentiality. Run all staging scripts against migrated staging with workers stopped before production migration.
- Real Cashfree sandbox, provider live transactions, statutory POS completion, actual invoices/PDF regression in this release, Shiprocket, physical printer, protected deployment and browser end-to-end tests: NOT verified.

Local update (Windows CMD): extract master at existing root; preserve `.env.local`, SSL certificate, real data. Back up live DB. Verify migration 045 against a disposable staging copy first. Run `npm run db:migrate` on the intended project only after approval; then `npm run typecheck && npm test && npm run verify:pdf && npm run build`. Use `npm run local:start`. No full setup or repeated migrations. If previous migration 044 was not applied, the existing installer applies both missing migrations in sequence.
