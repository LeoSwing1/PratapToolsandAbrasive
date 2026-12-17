# Windows CMD installation and commissioning

1. Back up project and database. Stop dev server. Verify Git branch and clean/known working tree. Extract complete archive into C:\CURRENT-PROJECTS\pratap-ecom. Preserve .env.local, lockfile, .git, node_modules and private client data. Use staging database first; migration command uses your existing environment, so confirm its target before running.

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
git branch --show-current
git status
npm run typecheck
npm test
npm run verify:auth
npm run build
npm run verify:pdf
npm audit
npm run db:migrate
npm run dev
```

Do not force npm audit upgrades. If dependencies are absent use your existing lockfile/install workflow. No new dependency needed. Do not rerun setup, seed, reset or fresh installer. In a separate terminal use npm run verify:mobile and npm run verify:visual with installed Playwright/Chromium. Test isolated staging accounts and no real shipments/payments.

## Existing .env.local, change only relevant keys if necessary

CASHFREE_SANDBOX_CLIENT_ID=<user-supplied sandbox app ID>
CASHFREE_SANDBOX_CLIENT_SECRET=<existing regenerated secret, never paste into chat or commit>
CASHFREE_SANDBOX_VERIFY_ENABLED=true
CASHFREE_SANDBOX_OPERATIONS_ENABLED=true
CASHFREE_SANDBOX_WEBHOOK_ENABLED=false
CHECKOUT_PREPAID_PROVIDER=cashfree

Sandbox workspace: http://localhost:3000/admin/cashfree-sandbox. Uses fixed https://sandbox.cashfree.com/pg and API version 2025-01-01. Explicit local development opt-in; hosted and production environments denied. Use authorized test phone and provider sandbox instrument only. Create, complete hosted test, Verify payment, then optionally Full test refund. Resume the same UUID after uncertainty. No commercial ledger or stock impact. Settlement lookup requires a real sandbox settlement ID. Webhook requires an approved reachable HTTPS sandbox test callback forwarding to /api/payments/cashfree-sandbox-webhook and provider configuration; localhost is not publicly reachable. Only enable webhook flag in isolated local test; raw-body signature and independent provider verification required. Keep production Cashfree off until bank and full commercial integration are verified. Set CHECKOUT_PREPAID_PROVIDER=cashfree in intended production environment to prevent fallback to legacy Razorpay; do not enable sandbox operations there. COD remains subject to existing approvals and configuration.

Cashfree docs: https://www.cashfree.com/docs/payments/online/web/redirect ; https://www.cashfree.com/docs/api-reference/payments/latest/overview

## Brevo and Supabase
Reuse existing Brevo API credentials and configured sender for API-based employee invitations, recovery, invoices and notifications. For customer signup/confirmation/resend, configure Supabase Auth custom SMTP with verified Brevo SMTP sender and credentials, enable email confirmation and approve the intended redirect URLs (localhost and production origin /auth/confirm-email, /auth/verify, /auth/confirm, /staff/activate as appropriate). Use the confirmed signup template link `<a href="{{ .RedirectTo }}?token_hash={{ .TokenHash }}">Confirm email</a>` for cross-device verification. Disable email click tracking for token links. Test delivered messages and actual activation separately; acceptance is not delivery. Never log links or credentials. Local incoming request logging filters token routes, but hosting/proxy log configuration must also be reviewed. https://supabase.com/docs/guides/auth/auth-smtp and https://supabase.com/docs/guides/auth/auth-email-templates

## Shiprocket
Use existing server-only Shiprocket environment credentials. Test read-only serviceability first. Obtain actual COD remittance report from Shiprocket and normalize to public/templates/shiprocket-cod-remittance.csv columns awb,utr,remitted_on,amount_inr (ISO date, rupee decimal), no fictional rows. Import via /admin/bank/shiprocket only after checking amounts and recorded COD collection. Remittance is not bank receipt; use existing bank allocation workflow to match bank statement. Verify actual rates, courier selection and reverse operations in approved test setup; no real shipments during testing.

## Git / Vercel
Continue current deployment branch (main per previous work), not a new branch. After all verification and security review, inspect staged changes for secrets and private files before committing. Verify .env.local is ignored and untracked. Do not commit private-catalogue, private-merchant, credentials or node_modules. Push only once ready for production; Vercel main may deploy automatically.

```cmd
git branch --show-current
git check-ignore .env.local
git ls-files .env.local
git status
git add src scripts supabase public docs tests package.json next.config.mjs
git --no-pager diff --cached --stat
git --no-pager diff --cached --name-only
```

After manual secret/content review and successful tests:

```cmd
git commit -m "Master 23 - branding, commerce safeguards and integration evidence"
git push origin main
```

Do not change branch if the actual deployment branch differs from main. No production deployment performed by this release.
