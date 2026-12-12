

-- Ratings need authentication; the only written text is optional and <= 50 chars.
-- The author is always auth.uid(), never a caller-supplied identity.
create or replace function public.submit_review(
  p_post_id uuid,
  p_rating smallint,
  p_body text default null
)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_business_id uuid;
  v_owner_id uuid;
  v_written_enabled boolean;
  v_review_id uuid;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_rating is null or p_rating not between 1 and 5 then
    raise exception 'invalid_rating' using errcode = '22023';
  end if;
  if p_body is not null and (char_length(btrim(p_body)) not between 1 and 50) then
    raise exception 'review_must_be_1_to_50_characters' using errcode = '22023';
  end if;

  select p.business_id, b.owner_id, b.written_reviews_enabled
    into v_business_id, v_owner_id, v_written_enabled
  from public.posts p
  join public.business_profiles b on b.id = p.business_id
  where p.id = p_post_id and app_private.post_is_public(p.id);
  if v_business_id is null then
    raise exception 'public_post_not_found' using errcode = 'P0002';
  end if;
  if v_owner_id = v_user_id then
    raise exception 'business_owner_cannot_review_own_post' using errcode = '42501';
  end if;
  if p_body is not null and not v_written_enabled then
    raise exception 'written_reviews_disabled' using errcode = '42501';
  end if;

  insert into public.reviews (post_id, reviewer_id, rating, body)
  values (p_post_id, v_user_id, p_rating, p_body)
  returning id into v_review_id;
  return v_review_id;
end;
$$;

create or replace function public.report_review(p_review_id uuid, p_reason text)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_report_id uuid;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 1 and 300 then
    raise exception 'report_reason_must_be_1_to_300_characters' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.reviews r
    where r.id = p_review_id and r.body is not null
      and app_private.post_is_public(r.post_id)
  ) then
    raise exception 'public_written_review_not_found' using errcode = 'P0002';
  end if;

  insert into app_private.review_reports (review_id, reporter_id, reason)
  values (p_review_id, v_user_id, p_reason)
  returning id into v_report_id;
  return v_report_id;
end;
$$;

-- Moderators see only this explicit report projection through a role-checking RPC.
create or replace function public.moderator_reports()
returns table (
  report_id uuid,
  review_id uuid,
  post_id uuid,
  rating smallint,
  review_body text,
  reporter_id uuid,
  reason text,
  report_status text,
  reported_at timestamptz,
  handled_by uuid,
  handled_at timestamptz,
  resolution_note text
)
language plpgsql stable security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not app_private.is_moderator() then
    raise exception 'moderator_required' using errcode = '42501';
  end if;
  return query
  select rr.id, rr.review_id, r.post_id, r.rating, r.body, rr.reporter_id,
         rr.reason, rr.status, rr.created_at, rr.handled_by, rr.handled_at,
         rr.resolution_note
  from app_private.review_reports rr
  join public.reviews r on r.id = rr.review_id
  order by rr.created_at;
end;
$$;

create or replace function public.moderate_review_report(
  p_report_id uuid,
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
  if p_decision is null or p_decision not in ('resolved', 'dismissed') then
    raise exception 'invalid_report_decision' using errcode = '22023';
  end if;
  if p_note is not null and char_length(p_note) > 500 then
    raise exception 'resolution_note_too_long' using errcode = '22023';
  end if;

  update app_private.review_reports
     set status = p_decision,
         handled_by = v_moderator_id,
         handled_at = statement_timestamp(),
         resolution_note = p_note
   where id = p_report_id and status = 'open';
  if not found then
    raise exception 'open_report_not_found' using errcode = 'P0002';
  end if;
end;
$$;

-- Trusted scheduled cleanup only. Visibility is already denied by RLS/view
-- exactly at paid_through + 50 days; this physically removes retained posts and
-- cascades their likes/reviews/reports when a trusted scheduler invokes it.
create or replace function app_private.purge_expired_business_posts()
returns bigint
language plpgsql security definer
set search_path = ''
as $$
declare
  v_deleted bigint;
begin
  delete from public.posts p
  using app_private.business_entitlements e
  where e.business_id = p.business_id
    and e.paid_through + interval '50 days' <= statement_timestamp();
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.submit_post(text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.moderate_post(uuid, text, text) from public, anon, authenticated;
revoke all on function public.submit_review(uuid, smallint, text) from public, anon, authenticated;
revoke all on function public.report_review(uuid, text) from public, anon, authenticated;
revoke all on function public.moderator_reports() from public, anon, authenticated;
revoke all on function public.moderate_review_report(uuid, text, text) from public, anon, authenticated;
revoke all on function app_private.purge_expired_business_posts() from public, anon, authenticated;
grant execute on function public.submit_post(text, text, text, text, text) to authenticated;
grant execute on function public.moderate_post(uuid, text, text) to authenticated;
grant execute on function public.submit_review(uuid, smallint, text) to authenticated;
grant execute on function public.report_review(uuid, text) to authenticated;
grant execute on function public.moderator_reports() to authenticated;
grant execute on function public.moderate_review_report(uuid, text, text) to authenticated;
grant usage on schema app_private to service_role;
grant select, insert, update, delete on app_private.business_entitlements to service_role;
grant execute on function app_private.purge_expired_business_posts() to service_role;

comment on function public.submit_post(text, text, text, text, text) is 'Authenticated-only; derives owner from JWT, requires private paid-through entitlement, atomically enforces 10 UTC-month submissions, and creates pending content.';
comment on function public.moderate_post(uuid, text, text) is 'Only server-seeded moderators may approve or reject a pending post.';
comment on function app_private.purge_expired_business_posts() is 'Trusted scheduled cleanup; visibility expires at paid_through + 50 days even before physical deletion.';
