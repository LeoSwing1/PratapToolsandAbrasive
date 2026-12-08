# Integration and release register — v0.4.0

## New workspace
- `/admin`: overview, product/order counts, latest confirmed value (up to 100 orders), payment exceptions, low stock, recent orders.
- `/admin/catalogue`: create draft products, edit catalogue fields, publish/unpublish, audited atomic stock adjustment (migration 005).
- `/admin/orders`: search and filter latest 50 orders; polls every five seconds; existing dispatch document links.
- `/admin/operations`: existing shipment, package, billing, print and recovery actions; Realtime adapter with polling fallback.
- `/admin/content`: existing branding, promotion text and gallery URL management.
- `/admin/reviews`: moderate purchase-linked reviews. `/reviews/[id]`: authenticated confirmed paid purchases only; one review per product per user; public product pages show only published reviews. COD eligibility requires verified delivery integration and is not implemented.
- `/admin/settings`: delivery-zone rates, COD eligibility, disable checkout, save unapproved billing draft. No activation via this page; review live policies before approving.
- `/admin/finance`: all-time order-value summaries from SQL; not settlements, collections or profit.
- `/admin/integrations`: connection/configuration status without revealing secret values. Credentials present does not mean verified.
- `/demo`, `/demo/admin`: dev-only, no database/API mutations, illustrative products/reviews and session-memory cart/stock controls. No live checkout. Local preview changes reset on reload. Not a production bypass.

## Existing integration register
| Integration | Source state | Live prerequisites / gaps |
|---|---|---|
| PostgreSQL / Supabase | adapters, migrations 001–005 | Project URL, public key, service role; apply migrations on staging; validate database access |
| Auth | customer login/register and admin allowlist | Supabase Auth user, admin entry, email verification, correct redirect URLs; MFA/password recovery pending |
| Realtime | existing operations signal subscription | migration 003 and authenticated session; verify subscriptions |
| Storage | not integrated | approved buckets and upload policies; product CMS currently accepts HTTPS URLs |
| Razorpay | order, hosted checkout, signature, webhook and reconciliation adapter | test credentials, webhook secret, approved checkout policy; verify capture and interrupted payment handling |
| COD | separate unpaid orders and delivery zones | approved rates, verified serviceability; settlement/remittance pending |
| Shiprocket | server adapter, package, serviceability, shipment, AWB, label, tracking | credentials and pickup address; explicit enable flag; live checkout rates, pickup, manifest, NDR, RTO, reverse shipping pending |
| GST billing | sequential invoices, snapshots, A4 PDF | approved seller details, HSN and state codes; fee taxation, credit notes and format verification pending |
| Print queue | invoice/label jobs, manual print and batch invoice printing | verify documents; Windows auto-print agent and physical acknowledgement pending |
| Resend | persistent order confirmation jobs | API key, verified sender, enabled flag, scheduler; dispatch/delivery notifications and confirmed email delivery pending |
| Scheduler | authenticated operations endpoint | CRON_SECRET, separately approved scheduling configuration, actual recurring invocation; automated invoice/dispatch not complete |
| Finance | order-value summary | settlement, COD remittance, expenses, refunds and profit ledger pending |
| Reviews | source implemented | migration 005 and paid linked customer; browser/DB verification pending |
| SEO | existing basic metadata | advanced product SEO, sitemap and structured data pending |
| GA4 / Search Console / Merchant Center / Meta | pending | client approvals, account IDs and consent design |
| Cashfree, Brevo | pending alternatives | approval and credentials, provider-specific adapter/test |
| WhatsApp / SMS | pending optional | approved provider, consent, credentials |
| Returns / refunds / RTO | pending workflow | policy, provider API, reconciliation and inventory inspection |
| Vercel / GitHub | deployment-ready structure only | connect repository, approved commercial hosting, deployment build, env and production verification |

## Local setup
Run `npm install`, `npm run dev`, and open `/demo` or `/demo/admin`. With no Supabase configuration the root and `/admin` redirect to the previews in development only. Set `DEMO_MODE=false` if previews are unwanted. Production routes always require actual configuration and authorization. Demo data never enters SQL or payment adapters.

For live setup, preserve your existing `.env.local`. Back up staging database, review and apply `005_admin_reviews.sql` only after earlier migrations. Existing admins continue to use their current accounts. For first setup, create a user using Supabase Auth and insert their verified user UUID into `public.admins` via authorized SQL editor (see README). Do not add an anonymous admin or hardcode passwords. Validate all services before activation. Never commit secrets.
