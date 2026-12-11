# PRATAP TOOLS — FINAL INTEGRATION, STOREFRONT CORRECTION & PRODUCTION READINESS

**Development company:** Bharat Infotechs  
**Project:** New Pratap Tools & Abrasive  
**Approved production domain:** newprataptools.com  
**Existing project:** C:\CURRENT-PROJECTS\pratap-ecom  
**Mandatory design reference:** aprooved.png  
**Development approach:** Continue existing implementation.

---

## 01. CURRENT PROJECT CHECKPOINT

Continue development from the existing 487-file master project.

The previous development report stated:

- 252 automated tests passed.
- 208 TypeScript source files.
- 18 isolated responsive layout checks passed.
- 47 database migrations.
- 169 private catalogue candidates.
- Seven confirmed catalogue brands.
- Existing commercial and operational integrations retained.

The user has successfully applied migrations 038 through 047.

The database is currently at migration version 047.

A TypeScript error in src/app/admin/taxonomy/page.tsx was identified involving Supabase insert payload inference between shop_brands and shop_categories.

The proposed correction separates brand and category database operations into independently typed branches.

The local application is now running at localhost:3000.

Inspect the current source code to verify these statements before proceeding. Do not assume that every previously reported integration is fully functional.

---

## 02. NON-NEGOTIABLE PROJECT PROTECTION

Do not:

- Create a new project.
- Rebuild the existing backend unnecessarily.
- Reset the database.
- Modify existing applied migrations.
- Overwrite .env.local.
- Remove existing SSL certificates.
- Remove private merchant configuration.
- Recreate the administrator.
- Delete existing catalogue records.
- Replace existing product SKUs.
- Remove functional integrations.
- Introduce demo routes.
- Insert synthetic records into the live database.
- Disable TypeScript validation to hide errors.
- Expose credentials in frontend code or GitHub.

Use additive migrations starting from 048 only if required.

Preserve the existing Windows CMD development workflow.

---

## 03. CORRECT THE CURRENT STOREFRONT

The latest localhost screenshot shows that the storefront structure exists, but the approved visual quality has not yet been achieved.

The screenshot was captured at reduced browser zoom. Therefore, first inspect the application at 100% zoom before modifying container widths.

Compare the actual rendered storefront against aprooved.png.

Correct:

- Excessive empty horizontal space.
- Incorrect maximum container width.
- Header and content width inconsistency.
- Hero banner proportions.
- Navigation alignment.
- Section spacing.
- Product card proportions.
- Category card proportions.
- Typography hierarchy.
- Promotional banner placement.
- Product image sizing.
- Brand navigation presentation.
- Mobile and tablet layouts.

Use a consistent responsive container architecture.

The header, hero, promotional sections and product shelves must appear visually coordinated.

Do not arbitrarily enlarge everything.

Do not use the entire reference screenshot as a background.

Reproduce the approved reference through actual components.

---

## 04. CREATE ORIGINAL HD STOREFRONT ASSETS

The existing storefront contains limited-resolution artwork extracted from the approved reference.

Replace these with original high-resolution, domain-relevant artwork.

Create or source authorized assets for:

### Hero campaigns

1. Professional power tools collection.
2. Industrial grinding and cutting collection.
3. Professional tool combinations.
4. Workshop essentials.
5. Abrasives collection.
6. Cordless power tools.
7. New product arrivals.
8. Seasonal offers.

### Category artwork

Create unique photographs for every actual category:

- Drills.
- Rotary hammers.
- Demolition hammers.
- Grinders.
- Cutters.
- Saws.
- Abrasives.
- Hand tools.
- Tool accessories.
- Safety equipment.
- Tool kits.

Do not reuse the same drill photograph for drills, hammers and saws.

Do not reuse the same abrasive photograph for unrelated product categories.

### Promotional artwork

Create premium banners for:

- Combo Deals.
- Top Picks.
- Professional Collections.
- Workshop Essentials.
- Brand-specific campaigns.
- Flash Sales.
- New Arrivals.

Use professional industrial photography, realistic tools, cinematic lighting and approved brand colours.

Provide separate desktop and mobile artwork.

Use generated images only for appropriate editorial campaigns. Actual product SKU photographs must accurately represent the product.

If original assets cannot be generated or sourced using available tools, report the missing assets rather than claiming they have been created.

---

## 05. APPROVED HOMEPAGE STRUCTURE

Maintain the exact approved section sequence:

1. Dark navy utility bar.
2. Main logo and search header.
3. Category navigation.
4. Cinematic hero carousel.
5. Trust and service strip.
6. Genuine live purchase activity.
7. Shop by Categories.
8. Top Picks for Professionals.
9. Cinematic Combo Deals banner.
10. Best Sellers.
11. New Arrivals.
12. Shop by Brand.
13. Recommended for You.
14. Flash Sales.
15. Frequently Bought Together.
16. Recently Viewed.
17. Additional promotional campaigns.
18. Business support.
19. Premium footer.

The storefront should feel like a premium fashion marketplace adapted to professional tools and abrasives.

Do not make it look like a generic industrial company portfolio.

Do not make it look like an administrative dashboard.

---

## 06. PRODUCT MERCHANDISING

Implement visually rich product shelves.

Each product card should contain:

- Accurate high-resolution product image.
- Brand.
- Product name.
- Model number.
- Important specifications.
- Selling price.
- MRP.
- Genuine discount.
- Genuine ratings where available.
- Wishlist action.
- Add-to-cart action.
- Stock availability.
- Applicable merchandising badge.

Support horizontal carousels, responsive grids and animated product discovery.

Preserve the private catalogue approval workflow.

Do not publish the 169 catalogue candidates without owner approval.

For visual testing, use isolated fixtures outside the production database.

When no products are published, provide an attractive and meaningful empty state rather than multiple visually unattractive empty bars.

---

## 07. BRAND PRESENTATION

Replace the current text-only brand strip with actual approved manufacturer logos.

Inspect the catalogue and taxonomy for discrepancies.

Confirmed catalogue brands include:

- Bosch.
- Makita.
- Eastman.
- Turtle.
- Eibenstock.
- Endico.
- Stellar.

The latest storefront screenshot also displays INGCO.

Verify whether INGCO is an approved brand, a placeholder taxonomy record or an imported catalogue brand.

Do not delete existing records without authorization.

Only publicly display brands that meet the approved publication rules.

Implement independent brand landing pages, brand-specific campaigns and product collections.

---

## 08. HIGH-INTENSITY CINEMATIC ANIMATIONS

Preserve the approved animation direction:

- High-intensity animations.
- Red and electric-blue glowing effects.
- Combined cinematic splash screen.
- Cinematic animated hero banners.

### Opening splash

Improve the existing logo assembly with:

- Actual company logo fragments.
- Industrial sparks.
- Red energy particles.
- Electric-blue energy particles.
- Rotating energy rings.
- Metallic light sweep.
- Final assembled logo.
- Smooth transition into the homepage.

Maintain skip functionality and session-based playback.

### Glowing rings

Implement or improve:

- Cart confirmation rings.
- Live activity rings.
- Featured product rings.
- Wishlist confirmation.
- Selected category highlights.
- Order confirmation effects.
- Order tracking milestones.

### Glowing alerts

Implement:

- Genuine flash-sale alerts.
- Back-in-stock alerts.
- Cart updates.
- Genuine limited-stock alerts.
- Payment confirmation.
- Promotional notifications.

### Glowing lines

Implement:

- Animated navigation underline.
- Travelling energy lines.
- Section heading accents.
- Promotional banner border highlights.
- Search focus effects.
- Checkout progress.
- Shipment tracking progress.
- Footer accents.

### Additional interactions

- Fly-to-cart animation.
- Product image magnification.
- Category image zoom.
- Premium hover effects.
- Animated wishlist.
- Smooth page transitions.
- Skeleton loaders.
- Cinematic carousel transitions.
- Animated mobile navigation.
- Product gallery transitions.

Use CSS, SVG and existing animation libraries where appropriate.

Avoid excessive permanent glow around every component.

Maintain reduced-motion accessibility, mobile performance and safe non-strobing effects.

---

## 09. COMPLETE TRANSACTIONAL COMBO DEALS

The previous implementation contains a combo enquiry banner.

Convert this into a genuine transactional bundle engine while retaining enquiry functionality for custom requirements.

Implement:

- Bundle creation from existing products.
- Bundle quantities.
- Bundle pricing.
- Individual product price comparison.
- Actual savings.
- GST calculation.
- Component inventory availability.
- Atomic stock reservations.
- Bundle cart integration.
- Bundle checkout.
- Invoice item breakdown.
- Partial cancellation handling.
- Returns and refunds.
- Bundle-specific campaigns.

Prevent incompatible combinations and overselling.

The owner must manage bundles through the admin panel.

---

## 10. COMPLETE FLASH SALES AND PROMOTIONS

Implement a server-authoritative promotional pricing engine.

Support:

- Product discounts.
- Category discounts.
- Brand discounts.
- Percentage discounts.
- Fixed discounts.
- Coupon codes.
- Quantity-based offers.
- Bundle discounts.
- Scheduled flash sales.
- Minimum order requirements.
- Usage limits.
- Customer eligibility.
- Discount stacking rules.

Use IST for campaign scheduling.

Countdowns must reflect actual server-authoritative expiry.

Ensure checkout totals, invoices, refunds and financial reporting use the same validated promotional calculations.

Never display fabricated discounts or reset countdowns artificially.

---

## 11. COMPLETE THE NATIVE RECOMMENDATION ENGINE

Preserve existing category, brand, price-range, popularity and recently viewed recommendation logic.

Complete:

- Frequently Bought Together.
- Genuine co-purchase analysis.
- Compatible accessories.
- Alternative products.
- Similar specifications.
- Personalized recommendations.
- Back-in-stock recommendations.
- Trending products.
- Product comparison suggestions.

Use structured compatibility rules for technical products.

For example, grinder accessories must match applicable diameter, mounting and operating specifications.

Do not recommend unsafe or incompatible accessories.

Provide cold-start recommendations using approved editorial selections and product relevance.

Do not require a paid AI recommendation service.

---

## 12. GENUINE LIVE PURCHASE NOTIFICATIONS

Preserve the existing privacy-conscious purchase activity engine.

The current reported implementation requires:

- Three distinct eligible delivered orders for a product on the same day.
- A minimum two-hour display delay.
- Exclusion of failed prepaid payments.
- Exclusion of applicable returned items.
- No customer-identifying information.

Verify the actual implementation.

Connect eligible activity to a secure public-facing event stream.

Use animated red LIVE NOW indicators, glowing rings and horizontal transitions.

The activity must remain hidden when genuine eligible data is unavailable.

Do not generate fake purchases.

Allow the owner to configure visibility and safe display frequency.

---

## 13. COMPLETE THE STOREFRONT CMS

Preserve and extend existing admin workspaces:

- /admin/marketplace
- /admin/campaigns
- /admin/content
- /admin/taxonomy
- /admin/catalogue
- /admin/catalogue/handover

Create a coordinated Marketplace Studio that allows the owner to manage:

- Homepage section ordering.
- Section visibility.
- Section titles.
- Hero artwork.
- Promotional banners.
- Desktop and mobile assets.
- Category images.
- Brand logos.
- Featured products.
- Top Picks.
- Combo deals.
- Flash sales.
- Recommendations.
- Live activity.
- Animation intensity.
- Glow intensity.
- Splash screen.
- Hero transition settings.
- Campaign scheduling.

Complete the pending CMS version history and restoration functionality.

Support draft, preview, publish, schedule, unpublish and rollback.

Store all authoritative content in Supabase.

Changes must appear across customer devices without redeployment.

---

## 14. SUPABASE LIVE SYNCHRONIZATION

Audit the entire database and API architecture.

Verify cross-device synchronization for:

- Product publication.
- Product pricing.
- Stock availability.
- Category updates.
- Brand updates.
- Banners.
- Promotions.
- Combos.
- Orders.
- Payment status.
- Packing status.
- Shipment status.
- Customer notifications.
- Storefront settings.

Use secure Realtime subscriptions, cache invalidation and reconnection handling.

Prevent private operational and financial data from reaching public clients.

Review RLS policies and service-role usage.

Never expose service-role credentials in the browser.

Do not use browser local storage as the authoritative database.

Test updates using two independent browser sessions.

---

## 15. CATALOGUE AND INVENTORY INTEGRATION

Preserve the existing catalogue candidates and source provenance.

Ensure the owner can enter product-specific details directly through the admin panel:

- Product model.
- SKU.
- Product images.
- Purchase cost.
- Selling price.
- MRP.
- GST rate.
- HSN.
- Available stock.
- Warranty.
- Dimensions.
- Package weight.
- Specifications.
- Publication status.

Preserve FIFO stock lots and inventory reservation logic.

Verify:

- Stock receiving.
- Stock adjustments.
- Purchase cost history.
- Reserved stock.
- Available stock.
- Low-stock alerts.
- Damaged stock.
- Returned stock.
- Concurrent checkout protection.

Do not request another product spreadsheet merely to complete development.

The owner must approve actual commercial information before product publication.

---

## 16. CASHFREE PAYMENT INTEGRATION

Cashfree is the intended prepaid payment provider.

Preserve existing Razorpay and other provider abstractions.

Verify:

- Sandbox payment creation.
- Payment session generation.
- Checkout integration.
- Payment verification.
- Webhook signature validation.
- Duplicate webhook protection.
- Payment failure recovery.
- Inventory reservation expiry.
- Refund processing.
- Settlement records.
- Bank reconciliation.

Never trust frontend payment callbacks alone.

Prepare production configuration for newprataptools.com.

Use the existing authorized merchant configuration.

Do not create real payment transactions without explicit authorization.

If merchant activation is pending, complete sandbox verification and document the remaining activation requirements.

---

## 17. COD AND SHIPROCKET INTEGRATION

Complete the COD and prepaid shipping lifecycle.

Verify:

- Pincode serviceability.
- COD eligibility.
- Courier availability.
- Shipping estimates.
- Package measurements.
- Actual weight.
- Volumetric weight.
- Courier selection.
- Shipment creation.
- Genuine AWB assignment.
- Original provider shipping label.
- Pickup scheduling.
- Tracking synchronization.
- Delivery status.
- Return shipments.
- COD remittance tracking.

Maintain separate settlement flows:

Prepaid orders: payment gateway to merchant bank.

COD orders: courier or logistics provider to merchant bank.

Do not route COD remittances through the prepaid payment gateway.

Prevent duplicate shipment creation.

Never generate fake AWB numbers or tracking events.

---

## 18. GST BILLING AND UNIVERSAL PRINT CENTRE

Preserve the existing billing and printing architecture.

The client's initial hardware budget supports only one dedicated 4×6-inch adhesive AWB label printer.

The default workflow must therefore support:

- Digital GST invoice generation.
- Invoice PDF download.
- Invoice delivery through email.
- Original Shiprocket AWB label retrieval.
- Automatic or operator-triggered AWB printing.
- Manual PDF printing fallback.

Keep optional compatibility for:

- A4 printers.
- A5 printers.
- 58mm thermal printers.
- 80mm thermal printers.
- 4×6-inch label printers.
- 100×150mm label printers.
- Custom paper dimensions.
- Multiple printer configurations.

Verify the Windows local printing agent.

Support compatible USB, LAN, Wi-Fi, shared Windows printers and other supported connections.

Use appropriate PDF, ESC/POS, ZPL and TSPL adapters.

Verify:

- Printer registration.
- Document routing.
- Print queue.
- Retry logic.
- Duplicate safeguards.
- Test print.
- Reprinting permissions.
- Printer offline recovery.

Physical printer compatibility remains unverified until the actual printer manufacturer and model are available.

---

## 19. BREVO AND WHATSAPP NOTIFICATIONS

Verify existing Brevo transactional email integration.

Support:

- Order confirmation.
- Payment confirmation.
- Payment failure.
- GST invoice.
- Shipment confirmation.
- Tracking details.
- Out-for-delivery notification.
- Delivery confirmation.
- Cancellation.
- Refund.
- Return status.
- Owner order alerts.
- Low-stock alerts.

Implement durable queues, retry logic and duplicate prevention.

Prepare branded email templates for the approved storefront.

Prepare domain authentication for newprataptools.com.

Preserve or complete the WhatsApp notification architecture.

Do not claim live WhatsApp messaging until an authorized provider, approved templates and credentials are configured.

Implement abandoned-cart recovery with appropriate consent and opt-out controls.

---

## 20. FINANCE AND AUTOMATION

Verify existing financial and operational automation.

Complete applicable functionality for:

- Automated GST invoices.
- Automated courier selection.
- Automated AWB retrieval.
- Automated print queue creation.
- Automated tracking updates.
- Payment recovery.
- Refund automation.
- Credit notes.
- Reverse logistics.
- Inventory alerts.
- Abandoned-cart recovery.
- Gateway settlement reconciliation.
- COD settlement reconciliation.
- Bank reconciliation.
- Excel exports.
- Purchase cost reporting.
- FIFO cost of goods sold.
- Contribution margin.
- Operating expenses.
- Net profit reporting.

Every automation must have:

- Actual trigger.
- Execution status.
- Retry mechanism.
- Error details.
- Audit history.
- Duplicate prevention.
- Manual recovery option.

Do not implement decorative automation dashboards without functional execution logic.

---

## 21. OWNER AND EMPLOYEE WORKFLOWS

Preserve only the approved operational roles:

- Owner.
- PackerDispatchStock.

The Owner has authorized access to business settings, catalogue, pricing, purchase costs, finance, campaigns, integrations and employee management.

The employee has restricted access to assigned stock, packing and dispatch operations.

Verify server-side authorization.

Ensure the employee cannot access:

- Confidential purchase costs.
- Profit margins.
- Banking details.
- Merchant credentials.
- Financial reconciliation.
- Unauthorized customer information.
- Owner-only configuration.

Complete the operational order-to-dispatch workflow.

---

## 22. DOMAIN AND PRODUCTION DEPLOYMENT

The client has selected newprataptools.com.

The user has confirmed domain availability.

Registration has not yet been confirmed.

Prepare the existing application for:

- newprataptools.com
- www.newprataptools.com
- newprataptools.com/admin
- newprataptools.com/track-order

Use Vercel for deployment.

Prepare:

- Domain registration checklist.
- DNS configuration.
- SSL.
- Canonical domain redirects.
- Production environment configuration.
- Supabase authentication redirect URLs.
- Cashfree webhook URLs.
- Shiprocket webhook URLs.
- Brevo webhook configuration.
- Email domain authentication.
- Google Search Console.
- XML sitemap.
- Robots configuration.
- Product structured data.
- Merchant Center readiness.

Use actual provider-generated DNS values when configuring the domain.

Do not invent DNS records.

Do not purchase a domain or deploy live changes without authorization.

Keep the staging preview protected until the storefront and commercial integrations are ready.

---

## 23. CLIENT REQUIREMENTS STILL PENDING

Keep the following configurable and clearly marked:

- Domain registration.
- Return address confirmation.
- Return, refund and cancellation policy.
- Shipping and delivery policy.
- Actual AWB printer manufacturer and model.
- Merchant account activation.
- Owner-approved product prices and publication.

The pickup address has already been provided.

Do not request the pickup address again.

Do not treat product-specific details as development blockers.

The owner will enter and approve these through the admin panel.

Do not invent legal policies, product warranties or commercial terms.

---

## 24. TESTING AND VERIFICATION

Resolve all dependency installation and compilation blockers.

Run:

npm run typecheck

npm test

npm run verify:pdf

npm run build

Run existing lint and integration commands where available.

Inspect package.json before assuming a command exists.

Use Playwright for actual browser testing.

Test at:

- 320px.
- 360px.
- 390px.
- 430px.
- 768px.
- 1024px.
- 1280px.
- 1440px.
- 1920px.

Capture the storefront at the approved reference width and compare against aprooved.png.

Produce:

- Actual desktop screenshots.
- Actual mobile screenshots.
- Populated isolated fixture screenshots.
- Empty catalogue screenshots.
- Visual difference images.
- Animation verification.
- Accessibility results.
- Core Web Vitals measurements.

Test the actual running application, not only isolated HTML approximations.

Perform end-to-end verification of:

Customer → Cart → Checkout → Order → Payment/COD → Inventory → Packing → GST Invoice → AWB → Print Queue → Dispatch → Tracking → Delivery → Settlement.

Clearly distinguish:

- Source implemented.
- Unit tested.
- Browser tested.
- Sandbox verified.
- Live provider verified.
- Physical hardware verified.

Do not claim a test passed unless it was actually executed.

---

## 25. EXECUTION PRIORITY

Execute development in this order:

Phase 1: Existing repository audit and dependency verification.

Phase 2: Storefront layout correction and approved design fidelity.

Phase 3: HD banners, unique category images and brand logos.

Phase 4: Cinematic animations and customer interactions.

Phase 5: Transactional combos, flash sales and recommendations.

Phase 6: CMS completion and Supabase synchronization.

Phase 7: Cashfree, Shiprocket, Brevo, billing and printing verification.

Phase 8: Finance, automation and employee workflow verification.

Phase 9: Production build, security and performance testing.

Phase 10: Vercel deployment readiness and domain configuration.

Do not stop after producing a plan.

Implement actual source-code changes.

---

## 26. FINAL DELIVERABLES

Deliver:

- Complete cumulative master project.
- Single root-ready master ZIP.
- Updated storefront.
- Original HD assets where available.
- Desktop and mobile previews.
- Actual visual regression results.
- Updated admin workspaces.
- Functional integration implementations.
- Additive migrations where necessary.
- Actual test output.
- Production build report.
- Integration verification report.
- Asset manifest.
- Deployment instructions.
- Remaining external requirements.
- Windows CMD instructions.

Exclude:

- .env.local.
- Live credentials.
- Private merchant configuration.
- SSL private keys.
- Banking documents.
- KYC documents.
- Private customer records.
- node_modules.
- Unnecessary build caches.

The archive must be extractable directly into:

C:\CURRENT-PROJECTS\pratap-ecom

Do not introduce RC-labelled incremental patches.

---

## FINAL DEVELOPMENT DIRECTIVE

Continue from the existing working project.

Database migration 047 has already been applied.

The approved storefront is aprooved.png.

The approved production domain is newprataptools.com.

The visual design must be premium, image-led, cinematic and faithful to the approved reference.

Complete the actual commercial integrations rather than creating decorative interfaces.

Prioritize a stable, secure and commercially functional platform.

Preserve all existing data and credentials.

Report every incomplete requirement, failed test, unavailable dependency and unverified external integration.

The target is a working client-facing preview this weekend, followed by production activation once all mandatory requirements have been verified.

Developed by Bharat Infotechs.