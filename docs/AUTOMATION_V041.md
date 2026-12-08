# Automation v0.4.1
- Persistent policies, approvals, audit requests and run history.
- Single worker claim; abandoned running jobs moved to review after five minutes.
- Bounded cycles with rotating approval scans, verified payment recovery and confirmation email processing.
- Automatic eligible invoice, shipment, AWB, label and tracking steps after approval. No automated courier choice or package dimension guessing.
- Existing print queue only; no physical print agent.
- Scheduler must be configured separately; use a staging database and provider test environment before live operations.
- Queue metrics represent latest 100 jobs only. Manual review and retry tooling remains incomplete; do not reset uncertain jobs blindly.
- Limitations: per-order approval, no automatic financial settlement, no fee-tax expansion, no full build/database/provider verification.
