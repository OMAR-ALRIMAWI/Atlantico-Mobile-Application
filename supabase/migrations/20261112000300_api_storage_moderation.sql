-- Canonical migration 3: narrow RPCs; private Storage bucket is created via Storage API after approval.
grant all on public.areas,public.currencies,public.categories,public.subcategories,public.profiles,
  public.listings,public.listing_images,public.favorites,public.blocks,public.conversations,
  public.messages,public.conversation_read_states,public.reports,public.account_deletion_requests to service_role;

create function public.reserve_listing_image(p_listing_id uuid,p_position smallint,p_extension text)
returns public.listing_images language plpgsql security definer set search_path='' as $$
declare v_owner uuid; v_id uuid:=gen_random_uuid(); v_row public.listing_images;
begin
  select owner_id into v_owner from public.listings where id=p_listing_id for update;
  if v_owner is distinct from auth.uid() or not app_private.owns_draft(p_listing_id)
    then raise exception 'Draft unavailable' using errcode='42501'; end if;
  if p_position not between 1 and 8 or p_extension not in ('jpg','png','webp')
    then raise exception 'Invalid image slot or extension'; end if;
  insert into public.listing_images(id,listing_id,object_key,position)
    values(v_id,p_listing_id,v_owner::text||'/'||p_listing_id::text||'/'||v_id::text||'.'||p_extension,p_position)
    returning * into v_row;
  return v_row;
end; $$;
create function public.finalize_listing_image(p_image_id uuid)
returns public.listing_images language plpgsql security definer set search_path='' as $$
declare v_row public.listing_images;
begin
  select i.* into v_row from public.listing_images i where i.id=p_image_id;
  if not found then raise exception 'Image not found'; end if;
  perform 1 from public.listings where id=v_row.listing_id for update;
  if not app_private.owns_draft(v_row.listing_id) then raise exception 'Draft unavailable' using errcode='42501'; end if;
  if not exists(select 1 from storage.objects o where o.bucket_id=v_row.bucket_id and o.name=v_row.object_key)
    then raise exception 'Upload image before finalizing'; end if;
  update public.listing_images set upload_state='ready' where id=p_image_id returning * into v_row;
  return v_row;
end; $$;
create function public.remove_listing_image(p_image_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v_row public.listing_images;
begin
  select * into v_row from public.listing_images where id=p_image_id;
  if not found then return; end if;
  perform 1 from public.listings where id=v_row.listing_id for update;
  if not app_private.owns_draft(v_row.listing_id) then raise exception 'Draft unavailable' using errcode='42501'; end if;
  if exists(select 1 from storage.objects o where o.bucket_id=v_row.bucket_id and o.name=v_row.object_key)
    then raise exception 'Remove the file using Storage API first'; end if;
  delete from public.listing_images where id=p_image_id;
end; $$;

create function app_private.can_read_photo(p_key text) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.listing_images i where i.object_key=p_key and i.bucket_id='listing-images'
    and ((i.upload_state='ready' and app_private.can_read_listing(i.listing_id))
      or app_private.owns_draft(i.listing_id)));
$$;
create function app_private.can_upload_photo(p_key text) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.listing_images i where i.object_key=p_key and i.bucket_id='listing-images'
    and i.upload_state='pending' and app_private.owns_draft(i.listing_id));
$$;
create function app_private.can_remove_photo(p_key text) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.listing_images i where i.object_key=p_key and i.bucket_id='listing-images'
    and app_private.owns_draft(i.listing_id));
$$;
revoke execute on function app_private.can_read_photo(text),app_private.can_upload_photo(text),
  app_private.can_remove_photo(text) from public,anon,authenticated;
grant execute on function app_private.can_read_photo(text) to anon,authenticated;
grant execute on function app_private.can_upload_photo(text),app_private.can_remove_photo(text) to authenticated;
create policy atlantiko_images_select on storage.objects for select to anon,authenticated
  using(bucket_id='listing-images' and app_private.can_read_photo(name));
create policy atlantiko_images_insert on storage.objects for insert to authenticated
  with check(bucket_id='listing-images' and app_private.can_upload_photo(name));
create policy atlantiko_images_delete on storage.objects for delete to authenticated
  using(bucket_id='listing-images' and app_private.can_remove_photo(name));
-- No UPDATE policy: upsert, overwrite, copy or move into a reserved key are forbidden.

create function public.start_conversation(p_listing_id uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_listing public.listings; v_id uuid; v_me uuid:=auth.uid();
begin
  if not app_private.active_member(v_me) then raise exception 'Active account required' using errcode='42501'; end if;
  select * into v_listing from public.listings where id=p_listing_id for update;
  if not found or v_listing.owner_id=v_me or not app_private.can_read_listing(p_listing_id)
    or v_listing.status<>'active' or not app_private.active_member(v_listing.owner_id)
    then raise exception 'Listing unavailable for contact' using errcode='42501'; end if;
  insert into public.conversations(listing_id,buyer_id) values(p_listing_id,v_me)
    on conflict(listing_id,buyer_id) do update set listing_id=excluded.listing_id
    returning id into v_id;
  insert into public.conversation_read_states(conversation_id,user_id)
    values(v_id,v_me),(v_id,v_listing.owner_id) on conflict do nothing;
  return v_id;
end; $$;
create function public.send_message(p_conversation_id uuid,p_body text,p_client_request_id uuid)
returns public.messages language plpgsql security definer set search_path='' as $$
declare v_conv public.conversations; v_owner uuid; v_message public.messages; v_me uuid:=auth.uid();
begin
  if not app_private.chat_participant(p_conversation_id) then raise exception 'Conversation unavailable' using errcode='42501'; end if;
  if p_client_request_id is null or p_body is null or char_length(btrim(p_body)) not between 1 and 2000
    then raise exception 'Invalid message or retry ID'; end if;
  select * into v_conv from public.conversations where id=p_conversation_id for update;
  select owner_id into v_owner from public.listings where id=v_conv.listing_id;
  select * into v_message from public.messages where sender_id=v_me and client_request_id=p_client_request_id;
  if found then
    if v_message.conversation_id<>p_conversation_id or v_message.body<>btrim(p_body)
      then raise exception 'Retry ID reused with different message' using errcode='23505'; end if;
    return v_message;
  end if;
  if not app_private.active_member(v_me) or not app_private.active_member(v_conv.buyer_id)
    or not app_private.active_member(v_owner)
    or app_private.blocked(case when v_me=v_owner then v_conv.buyer_id else v_owner end)
    or exists(select 1 from public.listings where id=v_conv.listing_id and moderation_status='hidden')
    then raise exception 'Sending unavailable' using errcode='42501'; end if;
  insert into public.messages(conversation_id,sender_id,body,client_request_id)
    values(p_conversation_id,v_me,btrim(p_body),p_client_request_id) returning * into v_message;
  return v_message;
end; $$;
create function public.mark_conversation_read(p_conversation_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v_latest uuid;
begin
  if not app_private.chat_participant(p_conversation_id) then raise exception 'Conversation unavailable' using errcode='42501'; end if;
  perform 1 from public.conversations where id=p_conversation_id for update;
  select id into v_latest from public.messages where conversation_id=p_conversation_id
    order by created_at desc,id desc limit 1;
  update public.conversation_read_states set last_read_message_id=v_latest,updated_at=now()
    where conversation_id=p_conversation_id and user_id=auth.uid();
end; $$;
create function public.get_listing_seller(p_listing_id uuid)
returns table(id uuid,display_name text,verified boolean,joined_at timestamptz)
language sql stable security definer set search_path='' as $$
  select p.id,p.display_name,p.verified,p.created_at from public.listings l
  join public.profiles p on p.id=l.owner_id
  where l.id=p_listing_id and app_private.can_read_listing(l.id);
$$;
create function public.get_own_listing(p_listing_id uuid)
returns table(
  id uuid,client_request_id uuid,subcategory_id text,area_id text,title text,description text,
  pricing_mode text,price_amount numeric,currency_code char(3),salary_period text,
  condition_code text,negotiable boolean,status text,moderation_status text,
  featured_until timestamptz,created_at timestamptz,updated_at timestamptz
) language sql stable security definer set search_path='' as $$
  select l.id,l.client_request_id,l.subcategory_id,l.area_id,l.title,l.description,
    l.pricing_mode,l.price_amount,l.currency_code,l.salary_period,l.condition_code,
    l.negotiable,l.status,l.moderation_status,l.featured_until,l.created_at,l.updated_at
  from public.listings l
  where l.id=p_listing_id and l.owner_id=auth.uid();
$$;
create function public.search_listings(
  p_query text default '',p_category text default null,p_subcategory text default null,
  p_area text default null,p_currency char(3) default null,p_min_price numeric default null,
  p_max_price numeric default null,p_condition text default null,p_verified boolean default null,
  p_before_created_at timestamptz default null,p_before_id uuid default null,p_limit integer default 20
) returns table(
  id uuid,subcategory_id text,area_id text,title text,description text,
  pricing_mode text,price_amount numeric,currency_code char(3),salary_period text,
  condition_code text,negotiable boolean,seller_id uuid,seller_display_name text,
  seller_verified boolean,is_featured boolean,created_at timestamptz,updated_at timestamptz
) language plpgsql stable security definer set search_path='' as $$
declare v_pattern text;
begin
  if p_limit is null or p_limit not between 1 and 50 or char_length(coalesce(p_query,''))>120
    then raise exception 'Invalid query length or page size'; end if;
  if (p_before_created_at is null)<>(p_before_id is null) then raise exception 'Provide both cursor values'; end if;
  if (p_min_price is not null or p_max_price is not null) and p_currency is null
    then raise exception 'Price range requires currency'; end if;
  if p_min_price<0 or p_max_price<0 or p_min_price>p_max_price then raise exception 'Invalid price range'; end if;
  v_pattern:='%'||replace(replace(replace(btrim(coalesce(p_query,'')),chr(92),chr(92)||chr(92)),
    '%',chr(92)||'%'),'_',chr(92)||'_')||'%';
  return query select l.id,l.subcategory_id,l.area_id,l.title,l.description,
    l.pricing_mode,l.price_amount,l.currency_code,l.salary_period,l.condition_code,
    l.negotiable,p.id,p.display_name,p.verified,
    (l.featured_until is not null and l.featured_until>now()),l.created_at,l.updated_at
    from public.listings l
    join public.subcategories s on s.id=l.subcategory_id
    join public.categories c on c.id=s.category_id
    join public.areas a on a.id=l.area_id
    join public.profiles p on p.id=l.owner_id
    where l.status='active' and l.moderation_status='visible' and app_private.can_read_listing(l.id)
      and (p_category is null or c.id=p_category)
      and (p_subcategory is null or s.id=p_subcategory)
      and (p_area is null or a.id=p_area)
      and (p_currency is null or l.currency_code=p_currency)
      and (p_min_price is null or l.price_amount>=p_min_price)
      and (p_max_price is null or l.price_amount<=p_max_price)
      and (p_condition is null or l.condition_code=p_condition)
      and (p_verified is null or p.verified=p_verified)
      and (btrim(coalesce(p_query,''))='' or l.title ilike v_pattern escape chr(92)
        or c.name ilike v_pattern escape chr(92) or s.name ilike v_pattern escape chr(92)
        or p.display_name ilike v_pattern escape chr(92) or a.name ilike v_pattern escape chr(92))
      and (p_before_created_at is null or (l.created_at,l.id)<(p_before_created_at,p_before_id))
    order by l.created_at desc,l.id desc limit p_limit;
end; $$;

-- Operators are provisioned by a trusted administrator; never from user metadata.
-- Server verifies the staff bearer token with Auth, checks operators, then uses a server-only service key.
create function app_private.assert_operator(p_operator uuid) returns void
language plpgsql security invoker set search_path='' as $$
begin
  if p_operator is null or not exists(select 1 from app_private.operators
    where user_id=p_operator and active) then
    raise exception 'Active operator required' using errcode='42501'; end if;
end; $$;
create function app_private.audit_controls() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_old jsonb; v_new jsonb; v_type text;
begin
  if tg_table_name='profiles' then
    v_type:='profile';
    v_old:=jsonb_build_object('account_status',old.account_status,'verified',old.verified);
    v_new:=jsonb_build_object('account_status',new.account_status,'verified',new.verified);
  elsif tg_table_name='listings' then
    v_type:='listing';
    v_old:=jsonb_build_object('moderation_status',old.moderation_status,'featured_until',old.featured_until);
    v_new:=jsonb_build_object('moderation_status',new.moderation_status,'featured_until',new.featured_until);
  else
    v_type:='report';
    v_old:=jsonb_build_object('status',old.status); v_new:=jsonb_build_object('status',new.status);
  end if;
  if v_old is distinct from v_new then
    insert into app_private.moderation_events(subject_type,subject_id,actor_id,action,old_controls,new_controls,reason)
    values(v_type,new.id,coalesce(nullif(current_setting('app.operator_id',true),'')::uuid,auth.uid()),
      'update',v_old,v_new,nullif(current_setting('app.moderation_reason',true),''));
  end if;
  return new;
end; $$;
revoke execute on function app_private.assert_operator(uuid),app_private.audit_controls() from public,anon,authenticated;
create trigger audit_profile_controls after update of account_status,verified on public.profiles
  for each row execute function app_private.audit_controls();
create trigger audit_listing_controls after update of moderation_status,featured_until on public.listings
  for each row execute function app_private.audit_controls();
create trigger audit_report_controls after update of status on public.reports
  for each row execute function app_private.audit_controls();

create function public.moderate_profile(p_operator uuid,p_profile uuid,p_status text,p_verified boolean,p_reason text)
returns void language plpgsql security invoker set search_path='' as $$
begin
  perform app_private.assert_operator(p_operator);
  if p_reason is null or char_length(btrim(p_reason)) not between 5 and 500 then raise exception 'Reason required'; end if;
  perform set_config('app.operator_id',p_operator::text,true);
  perform set_config('app.moderation_reason',btrim(p_reason),true);
  update public.profiles set account_status=p_status,verified=p_verified where id=p_profile;
  if not found then raise exception 'Profile not found'; end if;
end; $$;
create function public.moderate_listing(p_operator uuid,p_listing uuid,p_status text,p_featured_until timestamptz,p_reason text)
returns void language plpgsql security invoker set search_path='' as $$
begin
  perform app_private.assert_operator(p_operator);
  if p_reason is null or char_length(btrim(p_reason)) not between 5 and 500 then raise exception 'Reason required'; end if;
  perform set_config('app.operator_id',p_operator::text,true);
  perform set_config('app.moderation_reason',btrim(p_reason),true);
  update public.listings set moderation_status=p_status,featured_until=p_featured_until where id=p_listing;
  if not found then raise exception 'Listing not found'; end if;
end; $$;
create function public.resolve_report(p_operator uuid,p_report uuid,p_status text,p_reason text)
returns void language plpgsql security invoker set search_path='' as $$
begin
  perform app_private.assert_operator(p_operator);
  if p_status not in ('reviewing','resolved','dismissed')
    or p_reason is null or char_length(btrim(p_reason)) not between 5 and 500
    then raise exception 'Resolution and reason required'; end if;
  perform set_config('app.operator_id',p_operator::text,true);
  perform set_config('app.moderation_reason',btrim(p_reason),true);
  update public.reports set status=p_status where id=p_report;
  if not found then raise exception 'Report not found'; end if;
end; $$;

revoke execute on function public.reserve_listing_image(uuid,smallint,text),
  public.finalize_listing_image(uuid),public.remove_listing_image(uuid),public.start_conversation(uuid),
  public.send_message(uuid,text,uuid),public.mark_conversation_read(uuid),public.get_listing_seller(uuid),
  public.get_own_listing(uuid),
  public.search_listings(text,text,text,text,char,numeric,numeric,text,boolean,timestamptz,uuid,integer),
  public.moderate_profile(uuid,uuid,text,boolean,text),
  public.moderate_listing(uuid,uuid,text,timestamptz,text),public.resolve_report(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function public.reserve_listing_image(uuid,smallint,text),
  public.finalize_listing_image(uuid),public.remove_listing_image(uuid),public.start_conversation(uuid),
  public.send_message(uuid,text,uuid),public.mark_conversation_read(uuid),public.get_own_listing(uuid)
  to authenticated;
grant execute on function public.get_listing_seller(uuid),
  public.search_listings(text,text,text,text,char,numeric,numeric,text,boolean,timestamptz,uuid,integer)
  to anon,authenticated;
grant execute on function public.moderate_profile(uuid,uuid,text,boolean,text),
  public.moderate_listing(uuid,uuid,text,timestamptz,text),public.resolve_report(uuid,uuid,text,text)
  to service_role;
grant execute on function app_private.assert_operator(uuid) to service_role;
