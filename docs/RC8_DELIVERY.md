# RC8 delivery and acceptance

## Implemented in this update
- Retained RC7 live commerce and scheduled marketing. Replaced hero composition with an original industrial material illustration and refined scoped storefront CSS; maintained shader and video fallback.
- Database-sourced new arrivals, direct catalogue search/category URLs and cart route.
- Authenticated wishlists and saved address CRUD, address selection during checkout, consent preferences.
- Admin-authorized policy editor with audited SQL writes and public policy routes.
- Customer directory from order records, inventory adjustment history, sales analytics RPC and overview, actual provider diagnostics and explicit errors.
- Migration 021, preflight checks, regenerated fresh SQL; historic migrations unchanged.

## Acceptance status
Local automated tests and TS syntax checks passed. Isolated visual layout captures are not screenshots of a live commerce transaction. npm ping failed with EAI_AGAIN. There is no configured live/staging Supabase, gateway, shipping provider or printer in the authoring environment. Full build, SQL execution, auth/session and external transaction end-to-end tests remain outstanding. The setup script refuses to proceed when mandatory validation fails. No data, credentials or demo records are inserted by this release.

## Next acceptance gates
Provision actual admin and database, import client-approved products and photos, approve business policies/tax/delivery pricing, configure rotated Brevo key and other approved provider credentials; verify sandbox checkout, payment webhooks, stock concurrency, shipping, billing, printing and notification delivery. Activate only after successful acceptance. Full master scope is not finished (see README).
