-- Private helpers, row policies, safe public views, and controlled write RPCs.
-- Keep app_private out of Supabase's exposed API schemas.

-- Security-definer helpers are deliberately in a non-REST schema. They read
-- private tables without granting callers direct access to those tables.
create or replace function app_private.is_moderator()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from app_private.moderators m
    where m.user_id = (select auth.uid())
  );
$$;

create or replace function app_private.owns_business(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.business_profiles b
    where b.id = p_business_id and b.owner_id = (select auth.uid())
  );
$$;

create or replace function app_private.owns_post_business(p_post_id uuid, p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.posts p
    join public.business_profiles b on b.id = p.business_id
    where p.id = p_post_id and b.owner_id = p_user_id
  );
$$;

create or replace function app_private.post_is_public(p_post_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.posts p
    join public.business_profiles b on b.id = p.business_id
    join app_private.business_entitlements e on e.business_id = b.id
    where p.id = p_post_id
      and p.status = 'approved'
      and b.publicly_visible
      and e.paid_through + interval '50 days' > statement_timestamp()
  );
$$;

revoke all on function app_private.is_moderator() from public, anon, authenticated;
revoke all on function app_private.owns_business(uuid) from public, anon, authenticated;
revoke all on function app_private.owns_post_business(uuid, uuid) from public, anon, authenticated;
revoke all on function app_private.post_is_public(uuid) from public, anon, authenticated;
grant usage on schema app_private to anon, authenticated;
grant execute on function app_private.is_moderator() to anon, authenticated;
grant execute on function app_private.owns_business(uuid) to anon, authenticated;
grant execute on function app_private.owns_post_business(uuid, uuid) to anon, authenticated;
grant execute on function app_private.post_is_public(uuid) to anon, authenticated;

-- Profiles are private in the base table; the directory view below is the only
-- anonymous-facing projection. Owners and moderators can read the base row.
create policy business_profiles_owner_and_moderator_read
  on public.business_profiles for select to authenticated
  using (owner_id = (select auth.uid()) or app_private.is_moderator());
create policy business_profiles_owner_insert
  on public.business_profiles for insert to authenticated
  with check (owner_id = (select auth.uid()));
create policy business_profiles_owner_update
  on public.business_profiles for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy posts_controlled_read
  on public.posts for select to anon, authenticated
  using (
    app_private.post_is_public(id)
    or app_private.owns_business(business_id)
    or app_private.is_moderator()
  );

-- No direct review SELECT/INSERT/UPDATE/DELETE policies: reviews are read via a
-- privacy-preserving view and written only through submit_review().
create policy post_likes_owner_insert
  on public.post_likes for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and app_private.post_is_public(post_id)
    and not app_private.owns_post_business(post_id, (select auth.uid()))
  );
create policy post_likes_owner_delete
  on public.post_likes for delete to authenticated
  using (user_id = (select auth.uid()));

-- These views intentionally omit auth user IDs, private entitlement data,
-- moderation state/identity, reviewer identity, reporter identity, and reports.
create or replace view public.business_directory
with (security_barrier = true) as
  select b.id as business_id, b.business_name, b.about, b.whatsapp_number
  from public.business_profiles b
  where b.publicly_visible;

create or replace view public.public_posts
with (security_barrier = true) as
  select p.id as post_id, p.business_id, p.title, p.description, p.price_label,
         p.media_kind, p.media_url, p.created_at
  from public.posts p
  where p.status = 'approved' and app_private.post_is_public(p.id);

create or replace view public.public_reviews
with (security_barrier = true) as
  select r.id as review_id, r.post_id, r.rating, r.body, r.created_at
  from public.reviews r
  where app_private.post_is_public(r.post_id);

create or replace view public.public_post_like_counts
with (security_barrier = true) as
  select l.post_id, count(*)::bigint as like_count
  from public.post_likes l
  where app_private.post_is_public(l.post_id)
  group by l.post_id;

revoke all on public.business_directory, public.public_posts,
  public.public_reviews, public.public_post_like_counts from public, anon, authenticated;
grant select on public.business_directory, public.public_posts,
  public.public_reviews, public.public_post_like_counts to anon, authenticated;

-- Base table grants: no owner write path can alter IDs, status, or timestamps.
revoke all on public.business_profiles from public, anon, authenticated;
revoke all on public.posts from public, anon, authenticated;
revoke all on public.reviews from public, anon, authenticated;
revoke all on public.post_likes from public, anon, authenticated;
grant select on public.business_profiles to authenticated;
grant insert (owner_id, business_name, about, whatsapp_number, publicly_visible,
              written_reviews_enabled) on public.business_profiles to authenticated;
grant update (business_name, about, whatsapp_number, publicly_visible,
              written_reviews_enabled) on public.business_profiles to authenticated;
grant select on public.posts to anon, authenticated;
grant insert (post_id, user_id), delete on public.post_likes to authenticated;

-- Atomic, fail-closed post submission. The identity is derived only from JWT;
-- paid access is read from trusted private entitlements; UTC calendar-month
-- counter updates serialize on one quota row under concurrent calls.
create or replace function public.submit_post(
  p_title text,
  p_description text,
  p_media_kind text,
  p_media_url text,
  p_price_label text default null
)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_business_id uuid;
  v_month_start date;
  v_post_id uuid;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  select b.id into v_business_id
  from public.business_profiles b
  where b.owner_id = v_user_id;
  if v_business_id is null then
    raise exception 'business_profile_required' using errcode = 'P0001';
  end if;

  if not exists (
    select 1 from app_private.business_entitlements e
    where e.business_id = v_business_id
      and e.paid_through > statement_timestamp()
  ) then
    raise exception 'paid_subscription_required' using errcode = 'P0001';
  end if;

  v_month_start := date_trunc('month', statement_timestamp() at time zone 'UTC')::date;
  insert into app_private.monthly_post_usage (business_id, month_start, submission_count)
  values (v_business_id, v_month_start, 0)
  on conflict (business_id, month_start) do nothing;

  update app_private.monthly_post_usage
     set submission_count = submission_count + 1
   where business_id = v_business_id
     and month_start = v_month_start
     and submission_count < 10;
  if not found then
    raise exception 'monthly_post_limit_reached' using errcode = 'P0001';
  end if;

  insert into public.posts (business_id, title, description, media_kind, media_url, price_label)
  values (v_business_id, p_title, p_description, p_media_kind, p_media_url, p_price_label)
  returning id into v_post_id;

  return v_post_id;
end;
$$;

-- Only moderator IDs seeded in app_private.moderators can change pending posts.
create or replace function public.moderate_post(
  p_post_id uuid,
  p_decision text,
  p_note text default null
)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_moderator_id uuid := auth.uid();
begin
  if v_moderator_id is null or not app_private.is_moderator() then
    raise exception 'moderator_required' using errcode = '42501';
  end if;
  if p_decision is null or p_decision not in ('approved', 'rejected') then
    raise exception 'invalid_moderation_decision' using errcode = '22023';
  end if;
  if p_note is not null and char_length(p_note) > 500 then
    raise exception 'moderation_note_too_long' using errcode = '22023';
  end if;

  update public.posts p
     set status = p_decision
   where p.id = p_post_id and p.status = 'pending';
  if not found then
    raise exception 'pending_post_not_found' using errcode = 'P0002';
  end if;

  insert into app_private.moderation_events (post_id, moderator_id, decision, note)
  values (p_post_id, v_moderator_id, p_decision, p_note);
end;
$$;
