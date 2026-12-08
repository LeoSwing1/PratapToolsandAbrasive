# RC11 — Automation execution and recovery

## Upgrade
Stop the old application and worker. Extract into the project root (or a clean directory and privately copy `.env.local`). Run `npm install && npm run setup`. The existing migration ledger applies migration 028; migrations 001–027 remain unchanged. Do not use the fresh installer against an existing database.

## Changes to execution
- Eighteen rotating lanes: payment recovery, billing, confirmation email, owner email, approved fulfillment, dispatch, courier selection, tracking, tracking email, invoice email, refunds, reverse booking, reverse tracking, payment ledger, bank matching, cart recovery, owner WhatsApp and owner daily reports. Each run starts at a different lane; inactive lanes return explicit outcomes. New tasks are deferred when the 15-second admission budget is exhausted; this is not a hard timeout for in-flight requests. Use the existing authenticated scheduler, not an additional worker.
- Shipping result completion is transactional: verified provider references, print queue creation and job completion are written together. Unknown provider outcomes remain in review. No blind duplicate calls.
- Local repair reconciles existing provider evidence against stale local job states. Missing legacy print jobs are restored as non-auto-eligible to avoid a physical reprint without inspection. Recovered print jobs can be reviewed and released through the existing authorized print workflow. Recovery runs even if a provider is disabled. Expired payment recovery is throttled per order; no automatic release of potentially paid stock.
- Dispatch selection filters invalid or terminal orders before choosing the next job. Explicit invoice email rate limits are retried at most three times. Customer email acceptance IDs are retained in `jobs.provider_id`.
- Run history distinguishes completed/accepted from idle, disabled, deferred, retry/pending, review and failed. Acceptance is not delivery confirmation. A successful cycle does not imply all business jobs are complete.

## Owner daily report
Set `OWNER_DAILY_REPORT_ENABLED=true` in the existing `.env.local` only after verifying Pratap's approved recipient, Brevo sender and existing owner notification configuration. The worker claims at most one report per IST calendar date starting at 09:00. If the station is offline, it runs on the next eligible cycle that day; no historical report flood. Report includes the previous day's currently confirmed order value, current pending payments, awaiting packing, low-stock SKUs and operational review counts. Confirmed order value is not collected revenue or net profit. Reports contain no customer contact details. Acceptance and exceptions appear under `/admin/owner`. Ambiguous sends are never replayed automatically.

## Verification
`npm test`: 137 tests passed, including eight new tests (behavioral and source checks). 131 TypeScript/TSX files syntax-transpiled without errors. Full npm install was attempted offline and failed because `@supabase/ssr` is not cached. No full typecheck, production build, live database execution or provider transaction is claimed. `tests/staging/automation_reliability.sql` is a rollback-only integration test for an isolated staging database; stop the worker before executing it. It has not been executed here. No actual emails, shipments or printing were triggered in this environment.

## Remaining limitations
Provider credentials, verified sender, scheduled production execution and real printer tests are required. Customer WhatsApp, bank feeds/aggregate settlement allocation, credit notes, partial reverse-booking recovery, mixed-cart packaging and write permissions for employees are not completed in this release. Financial, tax and physical fulfillment approval safeguards are intentionally retained.
