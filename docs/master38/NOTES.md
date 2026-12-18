# Master 38 — release notes

Cumulative on Master 37. No migration added: still the 64 of Master 37.

## Catalogue import now says what is actually wrong

The Catalogue → Import screen reported `Invalid product fields` on every failing row. On a
169-row sheet that identified neither the column nor the row's actual problem.

Each check now reports itself, with the offending value quoted back:

- `HSN is required (4 to 8 digits, e.g. 8467 or 84672000)`
- `HSN must be 4 to 8 digits with nothing else, not "84"`
- `Selling price must be a plain number with up to 2 decimals, not "3,200.00" (no comma, no currency symbol)`
- `Stock must be a whole number from 0 to 100000, not "abc"`
- `SKU is required`, `Product name is required`, `Category is required`, `GST % is required`
- `Wrong column count: expected 8, found 7`

**No validation rule changed.** Every row that imported before still imports, and every row
that was refused is still refused. Only the wording changed. A test asserts the accepted
row still parses to exactly the same record.

## The two import templates no longer silently collide

The admin has two importers with different headers, and the error named neither:

| Screen | Purpose | Header |
|---|---|---|
| Catalogue → Import | Creates new products | `sku,name,description,category,hsn,gst_percent,price_inr,stock` |
| Products → Commissioning | Fills commercial data into products that already exist | `SKU,Product name,Brand,Model,Category,…` |

Uploading the Commissioning sheet to Catalogue → Import now says so by name and points at
the right screen. Any other header mismatch prints the expected header against the one
received, instead of `CSV header must match the provided template` with no further detail.

## Verification

- 499 tests pass, `tsc --noEmit` clean, `next build` succeeds (40/40 static pages).
- 7 new tests pin the messages and assert the rules are unchanged.
