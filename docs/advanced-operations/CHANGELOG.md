# Development changelog — master.9
- Migration 042 creates private device registry, inventory reminder history and owner courier strategy. Original 001–041 SQL unchanged. Extends rotation to 22 regular tasks. Existing print jobs unchanged, no backfill, no business data seed. Default courier strategy remains cheapest. Existing legacy print station supported until registry populated. Migration fresh-install and preflight updated.
- Owner billing/print centre; registered device authentication and route-scoped claims, Windows discovery/heartbeat, authorized reprint. No new statutory invoices.
- Owner hourly inventory digest with accepted/retry/review records and recovery summary. Opt-in only, existing owner email provider retained.
- Courier preference in existing fulfillment workflow. Measured package/cap safeguards retained.
- Integer-paise unit pricing preview and exact server online inclusive/exclusive conversion; no change to confidential pricing boundary.
- Read-only Cashfree sandbox checker and raw signature helper. Existing Razorpay live integration unchanged.
- New behavioral/mocked tests and staging authorization test. Source and hardware verification limitations documented.
