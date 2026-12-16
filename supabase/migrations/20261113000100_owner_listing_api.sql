-- Canonical migration 6: explicit owner-only projections for My Ads and retryable uploads.
create index listings_owner_created_idx on public.listings(owner_id,created_at desc,id desc);

create function public.list_own_listings(
  p_before_created_at timestamptz default null,p_before_id uuid default null,
  p_limit integer default 50
)
returns table(
  id uuid,client_request_id uuid,subcategory_id text,area_id text,title text,description text,
  pricing_mode text,price_amount numeric,currency_code char(3),salary_period text,
  condition_code text,negotiable boolean,status text,moderation_status text,
  featured_until timestamptz,created_at timestamptz,updated_at timestamptz
) language plpgsql stable security definer set search_path='' as $$
begin
  if p_limit is null or p_limit not between 1 and 50 or
    (p_before_created_at is null)<>(p_before_id is null) then
    raise exception 'Invalid owner listing page' using errcode='22023';
  end if;
  return query select l.id,l.client_request_id,l.subcategory_id,l.area_id,l.title,l.description,
    l.pricing_mode,l.price_amount,l.currency_code,l.salary_period,l.condition_code,
    l.negotiable,l.status,l.moderation_status,l.featured_until,l.created_at,l.updated_at
  from public.listings l
  where l.owner_id=(select auth.uid())
    and (p_before_created_at is null or
      (l.created_at,l.id)<(p_before_created_at,p_before_id))
  order by l.created_at desc,l.id desc limit p_limit;
end;
$$;

create function public.list_own_listing_images(p_listing_ids uuid[] default null)
returns table(
  id uuid,listing_id uuid,object_key text,"position" smallint,upload_state text,created_at timestamptz
) language sql stable security definer set search_path='' as $$
  select i.id,i.listing_id,i.object_key,i.position,i.upload_state,i.created_at
  from public.listing_images i
  join public.listings l on l.id=i.listing_id
  where l.owner_id=(select auth.uid())
    and (p_listing_ids is null or i.listing_id=any(p_listing_ids))
  order by i.listing_id,i.position,i.id;
$$;

revoke execute on function public.list_own_listings(timestamptz,uuid,integer),
  public.list_own_listing_images(uuid[]) from public,anon,authenticated;
grant execute on function public.list_own_listings(timestamptz,uuid,integer),
  public.list_own_listing_images(uuid[]) to authenticated;
