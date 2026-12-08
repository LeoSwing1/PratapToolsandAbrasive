# Audit and integration register — v0.5.0
Source audit of v0.4.1, not a penetration test or live certification.

| Area | Status / change |
|---|---|
| Auto billing | Added approved pincode + exact state mapping and atomic invoice processing; zero-fee restricted engine retained |
| Owner notification | Durable unique events for confirmed orders, invoices, AWB, label; Resend; approval and credentials required |
| Email recovery | Limited 429 retries; uncertain sends held for review; provider acceptance stored |
| Payment recovery | Rotate by last attempted time, rather than only oldest expiration; still no unsafe stock release |
| Fulfillment | Existing per-order courier/package approvals; no autonomous booking without approval |
| Print | Existing invoice/label queue; physical agent pending |
| Customer mail | Existing confirmation only; delivery verification and shipment emails pending |
| Financial settlements | Full reconciliation, remittances and refund automation pending |
| Checkout | Existing request IDs reject repeat rather than replay; gateway setup ambiguity and cart cleanup remain pending |
| GST | Fee tax treatment, credit notes, multilingual PDF and compliance review pending |
| Scheduler | Existing authenticated endpoint; external scheduler not activated; bounded worker can defer work |
| Security | Existing admin access; full RBAC, rate limiting, penetration testing pending |
| Other | Storage uploads, live rates, pickup, RTO, NDR, SEO, marketing integrations pending |

Staging acceptance: apply migrations on a fresh database and an existing staging database; verify owner event uniqueness with duplicated capture callbacks; verify COD remains unpaid; verify invoice mapping mismatch cannot issue an automatic invoice; verify nonzero fees enter review; verify duplicate invoice attempts return the same number; verify Resend 429 retry and ambiguous failures; verify disabled owner notification sends nothing; verify no historical backfill; verify scheduler heartbeat and queue throughput; verify unauthorized user cannot read or modify alerts or mappings. Run full build, browser, DB and integration tests before enabling. Static tests are not a substitute.
