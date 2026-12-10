# PRATAP TOOLS — UNIVERSAL PRINTING, GST BILLING & AWB AUTOMATION ENGINE

**Project:** New Pratap Tools & Abrasive  
**Development company:** Bharat Infotechs  
**Development phase:** Advanced printing and document automation integration.

## 1. Mandatory continuation instructions

Continue development of the existing Pratap Tools platform.

Inspect the existing billing engine, Print Centre, Windows local print agent, print queue, Shiprocket integration and document generation services before implementation.

Extend existing functionality instead of creating duplicate modules.

- Preserve all previous integrations.
- Preserve the existing Supabase database.
- Preserve `.env.local`.
- Do not rerun previously applied migrations.
- Maintain Windows CMD compatibility.
- Deliver the complete cumulative master project ZIP.
- Perform actual implementation, not just interface design.

## 2. Universal printing architecture

Develop a centralized, configurable printing engine that supports multiple printer manufacturers, models, connection methods, paper sizes and document formats.

The platform must not depend on a single printer manufacturer or proprietary hardware.

Support three operating configurations:

### Configuration A — Initial budget-friendly setup

- One dedicated 4×6 AWB shipping label printer.
- Automatic adhesive shipping label printing.
- Digital GST invoice generation.
- Automatic invoice PDF delivery through email.
- Optional manual invoice printing.

This shall be the initial recommended configuration for Pratap Tools.

### Configuration B — Standard e-commerce setup

- Dedicated AWB label printer.
- A4 GST invoice printer.
- Automatic routing of shipping labels and invoices to their respective printers.

### Configuration C — Advanced retail and e-commerce setup

- AWB shipping label printer.
- A4 invoice printer.
- Thermal POS billing printer.
- Multiple packing stations.
- Multiple printers and custom document routing.

Allow the owner to switch between configurations without software redevelopment.

## 3. Supported printer manufacturers

Design an extensible printer compatibility layer supporting Windows-installed printers and compatible device-specific protocols.

Provide manufacturer options including:

- HP
- Canon
- Epson
- Brother
- Samsung
- Zebra
- TSC
- TVS Electronics
- Honeywell
- Xprinter
- Rongta
- HPRT
- Godex
- Argox
- Citizen
- Bixolon
- Retsol
- Generic printer
- Custom manufacturer

Do not claim that every model from these manufacturers is compatible.

Provide a custom printer registration option where the owner can enter the manufacturer, model, driver and supported capabilities manually.

## 4. Supported printer types

Support:

- Laser printers.
- Inkjet printers.
- Direct thermal printers.
- Thermal transfer printers.
- Barcode label printers.
- POS receipt printers.
- Multifunction printers.
- Windows-compatible generic printers.
- PDF virtual printers.
- Custom printing devices through supported adapters.

## 5. Printer connectivity

Implement configurable connection methods:

- USB through installed operating system drivers.
- Ethernet/LAN.
- Wi-Fi through compatible network printing.
- Windows shared printers.
- IPP printing where supported.
- RAW TCP printing where supported.
- Bluetooth through compatible operating system drivers or adapters.
- Manual PDF printing fallback.

Provide custom network configuration for authorized devices.

Allow configuration of:

- Printer name.
- Device identifier.
- IP address.
- Port.
- Connection protocol.
- Driver name.
- Device location.
- Assigned packing station.
- Connection timeout.

Do not assume that a cloud-hosted website can directly access a customer's USB or local network printer.

Use the existing secure Windows local printing agent as the primary bridge.

## 6. Supported printing protocols

Implement an extensible printing adapter architecture.

Support where compatible:

- Windows print spooler.
- PDF printing.
- ESC/POS.
- ZPL.
- TSPL.
- EPL.
- CPCL.
- IPP.
- Generic driver-based printing.

Allow future printer-specific adapters without changing the core billing and dispatch engines.

Only send printer commands supported by the selected hardware.

## 7. Paper size configuration

Provide built-in paper presets.

### Standard invoice formats

- A3
- A4
- A5
- Letter
- Legal

### Thermal receipt formats

- 58mm
- 76mm
- 80mm
- 112mm

### Shipping label formats

- 4×6 inch
- 100×150mm
- 100×100mm
- 75×100mm
- 50×100mm
- 50×75mm
- 50×50mm
- 40×30mm

### Custom paper format

Allow the owner to configure:

- Paper width.
- Paper height.
- Millimetres or inches.
- Portrait or landscape.
- Top, bottom, left and right margins.
- Print scaling.
- Horizontal and vertical offsets.
- Printer resolution.
- Label gap.
- Black mark detection where supported.
- Continuous or fixed-length paper.
- Number of copies.

Preserve the original AWB barcode dimensions and readability.

Reject incompatible paper configurations or provide a clear warning instead of silently cropping shipping labels.

## 8. Printer registration wizard

Create an intuitive printer setup wizard inside:

Admin → Settings → Printing & Devices.

Wizard stages:

1. Select printer purpose.
2. Detect available printers through the local agent.
3. Select manufacturer and model.
4. Select connection method.
5. Configure paper dimensions.
6. Select printing protocol.
7. Assign document types.
8. Generate test document.
9. Submit test print.
10. Confirm physical print quality.
11. Save and activate printer.

Include manual registration for printers that cannot be automatically discovered.

Do not require API credentials or source-code changes for normal printer configuration.

## 9. Document routing engine

Allow independent printer assignment for every document type.

Supported documents:

- GST tax invoice.
- Retail receipt.
- AWB shipping label.
- Return shipping label.
- Courier manifest.
- Packing slip.
- Credit note.
- Debit note.
- Purchase receipt.
- Stock receiving report.
- Inventory barcode label.
- Product SKU label.
- Shelf label.
- Custom document.

Allow multiple document types to use the same printer.

Allow separate primary and fallback printers.

Support routing based on:

- Document type.
- Paper format.
- Packing station.
- Employee permissions.
- Printer availability.
- Order type.
- Owner preferences.

## 10. GST invoice engine

Preserve and extend the existing GST billing engine.

Generate invoices automatically at the applicable statutory stage.

Support:

- B2B invoices.
- B2C invoices.
- Optional customer GSTIN.
- Sequential invoice numbering.
- Financial year configuration.
- HSN-wise product classification.
- Product-specific GST rates.
- CGST and SGST.
- IGST.
- Discounts.
- Shipping charges.
- Applicable tax treatment.
- Credit notes.
- Refund adjustments.
- Immutable historical invoice records.
- PDF generation.
- Automatic customer email delivery.
- Owner invoice access.
- Download and reprint.

Support independent invoice layouts for A4, A5, 58mm, 80mm and compatible custom paper sizes.

Ensure each statutory invoice contains all applicable mandatory information regardless of paper format.

Do not generate a new invoice number when an existing invoice is reprinted.

## 11. AWB shipping label automation

Complete the Shiprocket integration.

Required workflow:

1. Receive confirmed customer order.
2. Reserve inventory.
3. Employee completes packing.
4. Record actual parcel measurements.
5. Verify destination serviceability.
6. Select eligible courier.
7. Create shipment.
8. Generate genuine AWB.
9. Retrieve original provider-generated shipping label.
10. Create automatic print job.
11. Print adhesive AWB sticker.
12. Employee attaches sticker to parcel.
13. Confirm dispatch preparation.
14. Schedule pickup.
15. Synchronize shipment tracking.

The AWB label must contain the actual provider-generated information, including the scannable barcode, courier details, shipping address, order reference and COD amount where applicable.

Never generate fake AWB numbers or replace genuine courier barcodes with decorative barcodes.

Use the original Shiprocket label document as the authoritative shipping label.

Support 4×6-inch adhesive labels as the default shipping format.

Allow A4 placement and other formats only when compatible with the original label and courier requirements.

## 12. Automatic digital billing

The initial client setup will use only a dedicated AWB printer.

Configure the default automation as follows:

- GST invoice generation: Enabled.
- Invoice PDF storage: Enabled.
- Customer invoice email: Enabled.
- Physical GST invoice printing: Optional.
- AWB generation: Enabled after provider configuration.
- Automatic AWB printing: Enabled after printer commissioning.
- Packing slip printing: Optional.
- Courier manifest printing: Configurable.
- Return label printing: Enabled when applicable.

Allow the owner to change these preferences through the admin panel.

Support physical invoice copies when required by applicable law, customer requests or courier requirements.

## 13. Custom document template designer

Create an owner-controlled document template management module.

Allow customization of:

- Business logo.
- Business name.
- Address.
- Contact details.
- GSTIN.
- Header.
- Footer.
- Font size.
- Font family.
- Table columns.
- Alignment.
- Margins.
- Product descriptions.
- HSN display.
- Tax breakdown.
- Payment details.
- Authorized signature.
- Terms and conditions.
- Custom text fields.
- QR codes where applicable.
- Barcode fields.
- Paper dimensions.

Provide live print preview.

Allow template duplication, versioning, restoration and default selection.

Protect mandatory statutory invoice fields from being removed.

Do not allow custom templates to modify the authoritative courier-generated AWB barcode or required routing information.

## 14. Windows local printing agent

Extend the existing local printing agent.

Required capabilities:

- Secure device registration.
- Printer discovery.
- Automatic printer list synchronization.
- Authenticated server communication.
- Automatic print job retrieval.
- PDF printing.
- Supported raw printer commands.
- Device heartbeat.
- Connection monitoring.
- Local job persistence.
- Automatic recovery after restart.
- Network interruption recovery.
- Windows startup configuration.
- Background operation.
- Multiple printer support.
- Device revocation.
- Secure credential storage.
- Agent version management.

Provide an easy Windows installation and configuration process.

Do not require the employee to open a browser print dialogue for every automatic print job.

The local agent must communicate through authenticated, encrypted connections without exposing local printers directly to the public internet.

## 15. Print queue management

Implement a durable centralized print queue.

Job statuses:

- Created.
- Queued.
- Assigned.
- Downloading.
- Submitted to printer.
- Spooler accepted.
- Awaiting physical confirmation.
- Completed.
- Failed.
- Printer offline.
- Retry scheduled.
- Cancelled.
- Manual review required.

Maintain:

- Job ID.
- Document ID.
- Order ID.
- Printer ID.
- Assigned device.
- Employee.
- Creation timestamp.
- Attempt count.
- Last error.
- Document checksum.
- Reprint reason.
- Audit history.

Prevent duplicate automatic print submissions through idempotency keys and durable job claims.

Do not automatically retry ambiguous print outcomes that could result in duplicate physical labels.

Distinguish operating system spooler acceptance from confirmed physical printing.

## 16. Printer monitoring and recovery

Display:

- Agent online/offline status.
- Printer availability.
- Last heartbeat.
- Last successful submission.
- Pending print jobs.
- Failed jobs.
- Paper status where reported by the device.
- Cover-open status where supported.
- Printer error details where available.
- Agent version.

Implement:

- Configurable retries.
- Exponential backoff.
- Manual retry.
- Cancel job.
- Reassign printer.
- Download document fallback.
- Authorized reprint.
- Owner error notifications.

Do not fabricate printer hardware telemetry when the device does not expose it.

## 17. Print Centre admin interface

Create a premium centralized Print Centre with the following tabs:

- Overview.
- Printer devices.
- Add printer.
- Document routing.
- Print queue.
- Invoice templates.
- AWB labels.
- Custom templates.
- Print history.
- Failed jobs.
- Packing stations.
- Local agent.
- Automation settings.
- Test Centre.

Provide real-time synchronization using the existing Supabase infrastructure.

Use responsive layouts, clear operational statuses and actionable error messages.

Do not display fake online printer indicators or fabricated print history.

## 18. Packing and dispatch interface

Create a unified employee workflow.

The PackerDispatchStock employee should be able to:

- Open assigned order.
- Verify product quantities.
- Confirm packing.
- Enter package dimensions.
- Enter actual weight.
- Review eligible courier.
- Generate AWB.
- Preview shipping label.
- Submit label to printer.
- Confirm sticker attachment.
- Complete dispatch preparation.
- Track shipment status.

Provide a single primary action:

**Complete Packing & Generate Shipping Documents**

This action must use a durable, recoverable workflow rather than triggering uncontrolled duplicate API requests.

Keep payment verification, stock reservation, invoice generation and shipment creation independently auditable.

## 19. Role permissions

Maintain the existing two-role architecture.

### Owner

- Register and remove printers.
- Configure printing protocols.
- Manage custom paper formats.
- Configure document routing.
- Manage templates.
- Enable and disable automation.
- Review print history.
- Authorize reprints.
- Manage device access.
- Configure integrations.

### PackerDispatchStock

- View assigned orders.
- Print authorized invoices.
- Print AWB labels.
- Complete packing.
- View printer availability.
- Retry eligible failed jobs.
- Request authorized reprints.

Enforce all permissions on the server.

## 20. Notifications

Integrate the existing Brevo notification engine.

Notify the owner when:

- Printer goes offline for a configurable period.
- Local printing agent disconnects.
- AWB generation fails.
- Automatic printing fails.
- Print queue exceeds a configured threshold.
- Repeated print errors occur.
- Invoice email delivery fails.
- Shipment document generation fails.

Consolidate repeated alerts and prevent notification spam.

Send customer notifications containing:

- Order confirmation.
- GST invoice PDF.
- Shipment confirmation.
- AWB tracking number.
- Tracking link.
- Delivery status.

## 21. Security and reliability

Implement:

- Secure device authentication.
- Role-based authorization.
- Signed or authenticated print job requests.
- Expiring document access URLs.
- Document integrity verification.
- Idempotent shipment creation.
- Duplicate print safeguards.
- Device revocation.
- Audit logging.
- Input validation.
- Rate limiting.
- Secure local configuration.
- Restricted network printer access.

Never expose payment credentials, Shiprocket credentials, customer documents or printer device secrets publicly.

## 22. Testing and commissioning

Perform:

- Printer discovery tests.
- Printer registration tests.
- Custom paper size validation.
- PDF rendering tests.
- Invoice layout tests.
- AWB label layout tests.
- Document routing tests.
- Print queue tests.
- Duplicate submission tests.
- Offline recovery tests.
- Agent restart tests.
- Role permission tests.
- Shipment integration tests.
- Notification tests.
- Production build.
- TypeScript validation.

Test multiple printer configurations through available simulated adapters.

Do not claim physical compatibility until the actual printer has been connected and tested.

Prepare a physical commissioning checklist for the client's selected AWB printer.

## 23. Final deliverables

Deliver:

1. Complete cumulative master project ZIP.
2. Universal printing engine.
3. Configurable printer setup wizard.
4. Updated Windows local printing agent.
5. Automated GST invoice engine.
6. Shiprocket AWB label integration.
7. Custom paper configuration.
8. Document template designer.
9. Automated print queue.
10. Printer monitoring dashboard.
11. Packing and dispatch workflow.
12. Device management.
13. Test and compatibility report.
14. Windows installation instructions.
15. Physical printer commissioning checklist.
16. Interactive admin panel previews.

## FINAL DIRECTIVE

The client must be able to launch with only one affordable 4×6-inch adhesive AWB printer and digital GST billing.

The platform must remain compatible with additional A4, thermal POS, barcode and custom printers in the future.

Do not make additional hardware mandatory.

The owner must be able to add, replace, configure and assign compatible printers without requesting software redevelopment.

Preserve all previous project implementations and deliver the complete updated platform, not another incremental patch.