# PRATAP TOOLS — ADVANCED AUTOMATED BILLING, PRINTING, POS, LOGISTICS AND FINANCIAL INTELLIGENCE PHASE

Developed by Bharat Infotechs.

Continue development of the latest existing Pratap Tools master project.

This is an additional cumulative development phase. All previously submitted client-call requirements, catalogue requirements, batch inventory requirements, HSN management, hourly Owner email reminders and premium UI requirements remain applicable.

Do not rebuild the application.

## 1. Existing project audit

Inspect the latest source code, database schema, migrations, integrations, automation engines and existing functionality.

Classify every requirement as:

- Already implemented.
- Requires enhancement.
- Missing.
- Awaiting hardware information.
- Awaiting client approval.
- Awaiting live provider verification.

Reuse existing functionality instead of creating duplicate modules.

## 2. Automated order processing engine

Implement or enhance a durable order processing state machine.

Support:

- Prepaid orders.
- COD orders.
- Physical retail orders.
- Payment verification.
- Stock reservation.
- FIFO batch allocation.
- GST calculation.
- Invoice generation.
- Picking.
- Packing.
- Shipment creation.
- AWB assignment.
- Label generation.
- Print queue creation.
- Pickup scheduling.
- Dispatch.
- Tracking.
- Delivery.
- Settlement reconciliation.
- Returns.
- Refunds.
- NDR.
- RTO.

Use persistent jobs, idempotency keys, retries, audit logs and transactional state changes.

Do not duplicate invoices, payments, shipments or inventory deductions.

Do not mark orders dispatched merely because a label has been generated.

## 3. Automatic GST billing engine

Generate legally appropriate invoices automatically at the required invoicing stage.

Support:

- Online prepaid invoices.
- COD invoices.
- Offline retail invoices.
- Business GSTIN invoices.
- Standard consumer invoices.
- HSN classification.
- Batch-linked tax information.
- CGST.
- SGST.
- IGST.
- Discounts.
- Shipping charges and applicable tax treatment.
- Sequential invoice numbering.
- Immutable invoice snapshots.
- Credit notes.
- Refund documentation.
- Invoice cancellation and correction workflows.
- PDF generation.
- Automatic customer email delivery.
- Automatic printing queues.

Maintain one authoritative statutory invoice record per applicable sale.

Do not create conflicting duplicate tax invoices through Shiprocket.

Determine whether any additional GST e-invoicing or e-way bill requirements apply based on verified business information.

Do not invent GST registration details.

## 4. Dedicated Billing & Print Centre

Create a premium administrative module for all printing and billing operations.

Include:

- Printer configuration.
- Registered devices.
- Printer profiles.
- Default printer selection.
- Document routing.
- Automatic printing settings.
- Manual printing.
- Test printing.
- Print preview.
- Print history.
- Pending jobs.
- Failed jobs.
- Retry controls.
- Reprint authorization.
- Backup printer configuration.
- Device connectivity status.
- Print agent health.

Support document-specific printer assignments.

For example:

- GST invoices to A4 printer.
- POS receipts to thermal billing machine.
- Shiprocket AWB labels to 4 × 6 label printer.
- Packing slips to configured document printer.
- Manifests to A4 printer.

## 5. Configurable printer hardware

Do not hardcode one printer manufacturer or model.

The client will provide actual printer hardware information later.

Design configurable printer profiles supporting:

- Manufacturer.
- Model.
- Operating system printer name.
- Connection type.
- USB.
- Ethernet.
- Wi-Fi.
- Compatible Bluetooth devices.
- Paper width.
- Paper height.
- Print orientation.
- DPI.
- Number of copies.
- Margins.
- Printing protocol.
- Driver requirements.
- Automatic printing preference.

Support standard OS printing and compatible ESC/POS, ZPL and TSPL printers where appropriate.

Do not claim universal printer compatibility.

## 6. Windows local printing agent

Develop a secure lightweight Windows local printing agent where necessary.

A cloud-hosted Next.js application cannot directly perform unrestricted silent printing to arbitrary USB devices.

The agent should:

- Install on the client's Windows computer.
- Discover supported OS-installed printers.
- Register securely with the platform.
- Use scoped device credentials.
- Retrieve authorized print jobs.
- Validate document types.
- Route documents to configured printers.
- Support PDF and compatible raw printing.
- Start automatically with Windows where configured.
- Report heartbeat and connectivity.
- Handle offline printers.
- Retry failed jobs safely.
- Preserve pending jobs.
- Report spooler acceptance.
- Distinguish spooler acceptance from confirmed physical printing where hardware supports it.

Protect against unauthorized printing and arbitrary command execution.

Do not expose local printer services publicly.

Provide Windows CMD-compatible installation and setup instructions.

Include manual browser printing as a fallback.

## 7. Automatic printing queue

Implement a persistent print job queue.

Support:

- Queued.
- Claimed.
- Submitted to printer.
- Confirmed where supported.
- Failed.
- Awaiting device.
- Cancelled.
- Requires review.

Implement duplicate protection and job leases.

Avoid blindly reprinting jobs when a device disconnects after submitting a document.

Require review for ambiguous print outcomes.

Support authorized reprints with audit history.

Automatically generate print jobs when invoices and shipping documents become available.

## 8. Complete Shiprocket integration

Shiprocket is the client's preferred logistics provider.

Use the official documentation:

https://apidocs.shiprocket.in/

Inspect the current Shiprocket integration before modifying it.

Research and verify the current API contracts for:

- Authentication.
- Token renewal.
- Pickup locations.
- Pincode serviceability.
- Courier serviceability.
- Freight quotations.
- Estimated delivery dates.
- COD availability.
- Order creation.
- Shipment creation.
- Courier assignment.
- AWB generation.
- Shipping labels.
- Pickup requests.
- Manifest generation.
- Tracking.
- Webhooks.
- Shipment cancellation.
- NDR.
- RTO.
- Reverse shipments.
- Weight discrepancies.
- Freight reconciliation.
- COD remittance reconciliation.

Implement only supported APIs and account-enabled capabilities.

Where an API is unavailable, provide authorized report imports or manual reconciliation workflows.

Never fabricate provider responses.

## 9. Intelligent courier selection

Implement configurable courier selection rules.

Consider:

- Serviceability.
- Actual packed weight.
- Volumetric weight.
- Package dimensions.
- COD availability.
- Freight charges.
- Estimated delivery.
- Courier performance.
- Product restrictions.
- Pickup location.
- Owner preferences.

Allow the Owner to configure cheapest, fastest or balanced courier selection.

Allow authorized overrides.

Prevent duplicate shipments during retries.

Use actual provider-generated AWB numbers.

## 10. Shipping document automation

Automatically retrieve and store Shiprocket shipping documents.

Support:

- AWB labels.
- Packing slips.
- Manifests.
- Shipment references.
- Tracking links.
- Courier information.

Route documents to configured printers.

Ensure pickup requests are issued only when the shipment is eligible and physically ready according to the configured workflow.

Use verified packed dimensions and weight.

Preserve existing measured-package reuse functionality.

## 11. Cashfree payment integration

Inspect the existing payment provider architecture.

Use the official Cashfree documentation:

https://www.cashfree.com/docs

Implement or verify:

- Server-side payment order creation.
- Secure checkout.
- Payment sessions.
- Webhook signature verification.
- Raw webhook body handling.
- Payment status verification.
- Amount and currency verification.
- Idempotency.
- Failed payment recovery.
- Payment expiry.
- Refunds.
- Settlement reconciliation.
- Transaction reports.
- Settlement reports.
- Provider fees.
- GST on provider fees.
- Disputes and adjustments.
- Bank reference and UTR tracking.

Preserve existing payment provider integrations.

Do not silently replace a configured Razorpay integration or activate Cashfree live without Owner authorization.

Support configurable primary payment provider selection.

Never initiate duplicate payment attempts automatically.

## 12. Product pricing intelligence

Extend the product master with independent pricing fields:

- Purchase cost excluding GST.
- Purchase GST.
- MRP.
- Offline retail selling price.
- Online selling price.
- Tax-inclusive or tax-exclusive configuration.
- Applicable product GST.
- Discount configuration.
- Batch purchase cost.
- Effective pricing dates.

Maintain pricing history.

Support legitimate batch-level purchase cost variations.

Keep confidential purchase costs and margins accessible only to the Owner.

## 13. Real-time pricing preview

Create a live pricing calculator within product creation and editing.

When the Owner enters product cost, offline retail price, online selling price and GST, automatically calculate:

- Taxable value.
- Product GST.
- Customer-visible product price.
- Offline gross profit.
- Online gross profit.
- Offline margin.
- Online margin.
- Online price uplift.
- Estimated gateway expenses.
- Estimated COD expenses.
- Packaging expenses.
- Estimated logistics expenses.
- Estimated contribution margin.

Allow the Owner to enter either GST-inclusive or GST-exclusive retail prices.

Display the final customer-facing price before publication.

Validate MRP restrictions where applicable.

Do not add GST twice.

Use precise decimal or integer-paise monetary calculations.

Do not use floating-point arithmetic for authoritative financial calculations.

## 14. Separate customer shipping charges

Keep product prices and delivery charges separate.

The customer checkout should display:

- Product subtotal.
- Discounts.
- Applicable tax information.
- Delivery charges.
- Applicable COD charges.
- Final payable amount.

Calculate all authoritative prices on the server.

Do not include shipping collections in product sales analytics.

Maintain shipping collections and shipping expenses in separate financial ledger accounts.

Do not hide shipping expenses from actual profitability calculations.

## 15. Physical store POS module

Implement or extend a lightweight retail POS module, subject to scope approval.

Allow authorized physical shop sales to use the same product catalogue and inventory engine.

Support:

- Product search.
- SKU search.
- Barcode scanning where supported.
- Quantity selection.
- Offline retail price.
- Authorized discounts.
- Cash.
- UPI.
- Card payment recording.
- Other approved payment methods.
- Customer information.
- Optional GSTIN.
- GST invoice generation.
- Thermal receipt printing.
- A4 invoice printing.
- Sale completion.
- Returns.
- Credit notes.
- Cashier activity audit.

Do not falsely represent manually recorded payment methods as electronically verified payments.

## 16. Unified online and offline inventory

Use one authoritative inventory system for both sales channels.

Every online and offline sale must update the same stock lots and movement ledger.

Preserve:

- FIFO allocation.
- Stock reservations.
- Batch history.
- HSN confirmation.
- Inventory reconciliation.
- Concurrent overselling protection.
- Low-stock alerts.
- Out-of-stock alerts.

Use Supabase Realtime and appropriate cache invalidation for live synchronization.

## 17. Accurate cost of goods sold

Calculate cost of goods sold using actual allocated batch purchase costs.

Do not calculate historical profits using the latest product purchase price.

Maintain historical order-level and invoice-level cost snapshots.

Distinguish:

- Product revenue.
- Product GST.
- Cost of goods sold.
- Gross product profit.
- Shipping revenue.
- Shipping expense.
- Gateway fees.
- COD service fees.
- Packaging expenses.
- Discounts.
- Refunds.
- Return losses.
- RTO expenses.
- Other operational expenses.
- Contribution margin.

Handle recoverable and non-recoverable GST appropriately.

Do not represent contribution margin as final net profit.

## 18. Owner sales analytics

Create premium real-time Owner analytics.

Support:

- Online sales.
- Offline sales.
- Combined sales.
- Prepaid sales.
- COD sales.
- Product-wise performance.
- Brand-wise performance.
- Category-wise performance.
- Batch-wise performance.
- Gross revenue.
- Net revenue excluding GST.
- Cost of goods sold.
- Gross profit.
- Contribution margin.
- Discounts.
- Refunds.
- Returns.
- Shipping collections.
- Actual freight expenses.
- Gateway expenses.
- COD expenses.
- Outstanding settlements.
- Actual reconciled bank receipts.
- Inventory valuation.
- Slow-moving inventory.
- Bestselling products.
- Low-stock products.
- Out-of-stock products.

Support daily, weekly, monthly, quarterly, yearly and custom date ranges.

Use actual business records.

Do not generate fake analytics.

## 19. Financial reconciliation centre

Maintain separate ledgers for:

- Cashfree prepaid collections.
- Other configured prepaid providers.
- Shiprocket COD collections.
- COD remittances.
- Offline cash.
- Offline UPI.
- Offline card transactions.
- Bank settlements.
- Shipping expenses.
- Gateway fees.
- GST.
- Refunds.
- Credit notes.
- Disputes.
- Adjustments.

Distinguish payment collection, recognized revenue and bank settlement.

Support transaction matching, settlement matching, bank statement imports, UTR references and reconciliation exceptions.

Never treat COD orders as Cashfree transactions.

Use authorized bank integrations only when available and approved.

## 20. Owner email automation

Preserve and enhance the previously requested hourly inventory alert system.

Notify the Owner of:

- New products.
- Product publication.
- Pricing changes.
- New stock receipts.
- Low stock.
- Critical stock.
- Out of stock.
- Missing HSN confirmation.
- New online orders.
- Offline sales summaries.
- Invoice generation.
- Invoice failures.
- Print failures.
- Printer disconnection.
- Shipment creation.
- AWB generation.
- Pickup failures.
- Dispatch.
- Delivery.
- NDR.
- RTO.
- Refunds.
- Payment failures.
- Settlement discrepancies.
- Financial reconciliation issues.
- Automation failures.

Send immediate critical alerts.

Continue consolidated hourly reminders for unresolved inventory issues until resolved.

Send one-time recovery confirmations.

Provide daily sales summaries and configurable weekly and monthly financial reports.

Use the existing Brevo integration and durable notification infrastructure.

Verify actual provider limits and scheduler availability.

## 21. Premium UI and animation

Preserve the client-approved white, blue and red storefront theme.

Create premium interfaces for:

- Customer storefront.
- Owner dashboard.
- POS billing.
- Printer configuration.
- Print queue.
- Financial reconciliation.
- Inventory.
- Batch receiving.
- Pricing calculator.
- Shipping.
- Orders.
- Analytics.
- Notification centre.

Implement separate storefront and admin splash screens.

Use approved logo assets.

Use Higgsfield-generated creative media where available and appropriate.

Implement functional animations through suitable frontend technologies.

Include skeleton loading, smooth transitions, progress indicators, responsive layouts, accessible interactions and reduced-motion support.

Do not introduce unnecessary loading delays.

## 22. Roles and permissions

Retain only Owner and PackerDispatchStock administrative roles.

Inspect existing role identifiers.

Owner controls:

- Financial information.
- Purchase costs.
- Pricing.
- Margins.
- Printer configuration.
- Payment integrations.
- Shiprocket configuration.
- Notification settings.
- Product publication.
- GST configuration.
- Reconciliation.
- Reporting.

PackerDispatchStock manages authorized inventory, picking, packing, printing and dispatch operations.

Any additional POS permissions must be explicitly approved and mapped to the existing roles.

Protect confidential financial information through server-side authorization.

## 23. Existing project protection

Preserve:

- Existing .env.local.
- Live database.
- Applied migrations.
- Existing product records.
- Catalogue review records.
- Existing SKUs.
- Existing inventory.
- Existing orders.
- Existing invoices.
- Existing payments.
- Existing integrations.
- Existing automation engines.
- Existing client requirements.

Use additive forward-compatible migrations.

Do not reset or reseed production.

Do not overwrite existing SKUs through catalogue import.

Do not create unnecessary demo routes.

## 24. Testing

Perform comprehensive tests for:

- Automated billing.
- GSTIN invoices.
- Standard invoices.
- Historical HSN preservation.
- Batch allocation.
- Online and offline inventory synchronization.
- Product price calculations.
- GST-inclusive pricing.
- GST-exclusive pricing.
- MRP validation.
- Cashfree payment verification.
- Duplicate webhook handling.
- Shiprocket order creation.
- AWB generation.
- Shipping label retrieval.
- Pickup scheduling.
- Print queue.
- Printer disconnection.
- Failed printing.
- Ambiguous print results.
- Authorized reprints.
- COD remittance.
- Settlement reconciliation.
- Accurate sales analytics.
- Historical cost of goods sold.
- Hourly stock reminders.
- Owner email notifications.
- Mobile responsiveness.
- Splash screens.
- Loading states.
- Role permissions.
- Existing functionality regression.

Use authorized sandbox testing where possible.

Do not initiate real shipments, charges or live financial transactions without authorization.

Do not claim physical printer verification until the actual hardware has been configured and tested.

## 25. Final delivery

Deliver one complete cumulative master project ZIP.

Ready to extract directly into the existing project root.

No incremental RC packages.

No unnecessary repeated setup.

Preserve existing environment credentials.

Include Windows CMD-compatible commands.

Include:

- Complete development changelog.
- Database migration report.
- Automated billing documentation.
- Printer compatibility matrix.
- Windows printing agent setup guide.
- Shiprocket integration report.
- Cashfree integration report.
- POS workflow documentation.
- Financial calculation documentation.
- Notification event matrix.
- Testing evidence.
- Known limitations.
- Hardware commissioning checklist.
- Production readiness checklist.

Prioritize genuine working automation, accurate financial records, simple employee workflows and premium user experience.

Begin implementation from the latest existing project state.