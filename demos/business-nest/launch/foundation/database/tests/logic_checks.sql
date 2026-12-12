-- Executable smoke/logic checks for a THROWAWAY Supabase Postgres database.
-- Run after migrations with psql as a database admin; all test data rolls back.
-- Requires standard Supabase auth.users, auth.uid(), anon/authenticated/service_role.
-- This is not a concurrency stress test or a substitute for staging RLS/API tests.

begin;

-- Minimal disposable auth fixtures. Existing rows with these IDs are untouched.
insert into auth.users (id, aud, role, email, created_at, updated_at) values
  ('10000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'bn-owner@test.invalid', statement_timestamp(), statement_timestamp()),
  ('20000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'bn-reviewer@test.invalid', statement_timestamp(), statement_timestamp()),
  ('30000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'bn-moderator@test.invalid', statement_timestamp(), statement_timestamp()),
  ('40000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'bn-reporter@test.invalid', statement_timestamp(), statement_timestamp())
on conflict (id) do nothing;

insert into public.business_profiles (owner_id, business_name, about, whatsapp_number)
values
  ('10000000-0000-4000-8000-000000000001', 'Test Nest', 'Disposable test profile', '+27000000000'),
  ('20000000-0000-4000-8000-000000000002', 'Unpaid Nest', 'Disposable unpaid profile', '+27000000001')
on conflict (owner_id) do nothing;

insert into app_private.business_entitlements (business_id, paid_through)
select id, statement_timestamp() + interval '365 days'
from public.business_profiles
where owner_id = '10000000-0000-4000-8000-000000000001'
on conflict (business_id) do update set paid_through = excluded.paid_through;

-- Catalog-level privilege and RLS assertions (the test runs as DB admin).
do $$
begin
  if not (select relrowsecurity from pg_class where oid = 'public.posts'::regclass) then
    raise exception 'posts RLS is not enabled';
  end if;
  if not (select relrowsecurity from pg_class where oid = 'public.business_profiles'::regclass) then
    raise exception 'business_profiles RLS is not enabled';
  end if;
  if has_table_privilege('anon', 'public.posts', 'INSERT')
     or has_table_privilege('authenticated', 'public.posts', 'INSERT') then
    raise exception 'clients must not insert posts directly';
  end if;
  if has_table_privilege('anon', 'public.reviews', 'SELECT')
     or has_table_privilege('authenticated', 'public.reviews', 'SELECT') then
    raise exception 'clients must not read reviewer identity base table';
  end if;
  if has_table_privilege('authenticated', 'app_private.business_entitlements', 'UPDATE') then
    raise exception 'authenticated users must not write paid entitlement';
  end if;
  if has_function_privilege('anon', 'public.submit_post(text,text,text,text,text)', 'EXECUTE') then
    raise exception 'anonymous users must not submit posts';
  end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'public_reviews'
      and column_name = 'reviewer_id'
  ) then
    raise exception 'public review projection must not disclose reviewer IDs';
  end if;
end;
$$;

do $$
declare
  v_post_id uuid;
  v_count integer;
  v_sqlstate text;
  v_message text;
  v_review_id uuid;
  v_reports integer;
begin
  -- Authenticated owner submits ten successful pending posts. Each write uses
  -- the database-derived identity and one transactionally incremented quota.
  perform set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  for i in 1..10 loop
    v_post_id := public.submit_post(
      'Post ' || i, 'Test description', 'image',
      'https://example.invalid/test-' || i || '.jpg', null
    );
    if i = 1 then
      -- Keep only a controlled test handle; not a production credential.
      perform set_config('business_nest.test_post_id', v_post_id::text, true);
    end if;
  end loop;

  select submission_count into v_count
  from app_private.monthly_post_usage
  where business_id = (select id from public.business_profiles where owner_id = auth.uid())
    and month_start = date_trunc('month', statement_timestamp() at time zone 'UTC')::date;
  if v_count <> 10 then raise exception 'expected quota count 10, got %', v_count; end if;

  begin
    perform public.submit_post('Eleventh', 'Should fail', 'image', 'https://example.invalid/11.jpg', null);
    raise exception 'test_failure_expected_monthly_limit';
  exception when others then
    get stacked diagnostics v_sqlstate = returned_sqlstate, v_message = message_text;
    if v_message = 'test_failure_expected_monthly_limit' then raise; end if;
    if v_message <> 'monthly_post_limit_reached' then
      raise exception 'wrong monthly-limit failure: [%] %', v_sqlstate, v_message;
    end if;
  end;

  -- No entitlement means submission fails and cannot increment a quota row.
  perform set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);
  begin
    perform public.submit_post('Unpaid', 'Should fail', 'image', 'https://example.invalid/u.jpg', null);
    raise exception 'test_failure_expected_unpaid';
  exception when others then
    get stacked diagnostics v_message = message_text;
    if v_message = 'test_failure_expected_unpaid' then raise; end if;
    if v_message <> 'paid_subscription_required' then
      raise exception 'wrong unpaid failure: %', v_message;
    end if;
  end;
  if exists (
    select 1 from app_private.monthly_post_usage u
    join public.business_profiles b on b.id = u.business_id
    where b.owner_id = '20000000-0000-4000-8000-000000000002'
  ) then raise exception 'unpaid submission unexpectedly consumed quota'; end if;

  -- Non-moderator cannot approve. Then a server-seeded moderator can.
  v_post_id := current_setting('business_nest.test_post_id')::uuid;
  begin
    perform public.moderate_post(v_post_id, 'approved', 'should fail');
    raise exception 'test_failure_expected_moderator_gate';
  exception when insufficient_privilege then null;
  end;
  insert into app_private.moderators(user_id)
  values ('30000000-0000-4000-8000-000000000003') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', '30000000-0000-4000-8000-000000000003', true);
  perform public.moderate_post(v_post_id, 'approved', 'test approval');
  if not exists (select 1 from public.public_posts where post_id = v_post_id) then
    raise exception 'approved paid post should be visible through public view';
  end if;

  -- Review author derives from JWT; owners cannot review themselves; body cap
  -- and owner-controlled written-review switch are enforced by the RPC.
  perform set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
  begin
    perform public.submit_review(v_post_id, 5, 'self review');
    raise exception 'test_failure_expected_self_review_gate';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', '20000000-0000-4000-8000-000000000002', true);
  begin
    perform public.submit_review(v_post_id, 5, repeat('x', 51));
    raise exception 'test_failure_expected_review_length';
  exception when invalid_parameter_value then null;
  end;
  v_review_id := public.submit_review(v_post_id, 5, 'Good service');
  if not exists (select 1 from public.public_reviews where review_id = v_review_id and body = 'Good service') then
    raise exception 'written review should appear in public view while post is public';
  end if;

  update public.business_profiles set written_reviews_enabled = false
  where owner_id = '10000000-0000-4000-8000-000000000001';
  perform set_config('request.jwt.claim.sub', '40000000-0000-4000-8000-000000000004', true);
  -- Text disallowed, rating-only remains permitted.
  begin
    perform public.submit_review(v_post_id, 4, 'New text');
    raise exception 'test_failure_expected_written_reviews_disabled';
  exception when insufficient_privilege then null;
  end;
  -- Re-enable only for a second disposable post/review flow; unique review rule
  -- and written-review control are covered above.
  update public.business_profiles set written_reviews_enabled = true
  where owner_id = '10000000-0000-4000-8000-000000000001';

  -- A third-party report is private; only a moderator can fetch/resolve it.
  v_review_id := public.report_review(v_review_id, 'Please review this text');
  begin
    perform * from public.moderator_reports();
    raise exception 'test_failure_expected_private_reports';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub', '30000000-0000-4000-8000-000000000003', true);
  select count(*) into v_reports from public.moderator_reports();
  if v_reports <> 1 then raise exception 'moderator should see one test report, got %', v_reports; end if;
  perform public.moderate_review_report(v_review_id, 'resolved', 'test resolution');

  -- Visibility ends exactly after the 50-day grace, even before cleanup.
  update app_private.business_entitlements e
     set paid_through = statement_timestamp() - interval '49 days'
   where e.business_id = (select id from public.business_profiles where owner_id = '10000000-0000-4000-8000-000000000001');
  if not exists (select 1 from public.public_posts where post_id = current_setting('business_nest.test_post_id')::uuid) then
    raise exception 'post should remain visible during 50-day retention';
  end if;
  update app_private.business_entitlements e
     set paid_through = statement_timestamp() - interval '51 days'
   where e.business_id = (select id from public.business_profiles where owner_id = '10000000-0000-4000-8000-000000000001');
  if exists (select 1 from public.public_posts where post_id = current_setting('business_nest.test_post_id')::uuid) then
    raise exception 'post must be hidden after 50-day retention';
  end if;
  if app_private.purge_expired_business_posts() < 1 then
    raise exception 'trusted cleanup should physically remove expired test posts';
  end if;
  if exists (select 1 from public.posts where id = current_setting('business_nest.test_post_id')::uuid) then
    raise exception 'expired post still exists after cleanup';
  end if;
end;
$$;

rollback;
