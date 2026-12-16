alter table public.profiles add column avatar_url text;

create function public.get_public_seller(p_seller_id uuid)
returns table(display_name text, avatar_url text, location text, joined_at timestamptz, active_count bigint)
language sql stable security definer set search_path = '' as $$
  select p.display_name, p.avatar_url, a.name, p.created_at,
    (select count(*) from public.listings l
      where l.owner_id = p.id and l.status = 'active' and l.moderation_status = 'visible')
  from public.profiles p
  left join lateral (
    select l.area_id from public.listings l
    where l.owner_id = p.id and l.status = 'active' and l.moderation_status = 'visible'
    order by l.created_at desc, l.id desc
    limit 1
  ) published on true
  left join public.areas a on a.id = published.area_id and a.active
  where p.id = p_seller_id and p.account_status = 'active'
    and not app_private.blocked(p.id);
$$;

create function public.list_public_seller_listings(
  p_seller_id uuid, p_before_created_at timestamptz default null,
  p_before_id uuid default null, p_limit integer default 24
)
returns table(
  id uuid, subcategory_id text, area_id text, title text, description text,
  pricing_mode text, price_amount numeric, currency_code char(3),
  salary_period text, condition_code text, negotiable boolean,
  created_at timestamptz, updated_at timestamptz, seller_id uuid,
  seller_display_name text, seller_verified boolean
)
language sql stable security definer set search_path = '' as $$
  select l.id, l.subcategory_id, l.area_id, l.title, l.description,
    l.pricing_mode, l.price_amount, l.currency_code, l.salary_period,
    l.condition_code, l.negotiable, l.created_at, l.updated_at, p.id,
    p.display_name, p.verified
  from public.listings l
  join public.profiles p on p.id = l.owner_id
  where l.owner_id = p_seller_id and p.account_status = 'active'
    and l.status = 'active' and l.moderation_status = 'visible'
    and not app_private.blocked(p.id)
    and (p_before_created_at is null or (l.created_at, l.id) < (p_before_created_at, p_before_id))
  order by l.created_at desc, l.id desc
  limit least(greatest(coalesce(p_limit, 24), 1), 50);
$$;

revoke execute on function public.get_public_seller(uuid),
  public.list_public_seller_listings(uuid, timestamptz, uuid, integer)
  from public, anon, authenticated;
grant execute on function public.get_public_seller(uuid),
  public.list_public_seller_listings(uuid, timestamptz, uuid, integer)
  to anon, authenticated;
