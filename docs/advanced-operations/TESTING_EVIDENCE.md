# Advanced operations testing evidence

Executed in isolated Linux development container (Node 22.16.0):
- `npm test`: 213 tests, 213 pass, zero fail/skip. Includes prior 204 tests and nine new behavioral/mocked/source checks. Tests use synthetic fixtures only; no live provider requests. New cases: integer paise and tax/MRP, courier strategy, station credentials, missing installed printer before claim, registered print route and acknowledgement, hourly inventory digest/recovery, exact Cashfree payment evidence, raw-body signature and sandbox GET contracts, private-schema/source authorization checks.
- All 187 TypeScript source files transpiled with zero syntax diagnostics. Standalone strict TypeScript check for five dependency-free helper modules (price-preview-core, print-device-core, inventory-hourly-core, cashfree-verification, fulfillment-core) passed using installed TypeScript and Node types. This is not full Next.js typechecking.
- `node --check` for print station core/start and Cashfree script passed.
- All 41 earlier migration files byte-identical to previous master; all 22 private catalogue files byte-identical. No live schema or data changed.
- Added rollback-only staging SQL authorization/schema test. Not executed: no PostgreSQL executable or authorized separate staging connection available. Positive registered print claims/reprints and hourly database concurrency remain unverified.
- Full dependencies unavailable: DNS lookup for registry failed; offline npm installation returned ENOTCACHED for @supabase/ssr. No full Next.js build, browser tests of new admin screens, PDF rendering or actual Windows printing performed this turn. Existing PDF and responsive tests from previous versions are not current proof. Live provider calls not performed.

Run local `npm run db:migrate`, `npm run typecheck`, `npm test`, `npm run verify:pdf`, `npm run build` and then `npm run local:start` as appropriate. See COMMISSIONING.md for hardware, live and separate disposable staging verification. No need to rerun full setup or install dependencies already present. See REQUIREMENT_AUDIT.md for all 25 requested sections and unresolved criteria.
