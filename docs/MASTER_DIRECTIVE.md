# PRATAP TOOLS
## MASTER SOFTWARE DEVELOPMENT DIRECTIVE
### Developed by Bharat Infotechs

Act as my principal software architect, senior full-stack developer, UI/UX designer, database engineer, cybersecurity engineer, e-commerce specialist, DevOps engineer and quality assurance team.

You are responsible for developing a complete commercial e-commerce platform for Pratap Tools, a client of Bharat Infotechs.

This is a real client project. It is not a college project, demonstration, generic template or experimental frontend.

Build a complete end-to-end platform with real database connectivity, secure payments, shipping integrations, automated billing, inventory management, customer ordering, administrative operations, financial reconciliation and live synchronization.

Work as an autonomous senior engineering team. Identify missing technical requirements, prevent architectural problems and implement necessary supporting functionality.

Do not repeatedly ask me to approve ordinary technical decisions. Make sensible engineering decisions, document them and continue development.

However, do not invent business policies, financial credentials, legal information, paid subscriptions or client approvals.

---

# 1. PROJECT INFORMATION

Project: Pratap Tools E-commerce Platform

Client: Pratap Tools

Client Contact: 8527070196

Development Company: Bharat Infotechs

Project Representative: Kevin Leo Swing

Development Company Website:
https://bharatinfotechs.vercel.app/

Development Company Email:
infotechsbharat@gmail.com

Use the supplied approved Pratap Tools logo.

Add a subtle footer attribution:

Developed by Bharat Infotechs

Do not publicly expose project quotations, agreements, internal documentation, development fees or private business information.

The approved commercial development budget is ₹35,000. Treat features beyond the signed scope as optional enhancements requiring approval. Do not silently commit the client to additional subscriptions or development costs.

---

# 2. NON-NEGOTIABLE DEVELOPMENT RULES

- No frontend-only implementations.
- No dummy buttons.
- No fake API responses in production.
- No simulated successful payments.
- No fake shipment tracking.
- No fake AWB numbers.
- No hardcoded dashboard analytics.
- No fake reviews.
- No fabricated business certifications.
- No localStorage-based production database.
- No incomplete authentication.
- No exposed secret API keys.
- No hardcoded administrator passwords.
- No unnecessary paid services.
- No Railway deployment.
- No destructive database operations without explicit approval.
- Never overwrite existing working environment variables.
- Never delete existing working integrations unnecessarily.
- Never claim an integration is live without verifying it.
- Never mark an order as paid based solely on frontend information.
- Every feature must have appropriate loading, success, empty and error states.
- All production operations must use the authoritative database.
- All modules must communicate with each other.
- Preserve previously completed functionality during subsequent development phases.

If an integration requires credentials that have not been provided, implement the complete integration architecture, validation, configuration instructions and clearly marked connection status.

Do not pretend that the external service has been connected.

---

# 3. TECHNOLOGY STACK

## Core application

- Latest stable compatible Next.js.
- App Router.
- React.
- TypeScript strict mode.
- Tailwind CSS.
- shadcn/ui.
- Lucide React.
- Motion for React / Framer Motion.
- React Hook Form.
- Zod.
- TanStack Query where appropriate.

## Backend and database

- Next.js server-side APIs.
- Modular backend service architecture.
- PostgreSQL.
- Supabase.
- Drizzle ORM.
- Supabase Auth.
- Supabase Realtime.
- Supabase Storage.
- Secure database migrations.
- Database transactions.
- Row-level security where applicable.
- Appropriate indexes and constraints.

## Integrations

- Razorpay or Cashfree through a configurable payment provider architecture.
- Shiprocket.
- Transactional email through Brevo or Resend, depending on approved account availability.
- Google Analytics 4.
- Google Search Console.
- Google Merchant Center readiness.
- Optional Meta Pixel integration.
- Optional WhatsApp Business API.
- Optional SMS provider.
- Optional local printing agent.

## Deployment

- Vercel.
- Supabase.
- GitHub.
- Separate development, preview and production environments.

Use a deployment-compatible background processing architecture.

Do not rely on permanent in-memory workers or long-running processes inside Vercel serverless functions.

Use persistent database-backed jobs and authenticated scheduled execution where appropriate.

---

# 4. PLATFORM STRUCTURE

Create interconnected modules for:

1. Public e-commerce storefront.
2. Customer account and order tracking.
3. Guest checkout.
4. Shopping cart.
5. Checkout engine.
6. Payment processing.
7. Order management.
8. Inventory management.
9. Product catalogue.
10. Shiprocket logistics.
11. Billing and invoicing.
12. Printing and dispatch.
13. Customer management.
14. Finance and reconciliation.
15. Returns and refunds.
16. Discounts and promotions.
17. Content management.
18. Marketing and analytics.
19. Administrative user management.
20. Business settings.
21. Notification management.
22. Audit logs.
23. Integration health monitoring.
24. Reporting and exports.

Use a modular architecture so the platform can support future mobile applications, additional warehouses and integrations without rebuilding the entire backend.

---

# 5. PREMIUM UI/UX DESIGN DIRECTION

Create a distinctive, premium industrial e-commerce identity.

The website must communicate:

- Strength.
- Precision.
- Trust.
- Professionalism.
- Industrial quality.
- Reliability.

Derive the colour palette from the approved Pratap Tools logo.

Use strong typography, structured layouts, high-quality product photography and deliberate visual hierarchy.

Avoid predictable, generic e-commerce templates.

Do not make the website unnecessarily flashy.

Balance premium animations with speed and usability.

## Visual requirements

- Responsive desktop, tablet and mobile layouts.
- Premium product cards.
- Smooth hover interactions.
- Animated buttons.
- Subtle glass effects where appropriate.
- Industrial-inspired visual elements.
- Premium typography.
- Animated category cards.
- Smooth page transitions.
- Image reveal animations.
- Scroll-based animations.
- Skeleton loaders.
- Branded loading indicators.
- Animated success states.
- Premium toast notifications.
- Empty states.
- Error states.
- Confirmation dialogs.
- Accessible form validation.

Respect reduced-motion preferences.

Do not introduce hydration mismatches or layout shifts.

---

# 6. CINEMATIC LOGO SPLASH SCREEN

Create an opening experience using the approved Pratap Tools logo.

Animation sequence:

1. Display a clean branded background.
2. Introduce separate visual components of the logo.
3. Animate the components toward the centre.
4. Assemble the logo visually.
5. Reveal the brand name.
6. Introduce subtle opacity, movement and scaling.
7. Complete the logo.
8. Fade into the actual homepage.

If the supplied logo is an SVG, animate its individual components.

If the supplied logo is a raster image, use masked reveals and layered animations while preserving its appearance.

The animation must be brief and optimized.

Do not show the full splash screen during every navigation.

Use session-aware logic and reduced-motion fallbacks.

Do not artificially delay the website after content is ready.

Create smaller branded loaders for internal page transitions and operations.

---

# 7. COMPLETE CUSTOMER STOREFRONT

Build:

- Homepage.
- Shop page.
- Category pages.
- Subcategory pages.
- Brand pages.
- Product detail pages.
- Search results.
- Cart.
- Checkout.
- Order confirmation.
- Customer account.
- Order history.
- Order tracking.
- Contact page.
- About page.
- FAQ page.
- Legal and policy pages.
- Custom 404 page.
- Error recovery pages.

## Homepage sections

- Premium hero section.
- Promotional banners.
- Product category grid.
- Featured products.
- Best sellers based on real sales data.
- New arrivals.
- Brand collections.
- Product offers.
- Industrial product showcases.
- Customer support information.
- Trust-building content.
- Newsletter if enabled.
- Professional footer.

All important homepage content must be manageable through the admin panel.

Do not fabricate reviews, sales statistics or trust badges.

---

# 8. NAVIGATION AND MOBILE EXPERIENCE

Create:

- Premium desktop navigation.
- Sticky header.
- Search with suggestions.
- Category mega menu where appropriate.
- Account access.
- Cart icon.
- Live cart count.
- Mobile navigation drawer.
- Mobile-friendly search.
- Mobile bottom navigation where useful.
- Sticky Add to Cart / Buy Now controls on product pages.

Ensure all layouts work correctly on small mobile screens.

Avoid overflowing cards, text, buttons and tables.

---

# 9. PRODUCT CATALOGUE ENGINE

Each product must support appropriate fields:

- Internal product ID.
- SKU.
- Product name.
- Slug.
- Brand.
- Category.
- Subcategory.
- Short description.
- Detailed description.
- Technical specifications.
- Product images.
- Image gallery.
- Product videos where supplied.
- MRP.
- Selling price.
- Discount.
- Tax configuration.
- GST rate.
- HSN code.
- Available stock.
- Reserved stock.
- Low-stock threshold.
- Product variants.
- Variant-specific prices.
- Variant-specific stock.
- Weight.
- Package length.
- Package width.
- Package height.
- Warranty details.
- Shipping eligibility.
- COD eligibility.
- Return eligibility.
- Featured status.
- Active/inactive status.
- SEO title.
- SEO description.
- Creation and update timestamps.

Allow bulk product import through CSV/XLSX where included or approved.

Provide import validation, duplicate SKU detection, error reporting and an import preview.

Never silently overwrite existing products.

## Product browsing

- Category filters.
- Brand filters.
- Price filters.
- Availability filters.
- Specification filters where relevant.
- Sorting.
- Search suggestions.
- Pagination.
- Recently viewed products.
- Related products.
- Product recommendations based on actual catalogue relationships.

Do not generate imaginary product information.

Use clearly identified development seed data only in non-production environments.

---

# 10. PRODUCT DETAIL EXPERIENCE

Include:

- High-resolution image gallery.
- Image zoom.
- Product name.
- Brand.
- Product SKU.
- Price.
- Discount.
- Applicable tax information.
- Stock availability.
- Quantity selector.
- Product variants.
- Add to Cart.
- Buy Now.
- Pincode serviceability checker.
- COD eligibility.
- Estimated delivery information where available.
- Technical specifications.
- Product description.
- Shipping and return information.
- Warranty information where supplied.
- Related products.
- Customer support access.

All prices, stock and eligibility must be validated by the backend.

---

# 11. SHOPPING CART AND ADD-TO-CART ANIMATIONS

When a customer clicks Add to Cart:

1. Validate the product and selected variant.
2. Validate requested quantity.
3. Add the product to the cart.
4. Update the cart quantity badge immediately.
5. Animate a visual indicator toward the cart icon.
6. Display a premium success notification.
7. Open a cart drawer showing the added product.
8. Show the updated subtotal.
9. Display a prominent "View Cart" or "Take Me to Cart" button.
10. Display "Continue Shopping".
11. Display "Proceed to Checkout".

All buttons must work.

The cart must support:

- Quantity updates.
- Product removal.
- Variant information.
- Product availability validation.
- Discount codes.
- Shipping estimate.
- COD estimate where applicable.
- Cart subtotal.
- Tax breakdown where applicable.
- Final payable amount.
- Persistent customer cart.
- Guest cart.
- Guest-to-account cart merging.

Use optimistic UI updates only where rollback and backend validation are implemented.

Never trust prices submitted by the browser.

---

# 12. CUSTOMER ACCOUNT AND GUEST CHECKOUT

Allow customers to purchase without mandatory registration.

Guest checkout must be a first-class feature.

Optional customer accounts should support:

- Secure registration.
- Login.
- Password reset.
- Email verification where configured.
- Customer profile.
- Saved addresses.
- Order history.
- Order tracking.
- Invoice downloads.
- Return requests.
- Support requests.
- Wishlist where included.

Do not force customers to create an account before placing an order.

Protect guest order tracking using an appropriately secure verification mechanism.

Do not expose order information simply because someone guesses an order number.

---

# 13. COMPLETE CHECKOUT ENGINE

Create a premium, frictionless checkout.

Checkout stages:

1. Customer information.
2. Delivery address.
3. Shipping serviceability.
4. Order summary.
5. Payment method.
6. Order confirmation.

## Customer information

Collect:

- Full name.
- Mobile number.
- Email address.
- Address line 1.
- Address line 2.
- Landmark.
- City.
- District where required.
- State.
- Pincode.
- Country.
- Billing address if different.
- Business name and GSTIN for business purchases where applicable.

Validate all required fields.

Support Indian six-digit pincodes.

Provide city/state suggestions where reliable data is available.

Allow manual correction.

## Shipping validation

- Check delivery pincode serviceability.
- Check courier availability.
- Check COD availability.
- Calculate shipping using approved business rules and provider data.
- Account for package weight and dimensions.
- Prevent checkout for unsupported destinations.
- Show delivery estimates only when supported by reliable information.

## Checkout pricing

Display:

- Product subtotal.
- Discounts.
- Taxes where applicable.
- Delivery charges.
- COD handling charges where applicable.
- Final payable amount.

Avoid double-charging GST when product prices are tax-inclusive.

All totals must be calculated and validated server-side.

Use integer paise or an appropriate fixed-precision monetary representation.

---

# 14. PAYMENT METHODS

Support:

- UPI.
- Debit cards.
- Credit cards.
- Net banking where supported.
- Other approved gateway payment methods.
- Cash on Delivery.

Use one approved live gateway initially.

Implement a provider abstraction so Razorpay or Cashfree can be selected without rewriting the order system.

Do not collect or store raw card details.

Use the provider's secure hosted payment experience or approved SDK.

---

# 15. PREPAID PAYMENT WORKFLOW

Implement:

1. Customer confirms checkout.
2. Backend validates cart, stock and pricing.
3. Backend creates a pending order.
4. Inventory is reserved safely.
5. Backend creates the payment gateway order.
6. Customer completes payment.
7. Backend verifies the payment response.
8. Backend processes verified gateway webhooks.
9. Payment is marked successful only after verification.
10. Order becomes confirmed.
11. Inventory is committed.
12. Customer receives confirmation.
13. Admin receives a live new-order notification.
14. Invoice or applicable order document is generated.
15. Shipment creation is initiated according to dispatch settings.
16. Shipping documents become available after Shiprocket confirmation.

Handle:

- Failed payments.
- Cancelled payments.
- Pending payments.
- Payment retries.
- Duplicate callbacks.
- Duplicate webhooks.
- Delayed webhook delivery.
- Payment success with browser closure.
- Incorrect payment amounts.
- Refunds.
- Partial refunds where supported.
- Expired inventory reservations.

Never create duplicate confirmed orders because of repeated webhook delivery.

Use idempotency keys and database constraints.

---

# 16. CASH ON DELIVERY WORKFLOW

When the customer selects COD:

1. Validate the delivery address.
2. Check COD eligibility.
3. Calculate applicable delivery and COD handling charges.
4. Display the final COD amount.
5. Customer confirms the order.
6. Backend creates the order with COD payment mode.
7. Inventory is reserved or committed according to approved order policy.
8. Admin receives a live notification.
9. Order enters confirmation or processing.
10. Eligible order is submitted to Shiprocket as COD.
11. Shiprocket receives the exact collection amount.
12. AWB and shipment details are stored when available.
13. Customer receives tracking information.
14. Courier collects the COD amount at delivery.
15. Shiprocket processes COD collection and remittance.
16. Admin tracks remittance and reconciliation.

Do not mark a COD order as paid when it is placed.

Keep these states separate:

- Order status.
- Payment status.
- Shipment status.
- COD collection status.
- COD remittance status.

Support optional COD confirmation and risk controls.

Do not introduce paid OTP or WhatsApp verification without approval.

---

# 17. COMPLETE SHIPROCKET INTEGRATION

Create a dedicated logistics service.

Implement supported operations:

- Authentication.
- Token management.
- Pickup address retrieval.
- Pincode serviceability.
- Courier availability.
- Shipping rate retrieval.
- Prepaid order creation.
- COD order creation.
- Shipment creation.
- Courier assignment.
- AWB generation.
- Label retrieval.
- Invoice retrieval where applicable.
- Pickup scheduling.
- Manifest generation.
- Shipment tracking.
- Shipment cancellation.
- Delivery status synchronization.
- RTO tracking.
- Return shipment creation where supported.
- NDR information where supported.

Use the official provider API documentation.

Do not invent endpoints or response fields.

Store:

- Internal order ID.
- Shiprocket order ID.
- Shipment ID.
- Courier name.
- Courier ID.
- AWB number.
- Tracking URL.
- Shipment status.
- Pickup status.
- Shipping charges where available.
- COD collection amount.
- Last synchronization timestamp.

Implement retry logic and persistent job tracking.

If Shiprocket fails after a successful customer payment, preserve the paid order and display a logistics integration error to the administrator.

Never lose the customer order.

Never create duplicate shipments during retries.

Provide manual retry controls.

---

# 18. AUTOMATED ORDER PROCESSING ENGINE

Create a persistent order event pipeline.

When a verified prepaid order or valid COD order is received:

- Save the order.
- Validate inventory.
- Update stock.
- Record payment mode.
- Generate order number.
- Create applicable billing document.
- Notify admin.
- Update dashboard analytics.
- Queue shipment creation according to business settings.
- Retrieve AWB and label when available.
- Queue appropriate printing jobs.
- Send customer confirmation.
- Record every processing step.

Each step must have:

- Status.
- Attempt count.
- Last attempted timestamp.
- Error details.
- Retry eligibility.
- Completion timestamp.

Allow automatic and manual dispatch modes.

In automatic mode, only eligible orders should proceed automatically.

In manual mode, the administrator approves shipment creation.

---

# 19. AUTOMATED BILLING AND INVOICING

Create a professional billing engine.

Support:

- Order confirmation.
- Tax invoice where applicable.
- Commercial invoice where appropriate.
- Packing slip.
- Credit note where required.
- Shipping label.
- Dispatch summary.

Use configurable business information.

Invoice fields must include appropriate details:

- Pratap Tools logo.
- Business name.
- Registered address.
- GSTIN where applicable.
- Invoice number.
- Invoice date.
- Order number.
- Customer name.
- Billing address.
- Shipping address.
- Mobile number where appropriate.
- Product name.
- SKU.
- HSN code where applicable.
- Quantity.
- Unit price.
- Discount.
- Taxable amount.
- CGST.
- SGST.
- IGST where applicable.
- Shipping charges.
- COD charges.
- Total payable amount.
- Payment method.
- Payment status.
- Transaction reference where appropriate.
- Authorized business information.

Implement configurable tax-inclusive and tax-exclusive pricing.

Determine applicable tax treatment using approved business settings and validated rules.

Do not invent GSTIN or claim GST compliance without the required configuration and review.

Use sequential invoice numbering with database-backed uniqueness.

Prevent duplicate invoice generation.

Preserve historical invoice snapshots.

Do not modify issued invoices silently when product prices or customer details change.

Generate downloadable PDFs.

Use IST for customer-facing invoice and business timestamps while storing canonical timestamps consistently.

---

# 20. PRINTING AND DISPATCH STATION

Build a dedicated Print and Dispatch module.

The administrator should be able to print:

- Customer invoice.
- Shipping label.
- AWB label.
- Packing slip.
- Address label.
- Dispatch manifest where available.
- Order summary.

## Address label

Display:

- Customer name.
- Mobile number where required.
- Complete delivery address.
- Landmark.
- City.
- State.
- Pincode.
- Order number.
- Payment method.
- COD amount if applicable.
- AWB number once assigned.
- Courier name once assigned.
- Genuine provider barcode where supplied.

Never generate a fake courier barcode or AWB.

## Printing formats

Support:

- A4 invoices.
- 4 × 6-inch shipping labels.
- Configurable thermal printer formats.
- Print preview.
- PDF download.
- Individual printing.
- Batch printing.
- Reprinting.

## Automatic physical printing

A hosted browser application cannot reliably print silently to an ordinary USB printer without additional local software.

Implement two modes:

### Standard browser printing

- Automatically generate documents.
- Display print-ready documents.
- Allow browser print dialogs.
- Support manual printing.

### Optional automatic printing agent

Build an optional secure Windows-compatible local printing agent or approved cloud-printing integration.

The local agent should:

- Connect to the backend using device-specific credentials.
- Retrieve authorized print jobs.
- Print to configured local printers.
- Report job status.
- Report printer availability where supported.
- Support retries.
- Prevent duplicate print jobs.
- Allow printer selection.
- Support A4 and thermal label printers.
- Operate with minimal permissions.

Do not expose a publicly accessible unauthenticated printing endpoint.

## Print queue

Create statuses:

- Waiting for invoice.
- Waiting for AWB.
- Ready to print.
- Queued.
- Printing.
- Printed.
- Failed.
- Cancelled.

When an order arrives, automatically generate eligible billing documents.

Print AWB labels only after a genuine AWB and label have been returned by Shiprocket.

Do not mark a job as physically printed unless the available printing system provides appropriate confirmation.

Allow manual reprint with audit history.

---

# 21. LIVE ADMIN DASHBOARD

Create a professional operations dashboard.

Use real database data.

Display:

- Today's orders.
- Today's revenue.
- Total orders.
- Prepaid orders.
- COD orders.
- Pending orders.
- Confirmed orders.
- Orders awaiting shipment.
- Shipped orders.
- Delivered orders.
- Cancelled orders.
- Returns.
- RTO orders.
- Pending COD remittances.
- Pending payment settlements.
- Low-stock products.
- Out-of-stock products.
- Pending print jobs.
- Failed integrations.
- Recent customer activity where appropriate.

## Live synchronization

Use Supabase Realtime or another secure compatible mechanism.

When a customer places an order:

- Admin order list updates automatically.
- Dashboard counters update.
- New-order notification appears.
- Inventory reflects the transaction.
- Billing queue updates.
- Shipment queue updates.
- Print queue updates.

No manual page refresh should be necessary for ordinary updates.

Implement reconnection and data revalidation.

Do not rely exclusively on realtime events; the database remains authoritative.

Provide optional notification sound with administrator-controlled enable/disable settings.

---

# 22. ADMIN ORDER MANAGEMENT

Create:

- Order table.
- Search.
- Date filters.
- Order status filters.
- Payment method filters.
- Payment status filters.
- Shipment filters.
- Courier filters.
- COD remittance filters.
- Customer filters.
- Bulk operations where safe.

Each order detail page must display:

- Order ID.
- Customer information.
- Billing address.
- Delivery address.
- Pincode.
- Product details.
- Quantity.
- Pricing.
- Tax breakdown.
- Discounts.
- Payment method.
- Payment status.
- Payment references.
- Shipping charges.
- Shipment details.
- AWB.
- Courier.
- Tracking history.
- Invoice.
- Print history.
- Internal notes.
- Customer communication history.
- Audit history.

Provide appropriate actions:

- Confirm order.
- Hold order.
- Process order.
- Mark ready for dispatch.
- Create shipment.
- Retry shipment.
- Assign courier where supported.
- Generate label.
- Print invoice.
- Print AWB.
- Cancel order.
- Initiate refund where authorized.
- Initiate return.
- Add internal note.

Validate every state transition on the backend.

Do not allow arbitrary impossible status changes.

---

# 23. INVENTORY MANAGEMENT

Implement:

- Available stock.
- Reserved stock.
- Committed stock.
- Damaged stock where required.
- Returned stock.
- Low-stock alerts.
- Out-of-stock alerts.
- Stock adjustments.
- Stock movement history.
- Inventory audit records.
- Variant-level stock.
- Inventory search.
- Stock exports.

Use database transactions and appropriate concurrency controls.

Prevent overselling when multiple customers purchase simultaneously.

Handle inventory correctly for:

- Successful prepaid orders.
- COD orders.
- Failed payments.
- Expired reservations.
- Cancelled orders.
- Returns.
- RTO.
- Damaged products.

Do not automatically return damaged or uninspected returned products to sellable inventory.

Support optional barcode-based inventory operations where approved.

---

# 24. CUSTOMER MANAGEMENT

Create an administrative customer directory.

Display:

- Customer name.
- Contact information.
- Order history.
- Total order value.
- Prepaid and COD order counts.
- Cancelled orders.
- Return history.
- Customer notes.
- Last order date.

Restrict access to personal customer information.

Provide appropriate data correction, export and deletion workflows subject to legal retention requirements.

Do not expose private customer information publicly.

---

# 25. RETURNS, REFUNDS, CANCELLATIONS AND RTO

Create structured workflows.

## Cancellation

- Validate cancellation eligibility.
- Cancel pending fulfillment where possible.
- Cancel shipment where supported.
- Release or restore inventory appropriately.
- Initiate eligible refunds.
- Record cancellation reason.
- Notify customer.

## Returns

- Customer submits request.
- Select order item.
- Select quantity.
- Provide reason.
- Upload evidence where required.
- Admin reviews request.
- Approve or reject according to approved policy.
- Create reverse shipment where supported.
- Inspect returned product.
- Update inventory.
- Initiate refund or replacement where approved.

## RTO

Track:

- RTO initiation.
- RTO transit.
- RTO delivery.
- RTO charges where available.
- Inventory inspection.
- Restocking decision.
- Financial impact.

Do not treat RTO as an ordinary successful delivery.

---

# 26. FINANCE AND SETTLEMENT RECONCILIATION

Create separate financial ledgers for prepaid and COD orders.

## Prepaid ledger

- Order ID.
- Payment ID.
- Gateway order ID.
- Gross payment.
- Gateway fee where available.
- GST on gateway fee.
- Refund amount.
- Settlement amount.
- Settlement reference.
- Settlement date.
- Settlement status.
- Bank reference where available.

## COD ledger

- Order ID.
- Shipment ID.
- AWB.
- COD collection amount.
- Collection status.
- Freight charges.
- COD collection charges.
- Applicable taxes.
- RTO charges.
- Remittance amount.
- Remittance reference.
- Remittance date.
- Remittance status.
- Bank reference where available.

## Financial accuracy

Do not treat COD as a Razorpay or Cashfree payment.

Standard COD collection is handled through the logistics provider and courier.

Do not assume all Shiprocket expenses are deducted from COD remittance.

Allow separate shipping-wallet expenses and COD remittance records.

Use actual provider data where available.

Provide manual reconciliation and CSV import where provider APIs do not expose required financial information.

## Financial reports

- Gross sales.
- Discounts.
- Net sales.
- Taxes collected.
- Refunds.
- Shipping expenses.
- Gateway expenses.
- COD expenses.
- RTO expenses.
- Outstanding settlements.
- Outstanding COD remittances.
- Estimated contribution after recorded expenses.

Do not call estimated contribution net profit unless all relevant business expenses and cost of goods are included.

---

# 27. PROMOTIONS AND PRICING

Create configurable promotional functionality where included or approved:

- Coupon codes.
- Percentage discounts.
- Fixed discounts.
- Minimum order value.
- Category-specific discounts.
- Product-specific discounts.
- Usage limits.
- Expiry dates.
- Customer eligibility.
- Free shipping rules.
- Promotional banners.

Validate all discounts server-side.

Prevent coupon abuse and invalid discount combinations.

Do not allow discounts to create negative order totals.

---

# 28. CONTENT MANAGEMENT SYSTEM

Allow the admin to manage:

- Homepage banners.
- Hero content.
- Featured categories.
- Featured products.
- Promotional sections.
- Business introduction.
- Contact information.
- FAQ.
- Footer links.
- Social media links.
- Announcement bar.
- Legal pages.
- Shipping policies.
- Return policies.
- Cancellation policies.
- COD policies.
- SEO metadata.

Changes must be saved to the database and reflected on the public website.

Implement appropriate cache invalidation.

Do not save CMS content only in the administrator's browser.

---

# 29. EMAIL AND NOTIFICATION ENGINE

Create a centralized notification service.

Support events:

- New order.
- Prepaid payment confirmation.
- Payment failure where appropriate.
- COD order confirmation.
- Order confirmation.
- Shipment created.
- Order dispatched.
- Out for delivery.
- Delivered.
- Cancelled.
- Return request received.
- Refund initiated.
- Refund completed.
- Low stock.
- Integration failure.
- Print failure.
- Administrative security alert.

Create professional branded email templates.

Use persistent notification jobs.

Track:

- Pending.
- Accepted by provider.
- Delivered where confirmed.
- Failed.
- Retrying.

Do not confuse provider acceptance with actual email delivery.

Implement duplicate-send protection.

Optional SMS and WhatsApp integrations must remain disabled until approved credentials and applicable consent requirements are configured.

---

# 30. ADMIN ROLES AND ACCESS CONTROL

Create role-based access control.

Suggested roles:

## Super Admin

- Complete business access.
- User management.
- Integration settings.
- Financial reports.
- Security settings.
- Audit logs.

## Operations Manager

- Orders.
- Shipping.
- Dispatch.
- Inventory.
- Operational reports.

## Inventory Executive

- Products.
- Stock.
- Stock adjustments.
- Packing operations.

## Billing Executive

- Invoices.
- Billing records.
- Printing.
- Authorized financial operations.

## Customer Support

- Customer orders.
- Tracking.
- Support notes.
- Return requests.

## Dispatch Executive

- Packing.
- AWB.
- Shipping labels.
- Pickup.
- Dispatch status.

Implement only the roles needed for initial operations, with an extensible permission model.

Enforce permissions server-side.

Hiding a frontend button is not authorization.

Record sensitive administrative actions in audit logs.

---

# 31. SECURITY ARCHITECTURE

Implement security from the beginning.

Include:

- Secure authentication.
- Protected admin routes.
- Server-side authorization.
- Role-based access.
- Secure session management.
- Input validation.
- Rate limiting.
- CSRF protection where applicable.
- XSS protection.
- SQL injection prevention.
- Content Security Policy.
- Secure HTTP headers.
- HTTPS.
- Secure cookie configuration.
- Webhook authentication.
- Payment signature verification.
- Idempotency.
- Replay protection where supported.
- Secure file upload validation.
- Storage access policies.
- Private document storage.
- Signed URLs where appropriate.
- Database constraints.
- Least-privilege access.
- Secret management.
- Administrative audit logging.

Never expose the Supabase service-role key to the browser.

Never expose payment or Shiprocket secrets.

Never log passwords, raw payment credentials or unnecessary personal information.

Prevent insecure direct object references.

Customers must only access their own orders and documents.

Implement appropriate login throttling and optional administrator MFA.

Do not claim the platform is unhackable.

---

# 32. DATABASE ARCHITECTURE

Create a normalized, migration-managed PostgreSQL schema.

Include appropriate entities for:

- Users.
- Profiles.
- Roles.
- Permissions.
- User roles.
- Customers.
- Customer addresses.
- Categories.
- Brands.
- Products.
- Product variants.
- Product images.
- Product specifications.
- Inventory.
- Inventory movements.
- Inventory reservations.
- Carts.
- Cart items.
- Orders.
- Order items.
- Order addresses.
- Order status history.
- Payments.
- Payment attempts.
- Payment events.
- Refunds.
- Shipments.
- Shipment events.
- Shipping charges.
- COD collections.
- COD remittances.
- Gateway settlements.
- Invoices.
- Invoice items.
- Credit notes.
- Print devices.
- Print jobs.
- Returns.
- Return items.
- Coupons.
- Coupon usage.
- Notifications.
- Notification templates.
- CMS content.
- Banners.
- Business settings.
- Integration settings.
- Webhook events.
- Background jobs.
- Audit logs.

Use proper foreign keys, uniqueness constraints and indexes.

Use immutable order snapshots for purchased product prices and customer delivery details.

Do not let future product edits change historical orders.

Use soft deletion or appropriate retention policies for business records.

Do not indiscriminately delete invoices or financial records.

---

# 33. SEO AND DIGITAL MARKETING

Implement:

- Server-rendered indexable product pages.
- Dynamic metadata.
- Product-specific page titles.
- Meta descriptions.
- Canonical URLs.
- Open Graph metadata.
- Social sharing images.
- Sitemap.
- Robots configuration.
- Product structured data.
- Breadcrumb structured data.
- Organization structured data using genuine information.
- Product availability metadata.
- Image alt text.
- Clean product URLs.
- Redirect management where appropriate.

## Analytics

Prepare integrations for:

- Google Analytics 4.
- Google Search Console.
- Google Merchant Center.
- Google Ads conversion tracking.
- Meta Pixel where approved.

Track events appropriately:

- Product view.
- Search.
- Add to cart.
- Remove from cart.
- Begin checkout.
- Payment method selection.
- Verified purchase.
- Refund where supported.

Prevent duplicate purchase events.

Do not transmit sensitive customer information to analytics providers.

Implement consent controls where required.

Do not guarantee search rankings or marketing results.

---

# 34. BUSINESS SETTINGS

Create a centralized settings module.

Configurable settings:

- Business name.
- Logo.
- Business address.
- Contact number.
- Support email.
- GSTIN.
- Invoice prefix.
- Invoice numbering.
- Currency.
- Timezone.
- Tax settings.
- Shipping rules.
- Free shipping threshold.
- COD eligibility.
- COD handling fee.
- Maximum COD order value.
- Pickup address.
- Automatic shipment creation.
- Automatic printing.
- Printer configuration.
- Email configuration.
- Order confirmation rules.
- Return policy.
- Cancellation policy.
- Maintenance mode.
- Notification preferences.
- Integration enable/disable settings.

Never expose secret integration credentials through ordinary settings APIs.

Store and manage secrets securely.

---

# 35. INTEGRATION HEALTH CENTRE

Create a dedicated administrator integration status page.

Display:

- Database connection.
- Authentication.
- Storage.
- Realtime.
- Payment gateway.
- Payment webhooks.
- Shiprocket.
- Shipment synchronization.
- Email provider.
- Printing agent.
- Background job processor.
- Scheduled tasks.

Each integration should display:

- Not configured.
- Test mode.
- Connected.
- Degraded.
- Failed.
- Disabled.

Include last successful operation, last failure and safe diagnostic details.

Provide appropriate connection tests.

Do not display raw secrets.

---

# 36. REPORTS AND EXPORTS

Create reports with date-range filters.

Include:

- Sales report.
- Order report.
- Product performance.
- Inventory report.
- Low-stock report.
- Prepaid payment report.
- COD report.
- Settlement report.
- COD remittance report.
- Shipping expense report.
- Returns report.
- RTO report.
- Tax summary.
- Customer order report.
- Dispatch report.
- Print job report.

Support appropriate CSV, XLSX and PDF exports.

Restrict sensitive exports to authorized roles.

Reports must use actual database records.

---

# 37. PERFORMANCE AND ACCESSIBILITY

Optimize:

- Image loading.
- Responsive image sizes.
- Lazy loading.
- Server rendering.
- Appropriate caching.
- Database queries.
- Database indexes.
- Bundle size.
- Font loading.
- Animation performance.
- Mobile network performance.
- Core Web Vitals.

Implement:

- Keyboard navigation.
- Visible focus states.
- Accessible labels.
- Appropriate contrast.
- Reduced-motion support.
- Screen-reader-compatible controls.
- Accessible dialogs.
- Accessible form errors.

Do not sacrifice checkout reliability for visual effects.

---

# 38. ERROR HANDLING AND RECOVERY

Handle:

- Database unavailable.
- Product out of stock.
- Price changed.
- Invalid pincode.
- COD unavailable.
- Payment failed.
- Payment pending.
- Payment succeeded but shipment failed.
- Shiprocket authentication expired.
- Shiprocket rate limit.
- Duplicate webhook.
- Delayed webhook.
- AWB unavailable.
- Printer offline.
- Email failure.
- Storage failure.
- Realtime disconnected.
- Expired session.
- Unauthorized access.

Provide meaningful customer-facing error messages.

Provide technical diagnostics only to authorized administrators.

Implement retries with backoff and maximum attempts.

Use persistent failed-job records.

Do not silently discard failed operations.

---

# 39. TESTING AND QUALITY ASSURANCE

Implement automated and manual testing.

## Unit tests

- Price calculations.
- Tax calculations.
- Discount validation.
- Shipping calculations.
- Order state transitions.
- Inventory reservation logic.
- Payment verification.
- Permission checks.

## Integration tests

- Database transactions.
- Order creation.
- Payment gateway test mode.
- Webhook processing.
- Shiprocket API adapter.
- Notification service.
- Invoice generation.
- Print queue.

## End-to-end tests

- Customer browses products.
- Adds products to cart.
- Updates quantities.
- Opens checkout.
- Enters delivery information.
- Checks pincode.
- Places COD order.
- Completes prepaid test payment.
- Receives order confirmation.
- Admin sees new order.
- Inventory updates.
- Invoice generates.
- Shipment processes.
- AWB appears when returned.
- Print job queues.
- Customer tracks order.
- Admin processes cancellation or return.

Test concurrency, duplicate requests, webhook retries and inventory overselling.

Test desktop, tablet and mobile layouts.

Use Playwright or another suitable testing framework.

Do not claim tests passed unless they were executed successfully.

---

# 40. PRODUCTION DEPLOYMENT

Prepare deployment for Vercel and Supabase.

Include:

- Environment variable validation.
- .env.example without secrets.
- Database migrations.
- Storage bucket configuration.
- Authentication configuration.
- Realtime configuration.
- Production build.
- Webhook URLs.
- Scheduled job configuration.
- Domain configuration.
- HTTPS.
- Monitoring.
- Backup strategy.
- Recovery instructions.
- Rollback strategy.

Do not use Railway.

Do not expose .env files in GitHub.

Provide Windows CMD-compatible setup commands.

Do not unnecessarily replace existing environment variable names.

---

# 41. RECOMMENDED PROJECT STRUCTURE

Use a clean modular structure similar to:

pratap-tools/
  src/
    app/
      (storefront)/
      (customer)/
      admin/
      api/
    components/
      storefront/
      checkout/
      admin/
      animations/
      ui/
    features/
      products/
      cart/
      checkout/
      orders/
      payments/
      shipping/
      inventory/
      billing/
      printing/
      finance/
      customers/
      returns/
      notifications/
      analytics/
    server/
      auth/
      db/
      services/
      jobs/
      security/
      integrations/
    lib/
    hooks/
    types/
    styles/
  drizzle/
  public/
    branding/
    images/
  tests/
  scripts/
  docs/
  print-agent/
  .env.example
  README.md
  package.json

Adjust the structure to fit the actual implementation.

Do not create unnecessary empty modules just to imitate a large architecture.

---

# 42. DEVELOPMENT DOCUMENTATION

Maintain comprehensive documentation throughout development.

Create:

- README.md
- ARCHITECTURE.md
- DATABASE_SCHEMA.md
- API_DOCUMENTATION.md
- INTEGRATIONS.md
- PAYMENT_WORKFLOW.md
- SHIPROCKET_SETUP.md
- PRINTING_SETUP.md
- SECURITY.md
- DEPLOYMENT.md
- ADMIN_USER_GUIDE.md
- CLIENT_HANDOVER.md
- TESTING.md
- CHANGELOG.md
- DEVELOPMENT_STATUS.md
- FUTURE_SCOPE.md

The README must include:

- Project overview.
- Technology stack.
- File structure.
- Installation instructions.
- Windows CMD commands.
- Environment variables.
- Database setup.
- Development server setup.
- Deployment instructions.
- Admin setup.
- Completed features.
- Pending features.
- Required credentials.
- Integration limitations.
- Known issues.
- Future enhancements.

Never label unfinished functionality as completed.

---

# 43. DEVELOPMENT EXECUTION PHASES

## Phase 1 — Foundation

- Inspect existing files if supplied.
- Establish architecture.
- Configure Next.js.
- Configure TypeScript.
- Configure database.
- Create migrations.
- Establish authentication.
- Create design system.
- Integrate branding.
- Build storefront foundation.

## Phase 2 — Storefront

- Homepage.
- Product catalogue.
- Categories.
- Search.
- Product details.
- Cart.
- Guest checkout.
- Customer account.
- Responsive design.
- Logo animation.

## Phase 3 — Admin and inventory

- Admin authentication.
- Product management.
- Inventory.
- Order management.
- Customer management.
- CMS.
- Live synchronization.

## Phase 4 — Payments

- Gateway adapter.
- Payment order creation.
- Secure checkout.
- Webhooks.
- Payment verification.
- COD workflow.
- Payment retry handling.

## Phase 5 — Logistics

- Shiprocket integration.
- Serviceability.
- Shipment creation.
- AWB.
- Shipping labels.
- Pickup.
- Tracking.
- RTO handling.

## Phase 6 — Billing and dispatch

- Invoice generation.
- Packing slips.
- Address labels.
- Print queue.
- Dispatch dashboard.
- Optional local printing agent.

## Phase 7 — Finance and operations

- Settlement reconciliation.
- COD remittance.
- Reports.
- Returns.
- Refunds.
- Notification engine.
- Integration monitoring.

## Phase 8 — Quality and deployment

- Security review.
- Responsive testing.
- Automated testing.
- Performance optimization.
- SEO.
- Deployment.
- Production verification.
- Documentation.
- Client handover.

Implement substantial working functionality in every phase.

Do not spend the entire development session only planning.

---

# 44. FUTURE EXPANSION

Prepare the architecture for future optional modules:

- Flutter customer application.
- Flutter administrator application.
- B2B wholesale portal.
- Dealer and distributor accounts.
- Quantity-based wholesale pricing.
- Bulk order enquiries.
- Request for quotation.
- Multi-warehouse inventory.
- Barcode scanning.
- Purchase orders.
- Supplier management.
- Marketplace integrations.
- Flipkart integration.
- Amazon integration.
- Accounting software integration.
- Tally integration.
- WhatsApp commerce.
- AI-powered product search.
- AI customer support.
- Demand forecasting.
- Advanced customer segmentation.
- Loyalty programme.
- Abandoned cart recovery.
- Advanced fraud prevention.

These are future enhancements, not automatically part of the approved ₹35,000 commercial scope.

Do not activate paid services or expand the agreed client deliverables without approval.

---

# 45. FINAL ACCEPTANCE CRITERIA

The core platform is considered ready for production only when:

- Customers can open the website.
- Customers can browse real products.
- Customers can add products to cart.
- Cart quantities update correctly.
- Customers can enter delivery details.
- Pincode serviceability is validated.
- Customers can choose COD or prepaid payment.
- Verified prepaid payments create confirmed orders.
- Valid COD orders are saved correctly.
- Admin receives live order updates.
- Inventory updates safely.
- Billing documents generate correctly.
- Shiprocket creates eligible shipments.
- Genuine AWB information is stored.
- Shipping labels can be retrieved.
- Documents can be printed.
- Customers can track their orders.
- Admin can manage orders and inventory.
- Financial records distinguish prepaid and COD.
- Authentication and permissions work.
- No secret credentials are exposed.
- No production functionality depends on dummy data.
- Required tests pass.
- Production build succeeds.
- Documentation is complete.

If external credentials or client business information are missing, identify the affected acceptance criteria as blocked rather than falsely marking them complete.

---

# 46. HOW YOU MUST WORK WITH ME

I want actual development, not repeated theoretical explanations.

If working in VS Code, Codex or an environment with repository access:

- Inspect the existing project.
- Modify actual files.
- Install appropriate dependencies.
- Run migrations only when authorized.
- Execute linting.
- Execute TypeScript checks.
- Execute tests.
- Execute production builds.
- Fix discovered errors.
- Preserve existing working features.

If working in a chat environment that supports file generation:

- Generate complete project files.
- Provide downloadable ZIP packages.
- Preserve the root folder structure.
- Make update ZIPs extractable directly into the existing project root.
- Include complete changed files rather than disconnected snippets.
- Do not include node_modules, secrets or unnecessary build artifacts.
- Include migration files and setup instructions.

After each development phase, provide:

1. Features implemented.
2. Files created or modified.
3. Database changes.
4. Integrations completed.
5. Integrations awaiting credentials.
6. Tests actually executed.
7. Errors identified and fixed.
8. Remaining issues.
9. Windows CMD commands required.
10. Next development phase.

Do not claim background work will continue after your response.

Do not pretend to have created files that do not exist.

Do not repeatedly restart the project from scratch.

Maintain continuity and build on previous phases.

---

# FINAL EXECUTION COMMAND

Begin development of the Pratap Tools e-commerce platform now.

First inspect all supplied project files, approved documentation and branding assets.

If no project exists, initialize a clean production-oriented project.

Create the architecture, database schema, design system, storefront foundation, administrative foundation and necessary supporting services.

Proceed with actual implementation.

Make the platform visually premium, commercially functional, secure, responsive, scalable and fully interconnected.

Prioritize the complete customer-to-order-to-payment-to-invoice-to-shipment-to-dispatch workflow.

Do not stop after generating a plan.

Start building.