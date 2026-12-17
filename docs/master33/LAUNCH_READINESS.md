# Master 33 — commercial launch readiness

An honest statement of what is ready to take money and what is not. Nothing here is inferred from
a passing build.

## The short version

The platform's **code** is complete across catalogue, cart, guest checkout, Cashfree checkout,
GST billing, Shiprocket, packing, tracking, Brevo and finance. What is missing is **credentials,
approvals and photographs** — none of which can be produced from a development environment.

Three things genuinely block opening to customers:

1. **PNB bank verification and Cashfree merchant approval.** Until both are complete, production
   payments stay disabled. This is a bank and provider process, not a development task.
2. **Product photographs.** 0 of 169 models currently have an approved photograph with a direct
   source URL. The intake pipeline, SKU matching, downloader and by-brand report are complete and
   tested; what they need is the manufacturer or distributor approval recorded against each row.
3. **Integration credentials.** Shiprocket, Brevo and the print agent have no keys, so no shipment,
   email or label has ever been produced end to end.

## Readiness by area

| Area | State | What remains |
| --- | --- | --- |
| Storefront and mobile UI | **Ready** | Verified across 81 page × breakpoint combinations |
| Branded loading and splash | **Ready** | — |
| Business identity and branding | **Ready** | Owner should confirm the seller profile fields |
| Catalogue structure (169 models) | **Ready** | — |
| Product photographs | **Blocked** | Record approvals and direct URLs in the sourcing register |
| Cart, Buy Now, guest checkout | **Ready** | Exercise once against a real Supabase project |
| Cashfree sandbox | **Code complete** | Add sandbox keys and make one real sandbox payment |
| Cashfree production | **Deliberately disabled** | PNB verification, merchant approval |
| Sandbox / commercial isolation | **Ready and proven** | Enforced by database triggers |
| GST billing and invoices | **Code complete** | Seller GSTIN and address, then one real invoice |
| Shiprocket fulfilment | **Code complete** | Credentials; no AWB has been created |
| Order tracking | **Ready** | Timeline uses stored evidence only |
| Packer/mover workspace | **Code complete** | Create a staff account and run one real pick |
| Brevo notifications | **Code complete** | API key; no email has been delivered |
| Printing | **Code complete** | Token and a tested printer |
| Finance and reconciliation | **Code complete** | Needs real settlements to reconcile |
| Launch control centre | **Ready** | Reports all of the above with Fix now routes |
| Database migrations | **Ready** | 60 applied, verified on a real PostgreSQL instance |

## What the owner should do, in order

1. `npm run db:migrate` — applies 059 and 060.
2. Open **Admin → Launch** and work down the blocking items. Each one states which field it needs.
3. Fill the seller profile: registered name, GSTIN, address, state code. Nothing can be invoiced
   without these, and they are not invented for you.
4. Add Cashfree sandbox keys and complete one sandbox payment end to end.
5. Add Shiprocket credentials and create one real AWB against a test order.
6. Add the Brevo key and send one real order-confirmation email.
7. Record photograph approvals in `private-catalogue/image-sourcing-register.csv`, then run the
   downloader and upload the folder.
8. Only after PNB verification and Cashfree merchant approval: set
   `CASHFREE_PRODUCTION_APPROVED=true`.

## Deliberate limits

These are choices, not omissions:

- **No invented data.** No stock level, price, review, photograph, payment or shipment event is
  fabricated anywhere in the platform. Empty states say so plainly, and a database outage is
  reported as an outage rather than as an empty catalogue.
- **No approximate photograph matching.** A file is attached to a model only by its exact SKU. A
  near match produces a rename suggestion for an operator, never an automatic attachment.
- **Production cannot switch on by accident.** It requires live credentials *and* an explicit
  approval flag; a production deployment without the flag resolves to disabled rather than
  silently falling back to sandbox.
- **An order is never marked paid without provider evidence.** The webhook body is treated as a
  notification; evidence is re-read from Cashfree and validated before capture, and capture is
  idempotent on the provider event id.
