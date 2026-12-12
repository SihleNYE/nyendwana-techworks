# Business Nest — Paystack integration groundwork

Isolated Python-standard-library integration code for backend payment groundwork. **Not deployed, not connected to a Paystack account, and not production-ready by itself.** No live/test keys, real customer data, frontend, database adapter, or provider request is included. Unit tests use mocked transport only.

## Implemented

- Backend-only transaction initialization for a **single manual R50.00 ZAR payment** (Paystack subunit amount `5000`), including server-generated reference and `business_id`, purpose, and `billing_mode=manual` metadata.
- Pending order is durably recorded through a required store interface before a checkout URL is returned. Provider initialization failing, persistence failing, or mismatched response fails closed.
- Server-to-server transaction verification through Paystack's verify endpoint. Payment evidence is accepted only when the provider returns success and the local expected reference, exact amount, ZAR currency, business ID, purpose, and manual mode all match. Lower payment is rejected.
- Webhook signature verification against exact raw request bytes. Supports current `Paystack-Signature` (timestamped HMAC-SHA512, 300-second tolerance and rotation `v1` values) and deprecated `X-Paystack-Signature` during migration. A present-but-invalid current header never falls back to the legacy header.
- For `charge.success`, a signed webhook is only a trigger: the library re-verifies the transaction with Paystack before recording a verified-payment fact. A webhook event has a SHA-256 idempotency key and must pass through the persistence contract. Busy event claims return retryable `503`; invalid signature returns `401`.
- No client callback is treated as payment proof. There is no access activation function.

## Explicitly not implemented

- **Automatic renewal/subscriptions:** no plan creation, plan code, subscription creation, saved-card/authorization handling, recurring billing, cancellation, or subscription event lifecycle is implemented. Do not advertise this as automatic renewal. Paystack's documented subscription flow uses a plan; including a plan on transaction initialization overrides the amount field. The code deliberately sends no plan.
- Trio chose a fresh month from renewal payment, with no back fees, and renewal during the 50-day window should restore posting and keep existing posts. Exact calendar-month boundary and automatic retry scheduling need technical clarification. This code does not implement the chosen rule, extend/expire access, or apply the 50-day post-expiry visibility rule. `VerifiedPayment` is a verified ledger fact, not entitlement.
- No database schema/adapter, HTTP route, account ownership/session checks, operational webhook endpoint, monitoring/reconciliation UI, email notifications, refunds/disputes, or production hardening review.
- No live or test payment has been initialized; there are no credentials or actual provider calls in tests.

## Integration contract before any deployment

1. **Runtime secrets:** supply `PAYSTACK_SECRET_KEY` only from a server-side secret manager/environment. `PaystackClient.from_env()` reads it at runtime. Never put secret keys in browser code, source control, logs, error responses, or chat. Separately configure the dashboard-generated webhook signing secret(s) (`whsec_...`) for the correct Paystack mode; pass them as `signing_secrets`. Keep the legacy secret-key signature path only until the current signing-secret header is active. Do not log either.
2. **Persistent adapter:** implement `PaymentStore` using a transactional database. Enforce unique pending transaction references. `claim_webhook_event(event_key)` must atomically return `claimed`, `done`, or `busy`; claims need an expiring lease so a crash can be recovered. `complete_webhook_event(event_key, payment)` must atomically store a unique verified-payment ledger row and mark the event done, without provisioning access. `release_webhook_event` releases a failed attempt. Store expected business ID, amount, currency, purpose and mode server-side; never accept those expected values from the browser or webhook as authoritative.
3. **HTTP boundary:** expose a server-side POST webhook endpoint, enforce a small request-body limit, preserve raw bytes before JSON parsing, pass them to `handle_webhook`, and return its status. Do not trust the callback query parameter or browser success screen; any callback route must call `verify_payment` with an existing server-side pending reference and must authenticate/authorize the requesting business as appropriate. A callback is only a prompt to verify.
4. **Entitlement policy:** implement the chosen fresh-month renewal and 50-day retention rules, clarifying calendar boundary and retry details before granting access. Only a verified ledger fact plus a separately reviewed entitlement policy/transaction may change access. A valid payment alone must not invent a billing period.
5. **Manual vs automatic:** this package covers only one-off/manual collection groundwork. To implement auto-renew later, first decide the exact plan interval, amount/currency, billing start/renewal semantics, consent/disclosure, failed-payment grace, cancellation and event handling; create/configure a test-mode plan and test the official subscription flow separately. Do not pass a plan code into this manual initializer.
6. **Go-live gate:** add a production database adapter and route, configure the correct mode's credentials and webhook signing secret in a secret manager, complete test-mode end-to-end tests and replay/duplicate/concurrency tests, review privacy/security and Paystack account configuration, then separately approve live activation. Nothing here initiates payment or activates anything by itself.

## Run the isolated tests

From this directory:

```sh
python3 -m unittest -v
```

The test transport is mocked and contains placeholder strings only.

## Official Paystack references used

- [Transaction API](https://docs-v2.paystack.com/api/transaction/) — backend transaction initialization, amount in currency subunits, metadata, reference, and server verify endpoint.
- [Webhooks](https://paystack.com/docs/payments/webhooks/) — webhook event delivery and signature guidance.
- [Webhook signature verification (Paystack v2 documentation)](https://paystack.com/docs/v2/ke/developer-tools/integration/webhooks) — raw-body signature verification, timestamped `Paystack-Signature`, rotation values, and deprecated `X-Paystack-Signature` migration behavior.
- [Subscriptions](https://paystack.com/docs/payments/subscriptions/) — plans, interval/amount, subscription creation, and recurring billing behavior. Consult current dashboard/account requirements before implementation.
