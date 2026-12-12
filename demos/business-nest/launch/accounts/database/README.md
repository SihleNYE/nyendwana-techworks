# Business Nest — account/profile database overlay

**Development-only SQL deliverable.** This adds owner account-profile onboarding to the existing provisional Supabase/Postgres design. It does not create a project, deploy a migration, provision Auth users, configure credentials, wire payments, or modify the original database/frontend.

## Apply order

On a new disposable Supabase development project only:

1. `output/business-nest-launch/database/migrations/001_tables.sql`
2. `output/business-nest-launch/database/migrations/002_security_and_api.sql`
3. `output/business-nest-accounts/database/migrations/003_account_profiles.sql`

`003_account_profiles.sql` is a safe overlay, not a replacement: it revokes the original direct profile insert/update grants and adds narrowly scoped owner RPCs. Keep `app_private` out of Supabase's exposed API schemas. Do not apply to production or a project containing real data without a reviewed migration/backup plan.

Run `output/business-nest-accounts/database/tests/account_profile_checks.sql` as a database admin on a throwaway project after all three migrations. It inserts disposable `auth.users` rows inside a transaction and rolls back. Existing source `tests/logic_checks.sql` remains unchanged and can be run separately. Neither SQL test has been executed against a live Supabase/Postgres instance here.

## Signup and owner-profile contract

- Sign up / sign in through Supabase Auth. Auth email verification/session policy remains a Supabase Auth configuration decision; wait until the user has an authenticated session before calling profile RPCs.
- Ignore `user_metadata` and all browser-provided owner IDs, roles, moderator flags, and payment claims. `auth.uid()` from the verified JWT is the only identity source in the database.
- First profile creation: authenticated `supabase.rpc('create_business_profile', { p_business_name, p_whatsapp_number, p_about, p_publicly_visible, p_written_reviews_enabled })`. `p_about` defaults to `''`; preferences default true if omitted. Returns the new `business_profiles.id` UUID. A second profile for the same account fails due to the unique owner constraint.
- Edit profile: authenticated `supabase.rpc('update_business_profile', { p_business_name, p_whatsapp_number, p_about, p_publicly_visible, p_written_reviews_enabled })`. Send all five editable values; returns void. There is deliberately no target owner/business ID parameter. Only the caller's profile can be updated.
- Read the owner's own profile from `business_profiles` with a normal authenticated SELECT; RLS allows only the owner or trusted moderator. Prefer selecting explicit columns, e.g. `id,business_name,about,whatsapp_number,publicly_visible,written_reviews_enabled,created_at`. Auth email is never in the business profile table or public projection; fetch a user's own email through the Auth client if UI needs it, never through a directory query.
- For anonymous or signed-in customer browsing, query only `business_directory`, `public_posts`, `public_reviews`, and `public_post_like_counts`. They expose selected fields, not auth IDs, email, entitlement/billing data, moderation identity, or reports. Customer browsing needs no account. The overlay also gates directory visibility on `publicly_visible` plus a trusted entitlement still within the existing 50-day grace window; creating a profile alone cannot create a free public listing.
- No direct client INSERT/UPDATE/DELETE is granted on `business_profiles`; do not build the onboarding UI around table mutations. No client grant exists for entitlement, quota, moderator, report, or moderation tables.

## Existing post eligibility/API

After profile creation, the existing `public.submit_post(p_title, p_description, p_media_kind, p_media_url, p_price_label default null)` RPC takes no owner or business ID. It obtains the business from `auth.uid()`, requires a trusted `paid_through > statement_timestamp()` entitlement, atomically allows at most 10 submissions per UTC month, and creates posts as `pending`. Rejected/deleted submissions still use a quota slot. No profile RPC creates or changes an entitlement. Only a trusted backend/operator can provision billing entitlement; never expose a Supabase service-role key in the browser.

Other existing methods remain as documented in the original database README: `moderate_post`, `submit_review`, `report_review`, `moderator_reports`, and `moderate_review_report`. Moderator membership is private and trusted-operator-managed. Profile owners cannot approve posts or grant themselves moderator/subscription status. `publicly_visible` is only the owner's directory visibility preference; changing it does not create paid entitlement or make a post approved.

## Security notes / limits

- The owner RPCs are `SECURITY DEFINER`, use an empty `search_path`, validate the existing schema's field limits, reject null identity, and derive identity only from `auth.uid()`. Only `authenticated` can execute them. They accept no owner id, profile id, payment state, or moderation state.
- The original schema has no business email field; the public directory intentionally includes the business WhatsApp number because this is a customer contact listing. Owners can choose whether a profile appears in the directory with `publicly_visible`.
- This overlay does not add an Auth trigger: account signup and business-profile creation are separate operations, so incomplete onboarding can be retried after authentication.
- Existing post/media implementation remains provisional. Media URL shape checks do not validate ownership, storage permissions, video size/duration, compression, or safety. Payment/webhook semantics, moderator provisioning, storage, notices, deployment, production RLS/API tests, and multi-connection quota tests remain unimplemented.
- `account_profile_checks.sql` simulates JWT claims and database roles with `SET ROLE` on Supabase, but it is not a live Auth flow or a substitute for REST/RLS tests on staging. There is no staging project or real user account in this work.
