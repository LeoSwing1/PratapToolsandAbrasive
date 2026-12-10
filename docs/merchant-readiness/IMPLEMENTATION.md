# Merchant business profile and KYC readiness

## Source and status
- Source: GST REG-06 registration certificate issued 28 July 2018 and GST enrolment acknowledgement. Certificate legal name, trade name, registered principal address, GSTIN and state code are staged in `private-merchant/gst-profile.json`; the existing checksum validator accepts the GSTIN. This checks syntax/checksum, not current GST registration status.
- PAN, bank, cheque and UPI identifier consistency is **reported by the merchant/developer** in the updated directive, not independently verified by this release. The PAN-specific recorded name is deliberately unset because the PAN card itself was unavailable in the accessible sources. Enter it privately in the Owner workspace exactly as printed. No PAN card, cancelled cheque, account number or QR is packaged or required for development.
- The surname difference is an informational review item. It does not block source development, build, catalogue review or a protected preview. Providers make their own KYC decisions. `provider_approval_reported` is an Owner-recorded evidence state, not an independently verified approval. The form requires a reference and explicit confirmation to record it.
- Registered billing address and physical pickup/shop address have different purposes. Do not silently replace the actual Shiprocket pickup location with the GST principal address. Confirm the provider pickup location and measured packages independently.

## Local update (Windows CMD)
1. Stop app and workers. Back up source and database. Extract this complete master into the existing root. Preserve `.env.local`, existing certificate and all local credentials.
2. `npm run db:migrate` applies only unapplied migrations; migration 044 adds the three private merchant tables and restricted functions. Existing 001–043 are byte-identical. Verify migration on separate staging before applying to the live database.
3. Review `private-merchant/gst-profile.json` locally. Run `npm run merchant:stage` and authenticate as the authorized Owner. Type `STAGE` to apply the certificate-derived profile and stage the existing billing settings. Existing approved identity matching the certificate is untouched; a different approved identity is rejected and must use the existing amendment process. No fee tax approval, checkout or provider is activated. If a profile already exists use the owner workspace instead.
4. `npm run typecheck && npm test && npm run verify:pdf && npm run build`
5. `npm run local:start` and open `/admin/merchant`. Enter the PAN-specific name privately if needed. Record actual provider decisions only when evidence is available. Open `/admin/settings` to approve fee tax/SAC policy after accountant/Owner confirmation; no seller identity information is inferred from PAN surname.
6. Review `/admin/catalogue/handover` for the existing 169 candidates. No stock, prices, product selection or publication is invented. Continue approvals and image mapping.

## Cashfree / Shiprocket readiness
- Cashfree is read-only sandbox evidence verification, not a live checkout adapter. Use the existing `cashfree:verify-sandbox` script with an existing authorized sandbox order ID and expected paise amount. Keep sandbox ID and secret in the private environment. Do not change Razorpay checkout or enable real payments based on a merchant review note.
- Shiprocket retains its existing authentication, pickup-list health check, approved courier/package logic, tracking and dispatch flows. Use `/admin/integrations?check=1` after adding actual credentials in the environment. Authentication or configuration does not prove a shipment succeeded. Use an authorized test account/workflow before commercial dispatch.
- The owner review table never activates a provider. Do not treat merchant document consistency as provider acceptance.

## Preview deployment
- Private preview flag: `PT_PRIVATE_PREVIEW=true`. Existing order-submission, payment, shipping, email and worker guards remain in place. This release also blocks the UI/CLI commerce activation in preview. Search indexing prevention is not access control; configure authenticated deployment protection and private catalogue storage. Verify the deployment target and build before pushing or promoting. No remote deployment or database changes were made.
- `private-merchant/` and `private-catalogue/` must remain excluded from Git and Vercel CLI uploads. Do not force-add either directory, push the master ZIP, or upload identity documents to public assets. Use the existing authorized private catalogue upload path when needed.
- Storefront and catalogue functionality from the previous master is retained; there is no new visual redesign in this release. Actual photos, prices, HSN, stock, provider approvals, hardware verification and full dependency-backed compilation remain outstanding. FIFO, POS, advanced settlement automation and full Cashfree checkout also remain outstanding from the previous audit.

## Testing
- 228/228 Node tests passed including five new tests for identity separation, GST checksum/state validation, dummy credentials, owner-only controls and private-preview guards.
- 195 TypeScript source files transpiled with zero syntax diagnostics. This is not full typechecking or Next.js build verification.
- Offline npm installation failed ENOTCACHED for @supabase/ssr. No PostgreSQL executable or authorized staging connection available. `tests/staging/merchant-profile.sql` is prepared, not executed. Live provider KYC, transactions, PDF, printer and browser verification are pending.
