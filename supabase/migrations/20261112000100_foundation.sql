-- Canonical migration 1. Run through migration tooling, never the old installer.
-- Existing event trigger remains in place; only unnecessary client EXECUTE is removed.
do $$ begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    execute 'revoke execute on function public.rls_auto_enable() from public, anon, authenticated';
  end if;
end $$;

create schema if not exists app_private;
revoke all on schema app_private from public, anon, authenticated;
grant usage on schema app_private to anon, authenticated;
grant usage on schema app_private to service_role;

create table public.areas (
  id text primary key, name text not null, parent_id text references public.areas,
  active boolean not null default true,
  check (id <> parent_id), check (char_length(name) between 1 and 100)
);
create index areas_parent_idx on public.areas(parent_id) where parent_id is not null;
create table public.currencies (
  code char(3) primary key, minor_units smallint not null check (minor_units between 0 and 3),
  active boolean not null default true
);
create table public.categories (
  id text primary key, name text not null, display_order smallint generated always as identity unique,
  active boolean not null default true
);
create table public.subcategories (
  id text primary key, category_id text not null references public.categories,
  name text not null, kind text not null check (kind in ('product','service')),
  has_condition boolean not null, allows_salary boolean not null default false,
  display_order smallint generated always as identity,
  active boolean not null default true,
  unique(category_id, display_order),
  check (not allows_salary or id = 'jobs-postings')
);
create index subcategories_category_idx on public.subcategories(category_id);

create table public.profiles (
  id uuid primary key references auth.users(id),
  display_name text not null check (display_name = btrim(display_name) and char_length(display_name) between 2 and 80),
  area_id text references public.areas,
  account_status text not null default 'active' check (account_status in ('active','suspended','deletion_requested')),
  verified boolean not null default false,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index profiles_area_idx on public.profiles(area_id);

create function app_private.active_member(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.profiles p where p.id = p_user and p.account_status = 'active');
$$;
revoke execute on function app_private.active_member(uuid) from public, anon, authenticated;
grant execute on function app_private.active_member(uuid) to anon, authenticated;

alter table public.areas enable row level security;
alter table public.currencies enable row level security;
alter table public.categories enable row level security;
alter table public.subcategories enable row level security;
alter table public.profiles enable row level security;
revoke all on public.areas, public.currencies, public.categories, public.subcategories, public.profiles from public, anon, authenticated;
grant select on public.areas, public.currencies, public.categories, public.subcategories to anon, authenticated;
grant select on public.profiles to authenticated;
grant insert(id, display_name, area_id) on public.profiles to authenticated;
grant update(display_name, area_id) on public.profiles to authenticated;

create policy areas_read on public.areas for select to anon, authenticated using (active);
create policy currencies_read on public.currencies for select to anon, authenticated using (active);
create policy categories_read on public.categories for select to anon, authenticated using (active);
create policy subcategories_read on public.subcategories for select to anon, authenticated
  using (active and exists(select 1 from public.categories c where c.id = category_id and c.active));
create policy profiles_own_read on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_own_insert on public.profiles for insert to authenticated
  with check (id = (select auth.uid()) and account_status = 'active' and verified = false);
create policy profiles_own_update on public.profiles for update to authenticated
  using (id = (select auth.uid()) and account_status = 'active')
  with check (id = (select auth.uid()) and account_status = 'active');

create function app_private.touch_profile() returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end; $$;
revoke execute on function app_private.touch_profile() from public, anon, authenticated;
create trigger profiles_touch before update on public.profiles
  for each row execute function app_private.touch_profile();
