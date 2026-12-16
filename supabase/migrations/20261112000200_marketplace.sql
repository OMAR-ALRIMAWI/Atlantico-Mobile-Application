-- Canonical migration 2: listings, media, safety, chat and moderation controls.
create table public.listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references public.profiles,
  client_request_id uuid not null,
  subcategory_id text not null references public.subcategories,
  area_id text not null references public.areas,
  title text not null check (char_length(btrim(title)) between 5 and 120),
  description text not null check (char_length(btrim(description)) between 15 and 5000),
  pricing_mode text not null check (pricing_mode in ('fixed','free','contact','salary')),
  price_amount numeric(16,3), currency_code char(3) references public.currencies,
  salary_period text check (salary_period in ('hour','month','year')),
  condition_code text check (condition_code in ('new','like_new','good','used')),
  negotiable boolean not null default false,
  status text not null default 'draft' check (status in ('draft','active','pending','sold','archived')),
  moderation_status text not null default 'visible' check (moderation_status in ('visible','hidden')),
  featured_until timestamptz,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(owner_id, client_request_id),
  check ((pricing_mode in ('fixed','salary') and price_amount is not null and price_amount > 0 and currency_code is not null)
    or (pricing_mode in ('free','contact') and price_amount is null and currency_code is null)),
  check ((pricing_mode = 'salary' and salary_period is not null)
    or (pricing_mode <> 'salary' and salary_period is null)),
  check (pricing_mode <> 'free' or not negotiable)
);
create index listings_feed_idx on public.listings(created_at desc,id desc)
  where status = 'active' and moderation_status = 'visible';
create index listings_subcategory_idx on public.listings(subcategory_id,created_at desc,id desc)
  where status = 'active' and moderation_status = 'visible';
create index listings_area_idx on public.listings(area_id,created_at desc,id desc)
  where status = 'active' and moderation_status = 'visible';
create index listings_owner_idx on public.listings(owner_id,status,created_at desc,id desc);
create index listings_price_idx on public.listings(currency_code,price_amount,id)
  where status = 'active' and moderation_status = 'visible' and price_amount is not null;

create table public.listing_images (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings,
  bucket_id text not null default 'listing-images' check (bucket_id = 'listing-images'),
  object_key text not null unique,
  position smallint not null check (position between 1 and 8),
  upload_state text not null default 'pending' check (upload_state in ('pending','ready')),
  created_at timestamptz not null default now(),
  unique(listing_id,position)
);
create table public.favorites (
  user_id uuid not null default auth.uid() references public.profiles on delete cascade,
  listing_id uuid not null references public.listings,
  created_at timestamptz not null default now(), primary key(user_id,listing_id)
);
create index favorites_listing_idx on public.favorites(listing_id);
create table public.blocks (
  blocker_id uuid not null default auth.uid() references public.profiles on delete cascade,
  blocked_id uuid not null references public.profiles on delete cascade,
  created_at timestamptz not null default now(), primary key(blocker_id,blocked_id),
  check(blocker_id <> blocked_id)
);
create index blocks_reverse_idx on public.blocks(blocked_id,blocker_id);
create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings,
  buyer_id uuid not null references public.profiles,
  created_at timestamptz not null default now(), unique(listing_id,buyer_id)
);
create index conversations_buyer_idx on public.conversations(buyer_id,created_at desc,id desc);
create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations,
  sender_id uuid not null references public.profiles,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  client_request_id uuid not null, created_at timestamptz not null default now(),
  unique(sender_id,client_request_id), unique(conversation_id,id)
);
create index messages_page_idx on public.messages(conversation_id,created_at desc,id desc);
create table public.conversation_read_states (
  conversation_id uuid not null references public.conversations,
  user_id uuid not null references public.profiles,
  last_read_message_id uuid,
  updated_at timestamptz not null default now(),
  primary key(conversation_id,user_id),
  foreign key(conversation_id,last_read_message_id) references public.messages(conversation_id,id)
);
create index read_states_user_idx on public.conversation_read_states(user_id);
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references public.profiles,
  listing_id uuid references public.listings,
  reported_user_id uuid references public.profiles,
  reason text not null check(reason in ('spam','fraud','inappropriate','harassment','other')),
  details text not null default '' check(char_length(details) <= 2000),
  status text not null default 'open' check(status in ('open','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now(),
  check(num_nonnulls(listing_id,reported_user_id) = 1),
  check(reported_user_id is null or reporter_id <> reported_user_id)
);
create index reports_queue_idx on public.reports(status,created_at) where status in ('open','reviewing');
create index reports_reporter_idx on public.reports(reporter_id,created_at desc);
create index reports_listing_idx on public.reports(listing_id) where listing_id is not null;
create index reports_user_idx on public.reports(reported_user_id) where reported_user_id is not null;
create table public.account_deletion_requests (
  user_id uuid primary key references public.profiles,
  requested_at timestamptz not null default now(),
  status text not null default 'pending' check(status in ('pending','processing','completed'))
);
create table app_private.operators (
  user_id uuid primary key references auth.users(id), active boolean not null default true,
  created_at timestamptz not null default now()
);
create table app_private.moderation_events (
  id bigint generated always as identity primary key,
  subject_type text not null check(subject_type in ('profile','listing','report')),
  subject_id uuid not null, actor_id uuid,
  action text not null, old_controls jsonb not null, new_controls jsonb not null,
  reason text, created_at timestamptz not null default now()
);
create table app_private.media_cleanup_jobs (
  id bigint generated always as identity primary key,
  bucket_id text not null, object_key text not null,
  status text not null default 'pending' check(status in ('pending','retry','done')),
  attempts integer not null default 0, created_at timestamptz not null default now(),
  unique(bucket_id,object_key)
);
revoke all on all tables in schema app_private from public, anon, authenticated;
alter table app_private.operators enable row level security;
alter table app_private.moderation_events enable row level security;
alter table app_private.media_cleanup_jobs enable row level security;
grant all on all tables in schema app_private to service_role;
grant usage, select on all sequences in schema app_private to service_role;

create function app_private.blocked(p_other uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists(select 1 from public.blocks b
    where (b.blocker_id = auth.uid() and b.blocked_id = p_other)
       or (b.blocked_id = auth.uid() and b.blocker_id = p_other));
$$;
create function app_private.can_read_listing(p_listing uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.listings l where l.id = p_listing and (
    l.owner_id = auth.uid() or (l.status = 'active' and l.moderation_status = 'visible'
      and app_private.active_member(l.owner_id) and not app_private.blocked(l.owner_id))));
$$;
create function app_private.owns_draft(p_listing uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select app_private.active_member(auth.uid()) and exists(select 1 from public.listings l
    where l.id = p_listing and l.owner_id = auth.uid() and l.status = 'draft');
$$;
create function app_private.chat_participant(p_conversation uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.conversations c join public.listings l on l.id=c.listing_id
    where c.id=p_conversation and auth.uid() in (c.buyer_id,l.owner_id));
$$;
revoke execute on function app_private.blocked(uuid),app_private.can_read_listing(uuid),
  app_private.owns_draft(uuid),app_private.chat_participant(uuid) from public,anon,authenticated;
grant execute on function app_private.blocked(uuid),app_private.can_read_listing(uuid) to anon,authenticated;
grant execute on function app_private.owns_draft(uuid),app_private.chat_participant(uuid) to authenticated;

create function app_private.validate_listing() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_sub public.subcategories; v_units smallint;
begin
  if tg_op='UPDATE' and (new.owner_id<>old.owner_id or new.client_request_id<>old.client_request_id
    or new.created_at<>old.created_at) then
    raise exception 'Listing identity is immutable' using errcode='42501';
  end if;
  select * into v_sub from public.subcategories s where s.id=new.subcategory_id and s.active;
  if not found or not exists(select 1 from public.categories c where c.id=v_sub.category_id and c.active)
    then raise exception 'Choose an active subcategory'; end if;
  if v_sub.has_condition <> (new.condition_code is not null)
    then raise exception 'Condition applicability does not match subcategory'; end if;
  if not exists(select 1 from public.areas a where a.id=new.area_id and a.active)
    then raise exception 'Choose an active area'; end if;
  if new.pricing_mode='salary' and not v_sub.allows_salary
    then raise exception 'Salary is only supported for job postings'; end if;
  if v_sub.allows_salary and new.pricing_mode not in ('salary','contact')
    then raise exception 'Job postings require salary or contact pricing'; end if;
  if new.pricing_mode in ('fixed','salary') then
    select minor_units into v_units from public.currencies where code=new.currency_code and active;
    if not found or new.price_amount<>round(new.price_amount,v_units)
      then raise exception 'Unsupported currency or price precision'; end if;
  end if;
  if new.status='active' and not exists(
    select 1 from public.listing_images i join storage.objects o
      on o.bucket_id=i.bucket_id and o.name=i.object_key
    where i.listing_id=new.id and i.upload_state='ready')
    then raise exception 'Add at least one uploaded photo before publishing'; end if;
  new.updated_at:=now(); return new;
end; $$;
revoke execute on function app_private.validate_listing() from public,anon,authenticated;
create trigger listings_validate before insert or update on public.listings
  for each row execute function app_private.validate_listing();

do $$ declare v_table text; begin
  foreach v_table in array array['listings','listing_images','favorites','blocks','conversations',
    'messages','conversation_read_states','reports','account_deletion_requests'] loop
    execute format('alter table public.%I enable row level security',v_table);
    execute format('revoke all on public.%I from public,anon,authenticated',v_table);
  end loop;
end $$;
-- Public table reads are column-scoped. Owner-only retry and control values are
-- available through get_own_listing(), never through direct public table reads.
grant select(id,subcategory_id,area_id,title,description,pricing_mode,price_amount,
  currency_code,salary_period,condition_code,negotiable,created_at,updated_at)
  on public.listings to anon,authenticated;
grant select(id,listing_id,object_key,position)
  on public.listing_images to anon,authenticated;
grant select on public.favorites,public.blocks,public.conversations,public.messages,
  public.conversation_read_states,public.reports,public.account_deletion_requests to authenticated;
grant insert(id,owner_id,client_request_id,subcategory_id,area_id,title,description,pricing_mode,
  price_amount,currency_code,salary_period,condition_code,negotiable) on public.listings to authenticated;
grant update(subcategory_id,area_id,title,description,pricing_mode,price_amount,currency_code,
  salary_period,condition_code,negotiable,status) on public.listings to authenticated;
grant insert(user_id,listing_id),delete on public.favorites to authenticated;
grant insert(blocker_id,blocked_id),delete on public.blocks to authenticated;
grant insert(reporter_id,listing_id,reported_user_id,reason,details) on public.reports to authenticated;
create policy listings_read on public.listings for select to anon,authenticated
  using (app_private.can_read_listing(id));
create policy listings_insert on public.listings for insert to authenticated
  with check(owner_id=(select auth.uid()) and app_private.active_member((select auth.uid()))
    and status='draft' and moderation_status='visible' and featured_until is null);
create policy listings_update on public.listings for update to authenticated
  using(owner_id=(select auth.uid()) and app_private.active_member((select auth.uid())))
  with check(owner_id=(select auth.uid()) and app_private.active_member((select auth.uid())));
create policy images_read on public.listing_images for select to anon,authenticated
  using((upload_state='ready' and app_private.can_read_listing(listing_id))
    or app_private.owns_draft(listing_id));
create policy favorites_read on public.favorites for select to authenticated using(user_id=(select auth.uid()));
create policy favorites_insert on public.favorites for insert to authenticated
  with check(user_id=(select auth.uid()) and app_private.active_member((select auth.uid()))
    and app_private.can_read_listing(listing_id));
create policy favorites_delete on public.favorites for delete to authenticated using(user_id=(select auth.uid()));
create policy blocks_read on public.blocks for select to authenticated using(blocker_id=(select auth.uid()));
create policy blocks_insert on public.blocks for insert to authenticated
  with check(blocker_id=(select auth.uid()) and app_private.active_member((select auth.uid())));
create policy blocks_delete on public.blocks for delete to authenticated using(blocker_id=(select auth.uid()));
create policy conversations_read on public.conversations for select to authenticated
  using(app_private.chat_participant(id));
create policy messages_read on public.messages for select to authenticated
  using(app_private.chat_participant(conversation_id));
create policy read_states_read on public.conversation_read_states for select to authenticated
  using(user_id=(select auth.uid()) and app_private.chat_participant(conversation_id));
create policy reports_read on public.reports for select to authenticated using(reporter_id=(select auth.uid()));
create policy reports_insert on public.reports for insert to authenticated
  with check(reporter_id=(select auth.uid()) and app_private.active_member((select auth.uid()))
    and (listing_id is null or app_private.can_read_listing(listing_id)));
create policy deletion_read on public.account_deletion_requests for select to authenticated
  using(user_id=(select auth.uid()));
