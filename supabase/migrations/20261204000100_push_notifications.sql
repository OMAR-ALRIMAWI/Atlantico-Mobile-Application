create table public.notification_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles on delete cascade,
  event_key text not null,
  kind text not null check (kind in ('message','listing_changed','favorite_changed','account_changed','announcement')),
  listing_id uuid,
  conversation_id uuid,
  message_id uuid,
  broadcast_id uuid,
  title text,
  body text,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  unique(user_id, event_key)
);
create index notification_history_inbox_idx on public.notification_history(user_id, created_at desc, id desc);
create index notification_history_unread_idx on public.notification_history(user_id) where read_at is null;
create index notification_history_chat_unread_idx
  on public.notification_history(user_id,conversation_id) where kind='message' and read_at is null;
create index notification_history_dispatch_idx on public.notification_history(created_at);
alter table public.notification_history enable row level security;
revoke all on public.notification_history from public, anon, authenticated;
grant select(id,user_id,kind,listing_id,conversation_id,title,body,created_at,read_at)
  on public.notification_history to authenticated;
create policy notification_history_owner on public.notification_history
  for select to authenticated using (user_id = (select auth.uid()));

create table app_private.push_installations (
  id uuid primary key,
  user_id uuid not null references public.profiles on delete cascade,
  token text not null unique,
  platform text not null check (platform in ('android','ios')),
  language text not null check (language in ('en','fr','ln','sw')),
  bound_at timestamptz not null,
  updated_at timestamptz not null
);
create index push_installations_owner_idx on app_private.push_installations(user_id);
create table app_private.push_preferences (
  user_id uuid primary key references public.profiles on delete cascade,
  enabled boolean not null
);
create table app_private.push_broadcasts (
  id uuid primary key,
  operator_id uuid not null references auth.users,
  title text not null,
  body text not null,
  recipients uuid[],
  publish_at timestamptz not null,
  cursor_id uuid,
  expanded boolean not null default false
);
create table app_private.push_deliveries (
  notification_id uuid not null references public.notification_history on delete cascade,
  installation_id uuid not null,
  attempt_id uuid not null default gen_random_uuid(),
  status text not null check (status in ('claimed','accepted','failed','unknown')),
  claimed_at timestamptz not null default now(),
  primary key(notification_id, installation_id)
);
create index push_deliveries_claimed_idx on app_private.push_deliveries(claimed_at) where status='claimed';
revoke all on app_private.push_installations,app_private.push_preferences,
  app_private.push_broadcasts,app_private.push_deliveries from public,anon,authenticated;

create function public.register_push_installation(p_installation uuid,p_token text,p_platform text,p_language text)
returns void language plpgsql security definer set search_path='' as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null or not app_private.active_member(v_user) then
    raise exception 'Push unavailable' using errcode='42501';
  end if;
  if char_length(p_token) not between 20 and 4096 then
    raise exception 'Invalid device token' using errcode='22023';
  end if;
  -- Serialize token reassignment across reinstalls and account switches.
  perform pg_advisory_xact_lock(hashtextextended(p_token, 481));
  if exists(select 1 from app_private.push_installations
    where token=p_token and id<>p_installation and user_id<>v_user) then
    raise exception 'Device already registered' using errcode='42501';
  end if;
  delete from app_private.push_installations
    where token=p_token and id<>p_installation and user_id=v_user;
  insert into app_private.push_installations(id,user_id,token,platform,language,bound_at,updated_at)
  values(p_installation,v_user,p_token,p_platform,p_language,now(),now())
  on conflict(id) do update set user_id=excluded.user_id,token=excluded.token,
    platform=excluded.platform,language=excluded.language,updated_at=now(),
    bound_at=case when push_installations.user_id=excluded.user_id
                 then push_installations.bound_at else excluded.bound_at end;
end $$;

create function public.unregister_push_installation(p_installation uuid)
returns void language sql security definer set search_path='' as $$
  delete from app_private.push_installations where id=p_installation and user_id=auth.uid();
$$;
create function public.get_push_preference()
returns boolean language sql stable security definer set search_path='' as $$
  select coalesce((select enabled from app_private.push_preferences where user_id=auth.uid()),false);
$$;
create function public.set_push_preference(p_enabled boolean)
returns void language sql security definer set search_path='' as $$
  insert into app_private.push_preferences(user_id,enabled)
  select auth.uid(),p_enabled where auth.uid() is not null
  on conflict(user_id) do update set enabled=excluded.enabled;
$$;
create function public.read_notification(p_id uuid)
returns void language sql security definer set search_path='' as $$
  update public.notification_history set read_at=now()
  where id=p_id and user_id=auth.uid() and read_at is null;
$$;

create function app_private.notify_chat_message()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_recipient uuid; v_listing uuid;
begin
  select case when c.buyer_id=new.sender_id then l.owner_id else c.buyer_id end,l.id
    into v_recipient,v_listing
  from public.conversations c join public.listings l on l.id=c.listing_id
  where c.id=new.conversation_id and new.sender_id in (c.buyer_id,l.owner_id);
  if v_recipient is not null and v_recipient<>new.sender_id
    and app_private.active_member(v_recipient)
    and not exists(select 1 from public.blocks b where
      (b.blocker_id,b.blocked_id) in ((new.sender_id,v_recipient),(v_recipient,new.sender_id))) then
    insert into public.notification_history(user_id,event_key,kind,listing_id,conversation_id,message_id)
    values(v_recipient,'message:'||new.id,'message',v_listing,new.conversation_id,new.id)
    on conflict(user_id,event_key) do nothing;
  end if;
  return new;
end $$;
create trigger push_notify_chat_message after insert on public.messages
for each row execute function app_private.notify_chat_message();

create function app_private.read_chat_notifications()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.last_read_message_id is null then return new; end if;
  update public.notification_history n set read_at=now()
  from public.messages m, public.messages cursor_message
  where n.user_id=new.user_id and n.conversation_id=new.conversation_id
    and n.kind='message' and n.read_at is null and n.message_id=m.id
    and cursor_message.id=new.last_read_message_id
    and (m.created_at,m.id)<=(cursor_message.created_at,cursor_message.id);
  return new;
end $$;
create trigger push_read_chat_notifications after insert or update of last_read_message_id
on public.conversation_read_states for each row execute function app_private.read_chat_notifications();

create function app_private.notify_listing_change()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_key text := 'listing:'||new.id||':'||gen_random_uuid();
begin
  if (old.status,old.moderation_status) is not distinct from (new.status,new.moderation_status) then
    return new;
  end if;
  if auth.uid() is distinct from new.owner_id then
    insert into public.notification_history(user_id,event_key,kind,listing_id)
    values(new.owner_id,v_key,'listing_changed',new.id);
  end if;
  if old.status='active' and old.moderation_status='visible'
    and (new.status<>'active' or new.moderation_status<>'visible') then
    insert into public.notification_history(user_id,event_key,kind,listing_id)
    select f.user_id,v_key,'favorite_changed',new.id
    from public.favorites f where f.listing_id=new.id and f.user_id<>new.owner_id
      and f.user_id is distinct from auth.uid() and app_private.active_member(f.user_id)
      and not exists(select 1 from public.blocks b where
        (b.blocker_id,b.blocked_id) in ((new.owner_id,f.user_id),(f.user_id,new.owner_id)));
  end if;
  return new;
end $$;
create trigger push_notify_listing_change after update of status,moderation_status on public.listings
for each row execute function app_private.notify_listing_change();

create function app_private.notify_account_change()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if (old.account_status,old.verified) is distinct from (new.account_status,new.verified)
     and auth.uid() is distinct from new.id then
    insert into public.notification_history(user_id,event_key,kind)
    values(new.id,'account:'||gen_random_uuid(),'account_changed');
  end if;
  return new;
end $$;
create trigger push_notify_account_change after update of account_status,verified on public.profiles
for each row execute function app_private.notify_account_change();

create function app_private.require_broadcast_operator()
returns void language plpgsql security definer set search_path='' as $$
begin
  if not exists(select 1 from app_private.operators where user_id=auth.uid() and active)
    or not app_private.active_member(auth.uid()) then
    raise exception 'Broadcast unavailable' using errcode='42501';
  end if;
end $$;
create function public.schedule_push_broadcast(
  p_id uuid,p_title text,p_body text,p_publish_at timestamptz default now(),p_recipients uuid[] default null
) returns uuid language plpgsql security definer set search_path='' as $$
begin
  perform app_private.require_broadcast_operator();
  if coalesce(char_length(btrim(p_title)),0) not between 1 and 120
    or coalesce(char_length(btrim(p_body)),0) not between 1 and 1000
    or (p_recipients is not null and cardinality(p_recipients) not between 1 and 500) then
    raise exception 'Invalid announcement' using errcode='22023';
  end if;
  insert into app_private.push_broadcasts(id,operator_id,title,body,recipients,publish_at)
  values(p_id,auth.uid(),btrim(p_title),btrim(p_body),p_recipients,coalesce(p_publish_at,now()))
  on conflict(id) do nothing;
  if not exists(select 1 from app_private.push_broadcasts
    where id=p_id and operator_id=auth.uid() and title=btrim(p_title)
      and body=btrim(p_body) and recipients is not distinct from p_recipients) then
    raise exception 'Announcement request ID already in use' using errcode='22023';
  end if;
  return p_id;
end $$;
create function public.push_broadcast_status(p_id uuid)
returns table(published boolean,inbox_rows bigint,accepted bigint,failed bigint,unknown bigint,pending bigint)
language plpgsql security definer set search_path='' as $$
begin
  perform app_private.require_broadcast_operator();
  return query select b.expanded,
    (select count(*) from public.notification_history n where n.broadcast_id=b.id),
    count(d.*) filter(where d.status='accepted'),count(d.*) filter(where d.status='failed'),
    count(d.*) filter(where d.status='unknown'),count(d.*) filter(where d.status='claimed')
  from app_private.push_broadcasts b
  left join public.notification_history n on n.broadcast_id=b.id
  left join app_private.push_deliveries d on d.notification_id=n.id
  where b.id=p_id group by b.id;
end $$;
create index notification_history_broadcast_idx on public.notification_history(broadcast_id) where broadcast_id is not null;

create function public.claim_push_notifications(p_limit integer default 40)
returns table(notification_id uuid,installation_id uuid,attempt_id uuid,kind text,token text,language text)
language plpgsql security definer set search_path='' as $$
declare v_broadcast app_private.push_broadcasts; v_next uuid; v_count integer;
begin
  -- An interrupted handoff has an unknown outcome. Never resend it automatically.
  update app_private.push_deliveries d set status='unknown'
  where d.status='claimed' and d.claimed_at<now()-interval '5 minutes';
  select b.* into v_broadcast from app_private.push_broadcasts b
  join app_private.operators o on o.user_id=b.operator_id and o.active
  where not b.expanded and b.publish_at<=now() and app_private.active_member(b.operator_id)
  order by b.publish_at,b.id limit 1 for update of b skip locked;
  if found then
    with audience as (
      select p.id from public.profiles p where p.account_status='active'
        and p.id<>v_broadcast.operator_id
        and (v_broadcast.cursor_id is null or p.id>v_broadcast.cursor_id)
        and (v_broadcast.recipients is null or p.id=any(v_broadcast.recipients))
      order by p.id limit 250
    ), inserted as (
      insert into public.notification_history(user_id,event_key,kind,broadcast_id,title,body)
      select a.id,'broadcast:'||v_broadcast.id,'announcement',v_broadcast.id,v_broadcast.title,v_broadcast.body
      from audience a on conflict(user_id,event_key) do nothing
    )
    select (array_agg(a.id order by a.id desc))[1],count(*) into v_next,v_count from audience a;
    update app_private.push_broadcasts set cursor_id=coalesce(v_next,cursor_id),expanded=(v_count<250)
    where id=v_broadcast.id;
  end if;
  return query
    with next_deliveries as (
      select n.id as notification_id,i.id as installation_id,n.kind,i.token,i.language
      from public.notification_history n
      join app_private.push_preferences p on p.user_id=n.user_id and p.enabled
      join app_private.push_installations i on i.user_id=n.user_id and i.bound_at<=n.created_at
      where n.created_at>=now()-interval '1 day' and n.read_at is null
        and (n.kind='account_changed' or app_private.active_member(n.user_id))
        and (n.kind<>'message' or not exists(
          select 1 from public.conversations c join public.listings l on l.id=c.listing_id
          join public.blocks b on (b.blocker_id,b.blocked_id) in ((c.buyer_id,l.owner_id),(l.owner_id,c.buyer_id))
          where c.id=n.conversation_id
        ))
        and not exists(select 1 from app_private.push_deliveries d
          where d.notification_id=n.id and d.installation_id=i.id)
      order by n.created_at,n.id,i.id limit least(greatest(coalesce(p_limit,40),1),100)
    ), claimed as (
      insert into app_private.push_deliveries(notification_id,installation_id,status)
      select x.notification_id,x.installation_id,'claimed' from next_deliveries x
      on conflict on constraint push_deliveries_pkey do nothing
      returning push_deliveries.notification_id,push_deliveries.installation_id,push_deliveries.attempt_id
    )
    select c.notification_id,c.installation_id,c.attempt_id,x.kind,x.token,x.language
    from claimed c join next_deliveries x using(notification_id,installation_id);
end $$;

create function public.finish_push_notification(
  p_notification uuid,p_installation uuid,p_attempt uuid,p_status text,p_invalid_token text default null
) returns void language plpgsql security definer set search_path='' as $$
begin
  if p_status not in ('accepted','failed','unknown') then
    raise exception 'Invalid delivery status' using errcode='22023';
  end if;
  update app_private.push_deliveries set status=p_status
  where notification_id=p_notification and installation_id=p_installation
    and attempt_id=p_attempt and status='claimed';
  if found and p_invalid_token is not null and p_status='failed' then
    delete from app_private.push_installations where id=p_installation and token=p_invalid_token;
  end if;
end $$;

revoke execute on function public.register_push_installation(uuid,text,text,text),
  public.unregister_push_installation(uuid),public.get_push_preference(),
  public.set_push_preference(boolean),public.read_notification(uuid),
  public.schedule_push_broadcast(uuid,text,text,timestamptz,uuid[]),public.push_broadcast_status(uuid),
  public.claim_push_notifications(integer),public.finish_push_notification(uuid,uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function public.register_push_installation(uuid,text,text,text),
  public.unregister_push_installation(uuid),public.get_push_preference(),
  public.set_push_preference(boolean),public.read_notification(uuid),
  public.schedule_push_broadcast(uuid,text,text,timestamptz,uuid[]),public.push_broadcast_status(uuid)
  to authenticated;
grant execute on function public.claim_push_notifications(integer),
  public.finish_push_notification(uuid,uuid,uuid,text,text) to service_role;
revoke execute on function app_private.notify_chat_message(),app_private.notify_listing_change(),
  app_private.notify_account_change(),app_private.require_broadcast_operator(),app_private.read_chat_notifications()
  from public,anon,authenticated;
