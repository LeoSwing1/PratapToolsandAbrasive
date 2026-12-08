# Terminal commissioning — RC3

For the real Pratap Tools store, use Node.js 22.16+ and run in Windows CMD from the project root:

```cmd
npm install && npm run setup
```

The setup command preserves existing `.env.local` values, prompts privately for missing Supabase keys and a PostgreSQL connection string, applies numbered SQL migrations using one transaction with a checksum ledger and advisory lock, provisions or validates the authorized administrator, imports explicitly approved seed files if present, runs API preflight, source/behavioral tests, Next type generation, full TypeScript validation and a production build. Only on success it starts the production Next server and authenticated recurring worker. It stops on failure, without silently proceeding. No sample products, fake customer reviews, or pretend payments are inserted. `--no-start` stops after the build.

## Supabase connection

Use the same Supabase project for the public API key, server key and database connection. In Supabase Connect, choose Direct or Session pooler (port 5432). If your connection has no IPv6 support, use Session pooler. Replace the password placeholder with your actual password; URL-encode any special characters. The database URL prompt is hidden; the setup script does not save it. For repeated setup, privately set `DATABASE_URL` if desired. Use a verified certificate; if your system cannot validate the Supabase certificate, download its CA from the project and set `PT_DB_CA_FILE` to the local file path. TLS verification is not disabled. Do not publish the DB URL, keys, or password.

If you already ran SQL manually in Supabase, **do not use the fresh SQL installer again**. Back up and verify the last fully applied migration. For example, if all RC2 migrations 001–016 were applied, use `npm run setup -- --adopt-through=16`. The script checks schema markers and adopts that exact history, then applies the missing migrations. Marker checks are not a substitute for verifying the actual prior schema. If you do not know the last applied version, stop and inspect the database; do not guess. Once tracked, subsequent runs need no adoption flag. If a migration fails, the migration transaction rolls back. A changed historical migration checksum blocks further execution. The SQL fallback in `supabase/FRESH_INSTALL.sql` is for fresh databases only; terminal setup is preferred.

The account email is chosen by you, not assumed from the business notification address. An existing verified Supabase user can be granted the role with explicit confirmation. If the account does not exist, the operator confirms control of the email and authorizes creation, enters a new hidden password twice and explicitly grants the admin role. The script never logs passwords. Owner notifications continue to use `prataptoolsabrasive@gmail.com` when the verified Brevo sender and replacement API key are configured.

## Seed real business data (optional)

`seed-data/catalogue.template.csv`, `delivery.template.csv` and `commerce.template.json` are empty input templates, not fixtures. Fill actual approved records and save copies without `.template` in their names: `catalogue.csv`, `delivery.csv`, `commerce.json`. The setup imports any supplied files together in one transaction after explicit approval; no files means no business seed. You can import later with `npm run seed` (no application restart). Both CSV imports are limited to 500 rows per batch. Existing products, stock and delivery records are not silently overwritten; rerunning an identical seed batch is a no-op. To import later batches, replace the local input files with only the new approved entries. An invalid row, conflicting SKU or pincode, invalid policy or duplicated package aborts the entire seed. Billing configuration is optional; delete the `billing` key if not yet approved. Storefront configuration is optional; omit rather than replace unknown values. `publish_products` defaults to false. Change it to true only to publish the newly imported approved products.

Package policy records use keys `sku`, `quantity`, `weight` (kg), `length`, `breadth`, `height` (cm), `max_rate_paise` (integer paise), `allowed_couriers` (array of approved positive numeric Shiprocket courier IDs). These must be measured real packages for an exact single-SKU quantity; no guesses. Fee GST uses basis points and approved SAC. `commerce.json` can omit `packages` and any other optional sections. No credentials belong in these files. The project does not invent product photos, GSTIN, inventory or delivery rates.

## Activation and service verification

Checkout remains disabled on a new installation. When approved actual product/delivery/billing data exists and staging acceptance is complete, the operator can use `npm run commerce:activate -- --confirm --prepaid --fulfillment` (omit a flag for an unapproved service). This performs readiness checks and read-only checks of selected providers before calling the existing atomic activation RPC. An approved COD zone is required if prepaid is omitted. This does not create a test payment/shipment or bypass staging verification. Alternatively use the admin launch page. Keep live email, refund, printing and pickup flags disabled until their real accounts/devices have been tested. Set keys in `.env.local`, not chat. `npm run email:test -- --confirm` is the separate explicitly authorized test send; inspect the recipient inbox. Printing requires the Windows station and SumatraPDF; see `print-agent/README.md`. Existing environment values are never silently overwritten.

## Useful commands
- `npm run setup` : migrate, authorize, seed if supplied, preflight, test, typecheck, build and start the actual application and worker.
- `npm run db:migrate` : only migrate, no admin creation or application startup.
- `npm run seed` : seed approved local files; does not reset existing stock.
- `npm run local:start -- --production` : start the already built app and worker without redoing migrations.

For Vercel, use the existing deployment architecture and approved authenticated scheduler, not a perpetual process inside serverless functions. The setup utility is a trusted operator terminal tool, never a web API. No automated deployment or paid subscriptions are created by these commands.
