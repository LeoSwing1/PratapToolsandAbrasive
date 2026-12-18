# Master 36 — what changed, and what is configuration rather than code

## Storefront

The home page fell back to a single `⚙` glyph for every category, so twelve tiles rendered
identically, and to one cube for all 169 model cards. That is what made it look unfinished.

There is now a drawn icon set (`src/app/category-icons.tsx`) — original line art on one 48-unit
grid — matched by keyword, so a drill category shows a drill and a Bosch grinder card shows a
grinder. A category the owner invents later still resolves sensibly instead of falling back to
nothing. Tiles and model cards got a tinted field, calmer borders and hover states, and the
decorative "limited time offer" starburst was removed so the red call to action stands alone.

## Automatic billing — already working, needs switching on

Worth saying plainly before you ask for it to be built: **the unattended print path already
exists.** Issuing an invoice queues a print job, `print_jobs.auto_eligible` defaults to `true` and
`status` defaults to `ready`, and the automation worker runs invoice → shipment → AWB → label.

What decides whether anything actually prints at 2am is configuration, not code:

1. `print_policy.mode` must be set to the automatic mode (Admin → Print centre).
2. `PRINT_AGENT_ENABLED=true` and `PRINT_AGENT_TOKEN` must be set.
3. The print agent must be running on the machine with the printers attached.

Two documents are already produced per order: the A4 GST invoice (`kind='invoice'`) for inside the
box and the 4×6 label (`kind='label'`) for outside it. Both queue automatically.

## HSN belongs to a lot (migration 064)

As described: every piece in one lot shares an HSN, and the next lot is a fresh classification
decision.

- When a product's stock reaches zero, `hsn_needs_confirmation` is raised by a database trigger,
  so no code path can forget it.
- **Receiving more stock does not clear it.** Only an explicit confirmation does, through
  `confirm_lot_hsn`. Re-entering the same code is a valid answer — the point is that someone
  decided.
- A malformed HSN is refused.

Verified on PostgreSQL 16: stocked → no flag; sold out → flag and timestamp; restocked → flag
still set; confirmed → cleared; bad code → refused.

## Customer invoice: sent and collected are different questions (migration 064)

`invoice_deliveries` records `emailed_at`, `email_to`, `email_attempts` and `last_email_error`
separately from `first_downloaded_at`, `last_downloaded_at` and `download_count`. An email that
was delivered but never opened is not a collected invoice, and the two are now distinguishable.

The customer invoice route records the download. Recording can never block the download itself.

## Verification

```
npm test          472 pass, 0 fail      (Master 35: 466)
npx tsc --noEmit  clean
npx next build    Compiled successfully
64 migrations applied cleanly to a fresh PostgreSQL 16 database
```

## Still outstanding, in priority order

1. **Admin consolidation to ~12 screens.** Approved, not started. 65 pages is the load cost.
2. **Removing Razorpay, the WhatsApp Cloud API and the sandbox lab page.** Approved, not started:
   Razorpay touches 27 files and WhatsApp 19, both woven through checkout, health checks and
   readiness. This needs doing carefully with the suite as the guard, not at speed.
3. **`/shop` renders in ~1.5s against the fixture harness** while the home page is ~250ms. Worth
   caching and parallelising before blaming the network.
4. **Warranty on the invoice copy that goes inside the box.** The purchase workspace already
   captures `warranty_months` per line; the invoice does not yet print it.
