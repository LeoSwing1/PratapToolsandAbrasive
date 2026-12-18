# Master 39 — release notes

Two deploy failures from Master 38, both fixed, plus a guard so neither recurs.

## 1. Migration 063 failed with Postgres 42701 (duplicate_column)

A live run applied 059, 060, 061 and 062, then stopped:

```
Applied 062_supplier_purchase_workspace.sql
Setup stopped: Database error 42701
```

063 does `alter table public.products add column commissioned_from text`, unguarded, and
that column already existed on the database. The transaction rolled back, so 063 and 064
were not applied; 059 to 062 are retained and recorded.

**Migrations 063 and 064 are now idempotent.** Every statement in them is guarded:

- `add column` → `add column if not exists` (one in 063, three in 064)
- `create index` → `create index if not exists`
- `create function` → `create or replace function` (eight across the two)
- `create table public.invoice_deliveries` → `create table if not exists`
- `create trigger products_hsn_on_stock_out` → preceded by `drop trigger if exists`

**Migrations 001 to 062 are deliberately untouched.** The runner records a checksum per
migration and refuses to continue if a recorded file has changed. Editing an applied
migration would block every future run on every deployed database, so the fix is confined
to the two that have not been applied anywhere.

Verified against a real PostgreSQL 16 database: a fresh install of all 64 still produces
103 tables and 231 functions, and re-running 063 and 064 against a database that already
has all four columns completes without error — the exact condition that failed.

A new test walks both files and fails on any statement that is not re-runnable.

## 2. Vercel build failed on a file that is not in the release

```
src/lib/invoice-register.ts(3,9): error TS2305:
  Module '"./gst-register-core"' has no exported member 'allInvoices'
```

`src/lib/invoice-register.ts` is not in Master 37, 38 or 39. It is a leftover in the
deployment checkout from an earlier master, surviving because the release was extracted
over the top of the existing tree rather than replacing it. It referenced `allInvoices`,
which `gst-register-core.ts` does not export, and TypeScript failed the build on a file
no release contains — a confusing place to start debugging.

**`scripts/check-orphans.mjs`** now finds these. It walks every module under `src/`,
seeds from Next entry points (`page`, `layout`, `route`, `loading`, `sitemap`, …) and from
anything imported by `scripts/`, `tests/`, `print-agent/` or `tools/`, follows static and
dynamic imports, and lists whatever nothing reaches.

```
npm run check:orphans            # list them
node scripts/check-orphans.mjs --fix   # delete them
```

It also runs as part of `prebuild`, reporting into the build log without ever failing a
deploy — a false positive must not block a release.

Running it on this tree found one genuine orphan of our own,
`src/app/admin/reference-catalogue/select-all.tsx`, superseded by
`catalogue-selection.tsx`. Removed.

## Verification

506 tests pass, `tsc --noEmit` clean, `next build` succeeds (40/40 static pages),
no orphaned modules, all 64 migrations verified from empty.
