# Hardware & production readiness checklist

- [ ] Back up project and database. Preserve .env.local and SSL cert. Run only `npm run db:migrate` for missing migrations (042 new); do not run setup again.
- [ ] `npm run typecheck`, `npm test`, `npm run verify:pdf`, `npm run build` on Windows with installed dependencies.
- [ ] Run rollback-only SQL checks on an authorized separate staging project using `npm run verify:staging -- --confirm-disposable-staging` (configure PT_STAGING_SUPABASE_URL and PT_STAGING_DATABASE_URL privately first). No production staging scripts.
- [ ] Verify owner and one combined Operations account; staff cannot access device credentials, costs, prices/margins settings, financial reports or approvals.
- [ ] Approve catalogue, product images, prices, HSN and tax, shipping zones, seller GST details and payment policy before checkout.
- [ ] Verify online COD and sandbox prepaid actual checkout, duplicate requests, stock reservation, invoice and notifications; use existing training lab for isolated simulations.
- [ ] Hardware: obtain manufacturer/model, OS driver, Windows printer name, connection, paper size, orientation/DPI/copies/margins, supported print protocol, test output. Run print-agent/discover.cmd. Use known safe local test PDF; verify A4 invoice, 4×6 label and actual physical output manually. Do not use test shipping labels on real parcels.
- [ ] Switch to registered printing only after resolving old station journal. Follow print-agent/README.md. Keep token private and restrict Windows user access. Verify heartbeat, missing printer, offline agent, interrupted acknowledgement, one-time reprint. Browser printing remains fallback.
- [ ] Approve courier policy and measured parcels, verify actual Shiprocket provider account serviceability and label host before live booking. Physically ready before pickup.
- [ ] Verify Brevo quota, sender and delivered owner emails. Enable hourly reminders if approved and worker available. Observe no repeated all-clear; review ambiguous outcomes.
- [ ] Cashfree sandbox read-only verifier first; do not switch live provider yet.
- [ ] FIFO/batch inventory and POS scope, batch cost and COGS acceptance still pending. No offline sales launch until tested.

## Printer compatibility matrix
| Device / protocol | Support | Evidence |
|---|---|---|
| Windows OS-installed A4 PDF printer | Existing SumatraPDF submission, registered route | Mocked tests; hardware not tested |
| Windows OS-installed 4×6 PDF label printer | Existing provider label PDF route | Mocked tests; actual label and scaling pending |
| USB/Ethernet/Wi-Fi/Bluetooth | OS driver dependent, discovery by installed printer name | Actual device unknown |
| Thermal ESC/POS | Not implemented | Await device and POS scope |
| ZPL/TSPL raw | Not implemented | Await compatible hardware and protocol testing |
| Manifest/packing slip/receipt automatic routes | Not implemented | Use existing downloads/manual browser print |
| Physical page confirmation | Manual only | Submitted != physically printed |

No automatic driver installation, backup printer switching, raw protocols or universal compatibility promised. All exact hardware settings are configured in Windows driver preferences for current PDF routes.
