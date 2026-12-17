# Master 35 — verification report

Run on 17 December 2026. Executed, not inferred from a successful build.

## Suite

```
npm test          466 tests, 466 pass, 0 fail      (Master 34 baseline: 441)
npx tsc --noEmit  clean
npx next build    Compiled successfully, 42/42 static pages
```

The 25 new tests cover the supplier purchase rules (10), the commissioning sheet (10) and the
migration manifest (5).

## Kinds of testing, kept distinct

| Kind | What it proves | Used for |
| --- | --- | --- |
| **Real database** | SQL runs on PostgreSQL 16; triggers and RPCs actually fire | 63 migrations, fresh install, purchase chain, commissioning chain |
| **Automated tests** | Pure logic and source-level guarantees | 466 tests |
| **Fixture** | Code paths against controlled inputs | Cashfree adapter, photograph sourcing |
| **Not tested** | No credentials, or hosts unreachable here | Live Cashfree, Shiprocket, Brevo, printing |

## 1. The launch dashboard migration mismatch

`launch-core.ts` held `EXPECTED_MIGRATIONS = 59` while 060, 061 and 062 had shipped, so a fully
migrated workspace was reported as behind. The number was also written by hand in the fresh-install
builder and in two test files — four places that had to be kept in step by memory.

There is now one generated manifest, `src/lib/migration-manifest.ts`, produced by
`scripts/sync-migration-manifest.mjs`. The launch dashboard, the installer and the tests all read
it. A test runs the generator's `--check` mode, so adding a migration without regenerating fails
the suite rather than quietly misreporting readiness.

Verified: a database at the manifest version reads as current; one migration behind reads as
behind and names `db:migrate`.

## 2. Supplier purchase workspace, exercised on PostgreSQL 16

| Step | Result |
| --- | --- |
| Save a draft (new supplier, 1 new product, 1 replenishment) | **Saved** |
| Re-enter the same supplier invoice number, different case | **Refused** |
| Approve before submission | **Refused** |
| Submit with a line missing its selling price | **Refused**, naming the count |
| Submit, then approve | 1 product created, 1 replenished, **2 published** |
| Stock after approval | 12 and 6 pieces |
| FIFO landed cost | ₹3,210 and ₹2,110 — freight apportioned per piece |
| Receipts created and linked | 2, all approved, both lines linked |
| Reopen an approved purchase | **Refused** |
| Edit or delete a line of an approved purchase | **Refused** |

Two real defects were found this way and fixed before delivery:

1. The draft-lock trigger blocked approval from stamping each line with the product and receipt it
   produced. The guard now permits exactly those two columns and nothing else.
2. `stock_receipts.id` carries no default, so the insert failed. The id is now generated
   explicitly rather than assumed.

Approval delegates to the existing `review_stock_receipt`, so FIFO costing, stock movement and
auditing behave exactly as they did before.

## 3. Commissioning, exercised on PostgreSQL 16

| Step | Result |
| --- | --- |
| Commission 2 reviewed references | 2 drafts created, inactive, no price, no stock |
| Repeat the same action | 0 created, 2 skipped — nothing overwritten |
| Bulk commercial update with one unknown SKU | 1 updated, 1 reported unmatched, **not created** |
| Update with a blank name cell | Stored name unchanged |
| Publish incomplete drafts | **Refused**, listing per SKU: no selling price, no valid HSN code, no GST rate, no stock received |
| Publish after stock received | 1 published, 0 blocked |

Two further defects were caught and fixed: a plpgsql variable named `sku` shadowed the column and
made the lookup ambiguous, and `text[] || 'literal'` was read as an array literal rather than an
append.

## 4. End to end on a fresh install

Built from `FRESH_INSTALL.sql` on an empty database (102 tables), then:

```
catalogue reference -> draft -> Excel sheet supplies price/HSN/GST
                    -> supplier purchase -> approved -> 10 pieces received
                    -> published, sellable = 1
```

This is the path from the "zero sellable products" state your Windows preflight reported.

## 5. Excel round-trip

Export carries a UTF-8 BOM so Excel opens it correctly, and a Status column naming what each row
still needs. Import is validated per row with the spreadsheet's own line numbers.

- A blank cell supplies nothing; it never becomes a zero price or a guessed tax rate.
- A row holding only a SKU is skipped, not treated as a clearing instruction.
- HSN must be 4–8 digits; GST must be a standard rate; amounts accept `1,234.50` and `₹1234.5`
  but reject `abc`, `12.345` and `-5`.
- Selling price above MRP is reported.
- Cells beginning `=`, `+`, `-` or `@` are prefixed, so a crafted product name cannot execute as a
  formula when the sheet is opened.

## Still blocked, and on what

| Item | Status | Blocked on |
| --- | --- | --- |
| Product photographs | 0 of 169 downloadable | No approval or direct URL recorded in the register |
| Cashfree production | Deliberately disabled | PNB verification, merchant approval |
| Shiprocket | Code complete, untested | No credentials |
| Brevo | Code complete, untested | No API key |
| Delivery zones | None configured | Owner must supply serviceable pincodes |
| Billing approval | Not approved | Owner must approve the seller and fee policy |
| Operations employees | None | Owner must create staff accounts |

The last three are owner decisions, not code: the launch dashboard names each one with a Fix now
route.
