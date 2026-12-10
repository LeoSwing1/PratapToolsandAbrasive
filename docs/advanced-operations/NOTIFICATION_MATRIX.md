# Notification event matrix

| Event | State |
|---|---|
| Confirmed online order, invoice, AWB, label, shipment, out for delivery, delivered, RTO/exception | Existing owner alert jobs; live delivery not verified this turn. |
| Customer order/invoice/tracking email | Existing configured email worker; live end-to-end pending. |
| Low stock (1–5), out of stock, missing/invalid HSN format for active SKU | New consolidated hourly IST report. |
| All previously reported active-SKU issues resolved | New one-time all-clear following last accepted issue report, next eligible cycle. Not per-item recovery. |
| Daily operations | Existing daily digest. |
| Immediate critical inventory, product publication/price changes, receiving, printer disconnection, print/pickup/refund/payment/settlement failures, offline sales and weekly/monthly reports | Expanded event-driven notifications pending; existing admin review records remain. |

Set OWNER_INVENTORY_HOURLY_ENABLED=true privately only when authorized owner email/Brevo already verified and owner notifications enabled. The worker is required; no backfill of missed hours. One consolidated message per IST hour, up to 25 displayed affected SKUs with totals; transient 429 retries bounded to three attempts and current hour. Unknown send outcomes held for review. Historical queue visible in `/admin/communications`. HSN format check is not HSN statutory confirmation. Brevo's free-plan help currently states 300 sends/day (https://help.brevo.com/hc/en-us/articles/208580669-FAQs-What-are-the-limits-of-the-Free-plan); hourly reminders can consume up to 24 of those, excluding other messages. Verify actual account entitlement and budget before enabling. No provider delivery tested here.
