# Frontend/API contract — account profiles

Client uses the normal Supabase URL + public anon key and the Supabase Auth session. **Never include service-role credentials in frontend code.** Auth email is managed by Supabase Auth, not copied into a Business Nest table.

## Auth and onboarding

1. `supabase.auth.signUp({ email, password })` (or the configured provider). Treat returned user metadata as untrusted. If email confirmation is enabled and there is no session yet, ask the user to verify/sign in before profile creation.
2. With a signed-in session, call:

```js
const { data: businessId, error } = await supabase.rpc('create_business_profile', {
  p_business_name: name,
  p_whatsapp_number: whatsapp,
  p_about: about,                          // optional; defaults to ''
  p_publicly_visible: publiclyVisible,    // optional; defaults to true
  p_written_reviews_enabled: reviewsOn    // optional; defaults to true
})
```

Success returns a UUID. There is no argument for auth UID, owner ID, business ID, subscription, role, or moderator status. One profile per Auth user. If profile creation returns `authentication_required`, no valid JWT/session was presented. If it returns `business_profile_already_exists`, load the existing own profile instead of retrying creation.

## Profile read/edit

Owner reads their own profile:

```js
const { data, error } = await supabase
  .from('business_profiles')
  .select('id,business_name,about,whatsapp_number,publicly_visible,written_reviews_enabled,created_at')
  .maybeSingle()
```

RLS returns only the caller's own profile (or moderator rows for trusted moderator sessions). No email is stored in this table. Do not request `owner_id` for UI needs.

Owner edit is a full replacement of editable fields:

```js
const { error } = await supabase.rpc('update_business_profile', {
  p_business_name: name,
  p_whatsapp_number: whatsapp,
  p_about: about,
  p_publicly_visible: publiclyVisible,
  p_written_reviews_enabled: reviewsOn
})
```

There is no target ID; the database updates only `owner_id = auth.uid()`. A missing own profile returns `business_profile_required`. Do not issue direct table INSERT/UPDATE/DELETE; the migration revokes those client grants.

## Public customer browsing

No login required. Read-only views:

- `business_directory`: `business_id,business_name,about,whatsapp_number` for profiles with `publicly_visible = true` and a trusted paid-through entitlement still within the 50-day grace period. Creating a profile alone does not publish an unpaid listing; the entry disappears after the grace boundary.
- `public_posts`: approved post fields for eligible/public profiles (existing paid-through + 50-day rule).
- `public_reviews`: public rating/text/timestamp only; no reviewer ID.
- `public_post_like_counts`: per-post aggregate only.

The directory intentionally shows the business WhatsApp contact. None of these views returns an auth email, owner/reviewer/report identity, entitlement, or moderation data. Public visibility setting controls directory visibility; it is not a subscription or post-approval flag.

## Post and moderation API (existing baseline)

Authenticated owner submits a post using `rpc('submit_post', { p_title, p_description, p_media_kind, p_media_url, p_price_label })`; do not send `business_id` or status. The RPC derives ownership from `auth.uid()`, requires server-maintained active paid entitlement, enforces the 10/UTC-month quota, and returns a post UUID in `pending` status. Profile creation is free account onboarding and does not grant paid eligibility. Owners cannot call moderator functions successfully unless separately trusted and seeded as moderators by an operator.

## Expected errors

- `authentication_required` (`28000`): no authenticated UID.
- `business_profile_already_exists` (`23505`): this Auth account already has its single profile.
- `business_name_must_be_1_to_100_characters`, `whatsapp_number_must_be_1_to_32_characters`, `about_must_be_at_most_1000_characters`, `profile_preferences_required` (`22023`): invalid profile input.
- `business_profile_required` (`P0002`): update attempted before creating a profile.

Use Supabase's `error.code` and `error.message` for UI mapping; do not treat client-side validation as authoritative.
