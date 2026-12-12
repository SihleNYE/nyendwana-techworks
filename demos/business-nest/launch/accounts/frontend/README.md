# The Business Nest — business accounts (isolated front end)

This is a real, database-connected account UI intended for a future **staging** setup. It is deliberately separate from `output/business-nest-preview.html` and only writes files inside this `frontend/` folder. The page does not create demo profiles, fake login sessions, sample businesses, posts, or payments.

**Current state:** Supabase is only the provisional technical default already described in the database groundwork. No project URL/key is configured, no account/project has been provisioned, no network account operation has been made from this workspace, no SQL was applied, and no live deployment or payment setup exists. Until an operator sets up a disposable Supabase development project, this page stops with a clear “not connected” message.

## What is implemented

- Email/password signup, mandatory email verification gate, login, logout, reset-link request, recovery-session password change, and clear failure/confirmation states.
- Owner workspace reads exactly one `public.business_profiles` row by `owner_id`; create/update use owner-bound RPCs from migration 003, with server-side identity and a client-side field whitelist. Database RLS remains the security boundary.
- Account email is shown only in the signed-in private workspace and is never used as a public profile field. The existing migration's `business_directory` view exposes the *business WhatsApp number*; the form labels this clearly, defaults public visibility off, and requires an explicit acknowledgement before a profile is made public.
- Responsive, keyboard-usable layout echoing the demo's lapis/navy/gold/cream palette, with accessible form labels, tab semantics, status regions, and field limits aligned to SQL.
- No payment, listing fee, subscription, renewal, post, moderation, or public directory workflow. The R50/month idea is not billed or represented as active.

## Staging setup (not yet performed)

1. Create a **disposable Supabase development project** and review/apply the existing migrations in `output/business-nest-launch/database/` in their documented order, followed by `output/business-nest-accounts/database/migrations/003_account_profiles.sql`. Keep `app_private` out of the API-exposed schemas. Then run the database's disposable-project SQL checks and verify the real authenticated/anon RLS behavior before connecting this page.
2. Enable email/password auth and **email confirmations** in Supabase Auth. Configure working email delivery. Do not disable confirmation. Set the Supabase Site URL and exact allowed redirect URL to the HTTPS account page, for example `https://your-domain.example/business-nest-accounts/frontend/index.html` (plus an exact localhost URL only for local testing). Do not add wildcard redirects.
3. Copy `config.example.js` to `config.js` and set only the project URL and browser **anon/publishable** key. The anon key is intended to be public and must still rely on RLS. **Never use or ask for a service-role/secret key in browser code.** The current `config.js` is an empty placeholder.
4. Serve from localhost for a local front-end preview (for example `python3 -m http.server 8080` from this directory and open `http://localhost:8080/`). The client permits HTTP only for localhost development; use HTTPS for any hosted account page. Email verification/recovery redirects must be explicitly allowed in Supabase Auth.
5. To test a real account, sign up with a mailbox you control, verify it, log in, and create a private profile first. Make it public only after confirming the displayed WhatsApp number is appropriate for customers. Check database rows and RLS using separate owner and non-owner test users.

### Browser SDK supply

The page pins `@supabase/supabase-js` to **2.57.0** from jsDelivr in `index.html`; it fails closed with an explanation if the SDK is unavailable. This is the only runtime third-party script. For a self-hosted/offline build, obtain that exact version through a trusted package source, vendor its UMD distribution as `vendor/supabase.min.js` inside this frontend, change the script URL to that local file, and remove `https://cdn.jsdelivr.net` from the CSP `script-src`. Review/record the file's integrity/hash in your release process; do not load an unpinned `latest` SDK.

## Security and redirect notes

- The browser chooses its own verification/recovery return address: the current page's exact `origin + pathname`. It ignores query-string return URLs. Configure that exact URL in Supabase's redirect allow-list; do not broaden it. This code does not read or print tokens from the URL.
- The CSP meta policy restricts scripts, forms, base URLs and network destinations, but a meta CSP cannot enforce `frame-ancestors`. Set an HTTP response header on the hosting server, e.g. `Content-Security-Policy: frame-ancestors 'none'; X-Content-Type-Options: nosniff; Referrer-Policy: no-referrer`. The existing meta CSP should be reviewed for the final host/API endpoints.
- The public anon key is not a secret; server/service-role keys must never enter `config.js`, browser bundles, logs, or HTML. Auth/RLS must be tested server-side before real accounts are invited.
- Profile/customer text is assigned using form value or `textContent` sinks; do not add HTML rendering of owner-provided values. The account interface is not the public directory and does not publish or preview contact data.
- The database groundwork leaves billing semantics and backend payment handling unresolved. No payment controls or subscription flags are present here. Profile visibility is not proof of payment.

## Tests

This folder has no npm runtime dependencies. From this directory, run:

```sh
npm test
```

The Node built-in tests use mocked auth and a mocked Supabase query builder. They cover signup confirmation, unverified-user rejection, recovery, logout, profile-field bounds, owner filters, allowed-column writes, redirect/CSP checks, and safe DOM sink usage. They do not replace a Supabase staging integration test, SQL/RLS test, browser accessibility audit, email-delivery test, security review, or production readiness check.
