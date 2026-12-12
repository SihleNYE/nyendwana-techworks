-- The Business Nest: schema groundwork only (Supabase/PostgreSQL assumed).
-- Apply only to a disposable/dev Supabase project after reviewing README.md.
-- This migration deliberately creates no billing provider integration or auth users.

create schema if not exists app_private;
revoke all on schema app_private from public;
revoke all on schema app_private from anon, authenticated;

create table public.business_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  business_name text not null check (char_length(btrim(business_name)) between 1 and 100),
  about text not null default '' check (char_length(about) <= 1000),
  whatsapp_number text not null check (char_length(btrim(whatsapp_number)) between 1 and 32),
  publicly_visible boolean not null default true,
  written_reviews_enabled boolean not null default true,
  created_at timestamptz not null default statement_timestamp()
);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.business_profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 100),
  description text not null check (char_length(btrim(description)) between 1 and 1000),
  price_label text check (price_label is null or char_length(price_label) <= 40),
  media_kind text not null check (media_kind in ('image', 'video')),
  media_url text not null check (
    char_length(media_url) between 9 and 2048
    and left(media_url, 8) = 'https://'
    and media_url !~ '[[:space:]]'
  ),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default statement_timestamp()
);

-- This private atomic counter is the monthly quota source of truth; it is not
-- derived from posts, so deleting/moderating a post cannot restore a slot.
create table app_private.monthly_post_usage (
  business_id uuid not null references public.business_profiles(id) on delete cascade,
  month_start date not null,
  submission_count integer not null default 0 check (submission_count between 0 and 10),
  primary key (business_id, month_start)
);

-- Trusted billing-sync data only. No client-writable subscription flags/status.
-- paid_through is the sole access boundary; its billing meaning must be agreed
-- with Paystack/webhook implementation before production.
create table app_private.business_entitlements (
  business_id uuid primary key references public.business_profiles(id) on delete cascade,
  paid_through timestamptz not null,
  updated_at timestamptz not null default statement_timestamp()
);

-- Moderator membership is populated only by a trusted operator/server role.
create table app_private.moderators (
  user_id uuid primary key references auth.users(id) on delete cascade,
  added_at timestamptz not null default statement_timestamp()
);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  reviewer_id uuid not null references auth.users(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  body text check (body is null or (char_length(btrim(body)) between 1 and 50)),
  created_at timestamptz not null default statement_timestamp(),
  unique (post_id, reviewer_id)
);

create table public.post_likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default statement_timestamp(),
  primary key (post_id, user_id)
);

create table app_private.review_reports (
  id uuid primary key default gen_random_uuid(),
  review_id uuid not null references public.reviews(id) on delete cascade,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 1 and 300),
  status text not null default 'open' check (status in ('open', 'resolved', 'dismissed')),
  handled_by uuid references auth.users(id) on delete set null,
  handled_at timestamptz,
  resolution_note text check (resolution_note is null or char_length(resolution_note) <= 500),
  created_at timestamptz not null default statement_timestamp(),
  unique (review_id, reporter_id),
  check ((status = 'open' and handled_by is null and handled_at is null)
      or (status <> 'open' and handled_by is not null and handled_at is not null))
);

create table app_private.moderation_events (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  moderator_id uuid not null references auth.users(id) on delete restrict,
  decision text not null check (decision in ('approved', 'rejected')),
  note text check (note is null or char_length(note) <= 500),
  created_at timestamptz not null default statement_timestamp()
);

create index posts_business_created_idx on public.posts (business_id, created_at desc);
create index posts_status_created_idx on public.posts (status, created_at);
create index reviews_post_created_idx on public.reviews (post_id, created_at desc);
create index post_likes_post_idx on public.post_likes (post_id);
create index review_reports_status_created_idx on app_private.review_reports (status, created_at);
create index moderation_events_post_created_idx on app_private.moderation_events (post_id, created_at desc);

alter table public.business_profiles enable row level security;
alter table public.posts enable row level security;
alter table public.reviews enable row level security;
alter table public.post_likes enable row level security;

comment on table public.business_profiles is 'One owner-controlled Business Nest profile per auth user; public data is exposed through a filtered view.';
comment on table public.posts is 'Immutable submissions. Creation and moderation are controlled by security-definer RPCs.';
comment on table app_private.business_entitlements is 'Trusted paid-through timestamps only; clients have no privileges.';
comment on table app_private.monthly_post_usage is 'UTC-calendar-month submission counter updated atomically by submit_post().';
