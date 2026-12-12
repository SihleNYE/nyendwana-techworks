-- The Business Nest: authenticated business-owner profile onboarding.
-- Apply only AFTER the original 001_tables.sql and 002_security_and_api.sql.
-- This overlay does not provision Supabase, accounts, secrets, billing, or moderators.

begin;

-- The original migration granted profile INSERT/UPDATE at column level. Remove
-- those direct client write paths: identity is supplied only by auth.uid() in
-- the RPCs below, never by browser input or user-editable auth metadata.
revoke insert, update, delete, truncate, references, trigger
  on table public.business_profiles from public, anon, authenticated;
-- Table-level REVOKE does not necessarily clear column grants made by 002.
revoke insert (owner_id, business_name, about, whatsapp_number, publicly_visible, written_reviews_enabled),
       update (business_name, about, whatsapp_number, publicly_visible, written_reviews_enabled)
  on table public.business_profiles from public, anon, authenticated;
revoke all on table app_private.business_entitlements from public, anon, authenticated;
revoke all on table app_private.moderators from public, anon, authenticated;
revoke all on table app_private.monthly_post_usage from public, anon, authenticated;
revoke all on table app_private.review_reports from public, anon, authenticated;
revoke all on table app_private.moderation_events from public, anon, authenticated;

-- Keep authenticated read of the caller's own base profile (and trusted
-- moderator reads) under the original RLS policy. The public directory remains
-- the filtered view, not this owner_id-bearing table.
grant select on table public.business_profiles to authenticated;

-- A paid listing remains discoverable through the same 50-day grace window as
-- its approved posts. Profile creation alone must not create an unpaid public
-- listing; a trusted billing sync must have provisioned the entitlement.
create or replace view public.business_directory
with (security_barrier = true) as
  select b.id as business_id, b.business_name, b.about, b.whatsapp_number
  from public.business_profiles b
  where b.publicly_visible
    and exists (
      select 1 from app_private.business_entitlements e
      where e.business_id = b.id
        and e.paid_through + interval '50 days' > statement_timestamp()
    );

-- No profile id, owner id, subscription, moderator flag, or role is accepted.
-- One profile per auth.users account is enforced by the existing UNIQUE(owner_id).
create or replace function public.create_business_profile(
  p_business_name text,
  p_whatsapp_number text,
  p_about text default '',
  p_publicly_visible boolean default true,
  p_written_reviews_enabled boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_business_id uuid;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_business_name is null or char_length(btrim(p_business_name)) not between 1 and 100 then
    raise exception 'business_name_must_be_1_to_100_characters' using errcode = '22023';
  end if;
  if p_whatsapp_number is null or char_length(btrim(p_whatsapp_number)) not between 1 and 32 then
    raise exception 'whatsapp_number_must_be_1_to_32_characters' using errcode = '22023';
  end if;
  if p_about is null or char_length(p_about) > 1000 then
    raise exception 'about_must_be_at_most_1000_characters' using errcode = '22023';
  end if;
  if p_publicly_visible is null or p_written_reviews_enabled is null then
    raise exception 'profile_preferences_required' using errcode = '22023';
  end if;

  insert into public.business_profiles
    (owner_id, business_name, about, whatsapp_number, publicly_visible, written_reviews_enabled)
  values
    (v_user_id, btrim(p_business_name), p_about, btrim(p_whatsapp_number),
     p_publicly_visible, p_written_reviews_enabled)
  returning id into v_business_id;

  return v_business_id;
exception
  when unique_violation then
    raise exception 'business_profile_already_exists' using errcode = '23505';
end;
$$;

-- Full replacement update: caller must submit all editable fields. Ownership is
-- selected only by auth.uid(); no target business/user id is accepted.
create or replace function public.update_business_profile(
  p_business_name text,
  p_whatsapp_number text,
  p_about text,
  p_publicly_visible boolean,
  p_written_reviews_enabled boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_business_name is null or char_length(btrim(p_business_name)) not between 1 and 100 then
    raise exception 'business_name_must_be_1_to_100_characters' using errcode = '22023';
  end if;
  if p_whatsapp_number is null or char_length(btrim(p_whatsapp_number)) not between 1 and 32 then
    raise exception 'whatsapp_number_must_be_1_to_32_characters' using errcode = '22023';
  end if;
  if p_about is null or char_length(p_about) > 1000 then
    raise exception 'about_must_be_at_most_1000_characters' using errcode = '22023';
  end if;
  if p_publicly_visible is null or p_written_reviews_enabled is null then
    raise exception 'profile_preferences_required' using errcode = '22023';
  end if;

  update public.business_profiles
     set business_name = btrim(p_business_name),
         whatsapp_number = btrim(p_whatsapp_number),
         about = p_about,
         publicly_visible = p_publicly_visible,
         written_reviews_enabled = p_written_reviews_enabled
   where owner_id = v_user_id;
  if not found then
    raise exception 'business_profile_required' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.create_business_profile(text, text, text, boolean, boolean)
  from public, anon, authenticated;
revoke all on function public.update_business_profile(text, text, text, boolean, boolean)
  from public, anon, authenticated;
grant execute on function public.create_business_profile(text, text, text, boolean, boolean)
  to authenticated;
grant execute on function public.update_business_profile(text, text, text, boolean, boolean)
  to authenticated;

comment on function public.create_business_profile(text, text, text, boolean, boolean) is
  'Authenticated onboarding. Owner is always auth.uid(); accepts no identity, role, moderator, or entitlement input.';
comment on function public.update_business_profile(text, text, text, boolean, boolean) is
  'Authenticated full profile edit. Target owner is always auth.uid(); subscription and moderation are not editable.';

commit;
