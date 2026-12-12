-- Rollback-only account/RLS smoke checks for a THROWAWAY Supabase database.
-- Run after original 001 + 002 and overlay 003, as a database admin with
-- permission to insert disposable auth.users fixtures and SET ROLE.
-- This simulates PostgREST JWT claims; it is not a real Auth signup or staging test.

begin;

insert into auth.users (id, aud, role, email, created_at, updated_at) values
  ('51000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'bn-account-a@test.invalid', statement_timestamp(), statement_timestamp()),
  ('52000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'bn-account-b@test.invalid', statement_timestamp(), statement_timestamp())
on conflict (id) do nothing;

do $$
begin
  if has_table_privilege('authenticated', 'public.business_profiles', 'INSERT')
     or has_table_privilege('authenticated', 'public.business_profiles', 'UPDATE')
     or has_column_privilege('authenticated', 'public.business_profiles', 'owner_id', 'INSERT')
     or has_column_privilege('authenticated', 'public.business_profiles', 'business_name', 'UPDATE') then
    raise exception 'clients must use profile RPCs, not direct profile writes';
  end if;
  if has_table_privilege('anon', 'public.business_profiles', 'SELECT') then
    raise exception 'anonymous users must use the filtered directory view';
  end if;
  if has_table_privilege('authenticated', 'app_private.business_entitlements', 'INSERT')
     or has_table_privilege('authenticated', 'app_private.business_entitlements', 'UPDATE')
     or has_table_privilege('authenticated', 'app_private.moderators', 'INSERT') then
    raise exception 'client must not grant entitlement or moderator status';
  end if;
  if has_function_privilege('anon', 'public.create_business_profile(text,text,text,boolean,boolean)', 'EXECUTE')
     or has_function_privilege('anon', 'public.update_business_profile(text,text,text,boolean,boolean)', 'EXECUTE') then
    raise exception 'anonymous users must not call owner profile RPCs';
  end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'business_directory'
      and column_name in ('owner_id', 'email', 'subscription_status', 'paid_through')
  ) then
    raise exception 'public profile projection leaks private identity/billing fields';
  end if;
end;
$$;

-- Simulated account A: identity derives from auth.uid(), profile created once.
select set_config('request.jwt.claim.sub', '51000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claims', '{"sub":"51000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select public.create_business_profile('Account A Shop', '+27123456789', 'A public profile', true, true);

-- Caller cannot pass another owner's id to create/update. The only profile is
-- bound to JWT identity; a second creation by this same UID fails closed.
do $$
declare
  v_owner uuid;
  v_profiles integer;
begin
  select owner_id into v_owner from public.business_profiles where business_name = 'Account A Shop';
  if v_owner is distinct from auth.uid() then
    raise exception 'profile owner must equal auth.uid()';
  end if;
  select count(*) into v_profiles from public.business_profiles where owner_id = auth.uid();
  if v_profiles <> 1 then raise exception 'expected one profile for authenticated owner'; end if;
  begin
    perform public.create_business_profile('Impersonation', '+27000000000', '', true, true);
    raise exception 'expected duplicate owner profile rejection';
  exception when unique_violation then null;
  end;
end;
$$;

select public.update_business_profile('Account A Shop Edited', '+27123456789', 'Edited safely', true, false);
do $$
begin
  if not exists (
    select 1 from public.business_profiles
    where owner_id = auth.uid() and business_name = 'Account A Shop Edited'
      and about = 'Edited safely' and written_reviews_enabled = false
  ) then raise exception 'owner profile edit did not persist'; end if;
  if exists (select 1 from public.business_profiles where owner_id = '52000000-0000-4000-8000-000000000002') then
    raise exception 'account A created account B profile';
  end if;
end;
$$;
reset role;

-- Account/profile creation alone grants no public listing or paid access. This
-- trusted-admin fixture represents a billing sync only for the disposable test.
do $$
begin
  if exists (select 1 from public.business_directory where business_name = 'Account A Shop Edited') then
    raise exception 'profile creation must not grant unpaid public listing';
  end if;
end;
$$;
insert into app_private.business_entitlements (business_id, paid_through)
select id, statement_timestamp() + interval '30 days'
from public.business_profiles
where owner_id = '51000000-0000-4000-8000-000000000001';

-- Anonymous users can browse only the explicit public projection.
set local role anon;
do $$
declare v_count integer;
begin
  select count(*) into v_count from public.business_directory
  where business_name = 'Account A Shop Edited';
  if v_count <> 1 then raise exception 'visible profile should appear in public directory'; end if;
end;
$$;
reset role;

-- The directory is unavailable after the entitlement's 50-day grace boundary.
update app_private.business_entitlements
   set paid_through = statement_timestamp() - interval '51 days'
 where business_id = (select id from public.business_profiles
                      where owner_id = '51000000-0000-4000-8000-000000000001');
set local role anon;
do $$
begin
  if exists (select 1 from public.business_directory where business_name = 'Account A Shop Edited') then
    raise exception 'directory profile must be hidden after 50-day retention';
  end if;
end;
$$;
reset role;

-- Account B cannot edit A by RPC: the RPC has no target owner/business argument,
-- and updates the row selected exclusively from auth.uid(). B can create only B.
select set_config('request.jwt.claim.sub', '52000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claims', '{"sub":"52000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
set local role authenticated;
do $$
begin
  begin
    perform public.update_business_profile('Hijacked', '+27000000000', 'no', true, true);
    raise exception 'expected missing-own-profile rejection';
  exception when no_data_found then null;
  end;
end;
$$;
select public.create_business_profile('Account B Shop', '+27987654321', 'Separate profile', true, true);
do $$
begin
  if exists (select 1 from public.business_profiles where owner_id = '51000000-0000-4000-8000-000000000001' and business_name = 'Hijacked') then
    raise exception 'account B impersonated account A';
  end if;
  if not exists (select 1 from public.business_profiles where owner_id = auth.uid() and business_name = 'Account B Shop') then
    raise exception 'account B profile was not bound to its own UID';
  end if;
end;
$$;
reset role;

rollback;
