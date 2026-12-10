# Local Cashfree sandbox commissioning (not live checkout)

The adapter targets only `https://sandbox.cashfree.com/pg`. Reference: https://www.cashfree.com/docs/api-reference/payments/latest/orders/create-order , https://www.cashfree.com/docs/api-reference/payments/latest/refunds/create-refund , https://www.cashfree.com/docs/api-reference/payments/latest/settlement-reconciliation/settlement-reconciliation , https://www.cashfree.com/devstudio/preview/pg/web/checkout . Version 2026-01-01; actual account/API version compatibility must be tested.

In the existing `.env.local`, privately set `CASHFREE_SANDBOX_OPERATIONS_ENABLED=true` and the existing `CASHFREE_SANDBOX_CLIENT_ID` and `CASHFREE_SANDBOX_CLIENT_SECRET` to authorized sandbox credentials. Do not use dummy or live credentials. Do not put secrets on the command line. Leave commercial checkout and actual providers disabled during tests.

Run `npm run cashfree:sandbox -- new-id`; copy its UUID into the following CMD command: `set RUN_ID=YOUR_UUID`. Reuse that ID and the same amount for the entire attempt. Choose an authorized sandbox test phone (do not use customer personal information).

```
npm run cashfree:sandbox -- create %RUN_ID% 11800 YOUR_TEST_PHONE --confirm-sandbox
```

The amount above is 11800 paise = ₹118, illustrative sandbox only. The command outputs the actual sandbox order reference and status; if active, writes `cashfree-sandbox-launcher.html` (ignored by Git/Vercel). Open only locally or on an explicitly approved sandbox origin; the Cashfree SDK may require domain allowlisting. Use the provider's documented sandbox payment instruments. Never share the launcher or publish its short-lived session. Delete after testing. If the create result is uncertain, inspect/resume the same UUID and amount, never create a new attempt merely to hide an error.

```
npm run cashfree:sandbox -- resume %RUN_ID% 11800 --confirm-sandbox
npm run cashfree:sandbox -- inspect %RUN_ID% 11800 --confirm-sandbox
```

Only after independent verification of a sandbox capture, an authorized operator may exercise a full sandbox refund:

```
npm run cashfree:sandbox -- refund %RUN_ID% 11800 --confirm-sandbox
```

The command reads existing refund records and reuses the same reference; it will not initiate a second refund when unrelated refunds exist. Pending/failed states are not final success. Check again with the same command and ID to retrieve matching refund evidence; after an ambiguous POST inspect Cashfree first. For settlement reconciliation (sandbox evidence only):

```
npm run cashfree:sandbox -- settlement YOUR_SANDBOX_SETTLEMENT_ID --confirm-sandbox
```

Pass the returned cursor as the next argument for subsequent pages, if present. No bank records or live orders are changed. Sandbox settlements may be unavailable. Do not use reports as bank-receipt evidence. Production Cashfree remains unimplemented.
