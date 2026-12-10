# PRATAP TOOLS & ABRASIVES
## Master Development Continuation — Admin Automation, Catalogue Integration & Live Deployment

**Development company:** Bharat Infotechs  
**Project:** Pratap Tools & Abrasives E-Commerce Platform  
**Priority:** Production readiness  
**Target:** Live client preview by 12–13 December 2026

## 1. Mandatory development instructions

Continue development from the latest existing project source.

- Do not rebuild the project from scratch.
- Inspect every existing module, integration, database migration and API.
- Preserve all working functionalities.
- Preserve the existing `.env.local` and Supabase database.
- Do not reset the database or rerun previously applied migrations unnecessarily.
- Do not introduce demo routes, fake transactions or artificial analytics.
- Resolve existing TypeScript, dependency, build and runtime errors.
- Deliver a single cumulative master ZIP, ready to extract into the existing project root.
- Maintain Windows CMD compatibility.
- Do not mark integrations as completed without verification.

## 2. Updated client catalogue classifications

The client has officially clarified the following catalogue classifications:

1. Eastman
2. Turtle
3. Eibenstock
4. Bosch
5. Makita
6. Endico
7. Stellar

Maintain INGCO as an independent brand pending catalogue confirmation.

Update the existing master catalogue instead of creating another disconnected catalogue.

Map previously unidentified products to their confirmed brands using their original source catalogues.

Implement:

- Brand-wise classification.
- Category-wise classification.
- Subcategory mapping.
- Model number normalization.
- Duplicate detection.
- Product variant identification.
- SKU preservation.
- Catalogue source references.
- Product approval workflow.
- Missing information detection.

Do not automatically publish every catalogue product.

The client will confirm which products are intended for online sales, along with their photographs, MRP, selling prices and available stock.

## 3. Master catalogue management

Create a dedicated catalogue management workspace inside the admin panel.

Provide the following tabs:

- All Catalogue Products
- Pending Information
- Ready for Listing
- Approved Products
- Published Products
- Unpublished Products
- Duplicate Review
- Brand Management
- Category Management
- Bulk Import
- Bulk Export

Each product should have a completeness indicator covering:

- Product name
- Brand
- Model number
- Category
- Description
- Specifications
- Images
- HSN
- GST rate
- Purchase cost
- MRP
- Offline selling price
- Online selling price
- Stock quantity
- Package dimensions
- Package weight

Allow the owner to review and approve products individually or in bulk.

## 4. Simplified product entry system

Make product entry extremely simple for the owner and operational staff.

Create two separate workflows:

### Add New Product

Used when introducing a new model or product.

### Receive Existing Stock

Used when replenishing an existing product.

Do not require individual accession numbers for identical products.

For example, receiving 100 identical Bosch grinders should create a stock lot of 100 units, not 100 separate product records.

Maintain:

- Product SKU
- Stock lot reference
- Supplier
- Purchase date
- Purchase cost
- Quantity received
- HSN classification
- GST rate
- Remaining quantity

Use the approved product HSN as the default during replenishment and request confirmation where necessary.

HSN must represent the product classification, not an individual stock lot identifier.

## 5. Complete pricing engine

Implement independent pricing fields for:

- Purchase cost
- MRP
- Offline retail selling price
- Online selling price
- GST rate
- GST-inclusive or exclusive pricing
- Promotional discount
- Delivery charges
- COD charges, where applicable

Example:

- Purchase cost: ₹80
- Offline selling price: ₹100
- Online selling price: ₹110

Provide live calculations for:

- Taxable value
- GST amount
- Customer payable product price
- Gross margin
- Payment processing expenses
- Logistics expenses
- Estimated contribution margin

Keep delivery collections separate from product revenue.

Purchase costs and profit margins must only be visible to authorized owner accounts.

Ensure applicable MRP and tax requirements are respected.

## 6. Premium storefront redevelopment

The previous storefront previews were structural references, not the final approved interface.

Maintain the client's requested white, blue and red colour combination while significantly improving the overall visual experience.

Implement:

- Premium industrial design language.
- Cinematic homepage hero.
- High-quality power tool photography.
- Professional typography.
- Product-focused layouts.
- Responsive navigation.
- Desktop mega menu.
- Mobile hamburger navigation.
- Nested categories and subcategories.
- Brand-specific landing pages.
- Category-specific landing pages.
- Product comparison.
- Advanced search.
- Search suggestions.
- Wishlist.
- Product recommendations.
- Recently viewed products.
- Fly-to-cart animations.
- Smooth page transitions.
- Skeleton loaders.
- Responsive product grids.
- Premium checkout experience.

Avoid generic dashboard-style blocks on the customer storefront.

Use genuine industrial imagery appropriate to the products.

## 7. Higgsfield creative asset integration

Use available Higgsfield creative capabilities for promotional assets where appropriate.

Prepare:

- Industrial hero banners.
- Power tool promotional creatives.
- Brand collection banners.
- Category-specific artwork.
- Workshop and manufacturing visuals.
- Professional product photography compositions.
- Seasonal campaign banners.
- Logo reveal concepts.

Do not generate misleading product specifications, inaccurate model photographs or unauthorized brand partnership claims.

Actual product listings must use verified product imagery.

Optimize all assets for web and mobile performance.

## 8. Promotional banner management

Create a complete CMS inside the owner admin panel.

Allow the owner to:

- Upload homepage banners.
- Create promotional campaigns.
- Select desktop and mobile banner images.
- Set campaign start and end dates.
- Link banners to products, brands or categories.
- Enable and disable campaigns.
- Rearrange banners.
- Preview changes.
- Schedule publication.

Changes should reflect on the customer storefront without requiring a new deployment.

## 9. Admin panel redevelopment

Create a premium operational dashboard with genuine database-backed information.

Include:

- Today's orders
- Pending payments
- Confirmed orders
- Packing queue
- Dispatch queue
- Active shipments
- Delivered orders
- Cancelled orders
- Returns
- Refunds
- Low-stock products
- Out-of-stock products
- Pending catalogue approvals
- Sales revenue
- Outstanding COD remittances
- Pending payment settlements
- Failed automation jobs

Every dashboard card must link to its corresponding operational module.

Do not display fabricated revenue, orders or stock values.

## 10. User roles and permissions

Maintain only the two required operational roles.

### Owner

Complete platform access, including financial information, settings, product approvals, employees, integrations and reports.

### PackerDispatchStock

Combined operational role with access to:

- Stock management
- Inventory receiving
- Order packing
- Dispatch preparation
- Shipping labels
- Invoice printing
- Shipment tracking
- Operational order updates

Restrict financial margins, purchase costs, payment credentials and sensitive administrative settings.

Enforce permissions at both API and database levels.

## 11. Automated order lifecycle

Implement a complete order processing workflow:

Customer places order → Payment verification or COD confirmation → Inventory reservation → Order confirmation → Packing queue → Package measurement → Shipment creation → AWB assignment → Shipping label generation → Invoice generation at the appropriate billing stage → Pickup → Dispatch → Delivery → Settlement reconciliation.

Include exception handling for:

- Payment failures
- Duplicate payments
- Inventory shortages
- Shipment creation failures
- Courier unavailability
- Cancellation
- Failed delivery
- NDR
- RTO
- Returns
- Refunds

Use durable background jobs, retries and idempotency.

## 12. Cashfree payment integration

Review the current payment architecture and verify compatibility with official Cashfree documentation.

Implement or complete:

- Secure order creation.
- Server-side amount calculation.
- Payment session creation.
- Payment status verification.
- Webhook signature validation.
- Duplicate webhook protection.
- Payment recovery.
- Failed payment handling.
- Refund processing.
- Settlement reconciliation.
- Transaction reporting.

Preserve existing Razorpay compatibility if already implemented.

Do not silently switch payment providers.

Never expose secret API credentials to the frontend.

Do not process actual live payments without authorization.

## 13. Shiprocket logistics integration

Shiprocket remains the client's preferred logistics provider.

Complete and verify:

- Pincode serviceability.
- COD availability.
- Shipping rate calculation.
- Courier selection.
- Shipment creation.
- AWB assignment.
- Shipping label generation.
- Pickup scheduling.
- Manifest generation.
- Shipment tracking.
- Delivery status synchronization.
- NDR management.
- RTO tracking.
- Reverse logistics.
- COD remittance reconciliation.
- Freight charge reconciliation.

Use actual package dimensions and weight.

Prevent duplicate shipments and duplicate AWB requests.

Provide an integration health dashboard showing actual provider responses and last successful synchronization.

## 14. GST billing automation

Implement a production-ready GST billing engine.

Include:

- Sequential invoice numbering.
- Financial year handling.
- GSTIN validation.
- Optional customer GSTIN at checkout.
- B2B and B2C invoice handling.
- HSN-wise taxation.
- CGST, SGST and IGST calculations.
- Taxable value calculation.
- Discount allocation.
- Shipping and additional charge tax treatment.
- Invoice PDF generation.
- Invoice email delivery.
- Credit notes.
- Refund records.
- Invoice download and reprinting.

Preserve historical invoice values even if product prices or tax settings change later.

Do not generate duplicate statutory invoices.

Verify applicable GST requirements before production activation.

## 15. Printer and billing machine configuration

Create a dedicated Printer & Billing Devices section.

Support configurable printer profiles for:

- A4 invoice printers.
- 58mm thermal printers.
- 80mm thermal printers.
- 4×6 shipping label printers.
- USB printers.
- Network printers.
- Other interfaces supported by the selected hardware.

Allow configuration of:

- Manufacturer
- Model
- Connection type
- Paper size
- Default printer
- Print quantity
- Automatic printing preferences
- Test print
- Device status

Prepare a secure Windows-compatible local printing agent architecture where required.

Do not claim direct USB printing from a cloud-hosted application without the necessary local integration.

The client will provide the actual printer model later.

## 16. Automated owner notifications

Use the existing Brevo integration for genuine transactional notifications.

Notify the owner regarding:

- New orders
- Successful payments
- Failed payments
- COD orders
- Packing requirements
- Dispatch requirements
- Shipment delays
- Delivered orders
- Cancellations
- Refunds
- Returns
- RTO
- Low stock
- Out of stock
- Stock replenishment
- Failed integrations
- Failed automation jobs
- Settlement discrepancies

Implement configurable notification preferences, durable delivery queues and retry protection.

## 17. Hourly inventory reminders

Provide configurable stock thresholds.

Example:

- 20 units: Low-stock warning
- 10 units: Critical-stock warning
- 0 units: Out-of-stock warning

Allow product-specific thresholds.

Send consolidated hourly reminders for unresolved stock alerts until the stock is replenished or the alert is resolved.

Avoid duplicate notifications and unnecessary email flooding.

Use a reliable server-side scheduler compatible with the actual hosting plan.

Do not use browser timers for production automation.

## 18. Financial analytics and reconciliation

Create independent financial reporting for:

- Online product revenue
- Offline sales, if approved and implemented
- Product purchase costs
- GST collected
- Discounts
- Shipping collections
- Logistics expenses
- Payment gateway charges
- COD charges
- Refunds
- RTO expenses
- Gross profit
- Contribution margin
- Outstanding settlements
- COD remittances

Separate prepaid payment gateway settlements from Shiprocket COD remittances.

Allow date-wise, brand-wise, category-wise and product-wise reporting.

Provide Excel and CSV exports.

Use actual transactional data rather than estimated or decorative values.

## 19. Real-time platform synchronization

Ensure the customer storefront, admin panel and operational dashboard use the same authoritative database.

Implement reliable synchronization for:

- Product availability
- Inventory quantities
- Pricing
- Promotional banners
- Order status
- Payment status
- Shipment tracking
- Notifications
- Catalogue approvals

Use existing Supabase Realtime functionality where appropriate.

Implement fallback refetching and reconnection handling.

Prevent overselling through atomic inventory reservations and database transactions.

## 20. Live client preview preparation

Prepare two separate access points:

### Customer storefront

A responsive working preview showing the final design direction, navigation, confirmed brands, categories and approved products.

### Owner admin panel

A secure operational preview showing actual implemented catalogue, inventory, order management, automation and configuration modules.

Protect the admin panel with authentication.

Prevent search engine indexing of private preview deployments.

Keep unverified payment and logistics integrations in safe test mode.

Clearly distinguish a working preview from a fully commissioned production platform.

Do not expose administrative credentials publicly.

## 21. Testing and quality assurance

Before deployment, perform:

- Dependency compatibility checks.
- TypeScript validation.
- Production build testing.
- Database schema verification.
- Authentication testing.
- Role permission testing.
- Product import testing.
- Inventory reservation testing.
- Concurrent checkout testing.
- Payment webhook testing.
- Shipping integration testing.
- GST calculation testing.
- Invoice PDF testing.
- Email delivery testing.
- Automation retry testing.
- Desktop responsiveness.
- Mobile responsiveness.
- Performance and security checks.

Report every failed test and unresolved dependency.

Do not claim that tests passed unless they were actually executed.

## 22. Final delivery requirements

Provide:

1. Complete cumulative master project ZIP.
2. Updated database migrations, only where necessary.
3. Updated master catalogue with confirmed brand mappings.
4. Customer storefront deployment URL.
5. Secure admin panel deployment URL.
6. Desktop and mobile screenshots.
7. Integration verification report.
8. Testing report.
9. Remaining client requirements.
10. Production activation checklist.
11. Windows CMD-compatible update instructions.

Preserve the existing environment configuration and live database.

## Final instruction

Do not stop after producing another development plan.

Inspect the existing codebase, implement the modules, resolve compatibility issues, run available tests and prepare the actual project for deployment.

Prioritize genuine functionality over decorative interfaces.

Continue until the storefront and admin panel are suitable for a client-facing working preview, with all outstanding production dependencies explicitly documented.

Do not provide another partial patch. Deliver one complete cumulative master project.
