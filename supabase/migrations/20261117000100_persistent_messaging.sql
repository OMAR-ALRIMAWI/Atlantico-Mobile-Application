-- Additive messaging API; existing conversations/messages and RLS are preserved.
create function public.list_chat_threads(p_before timestamptz default null, p_before_id uuid default null, p_limit integer default 30)
returns table(id uuid,listing_id uuid,title text,peer_name text,last_body text,unread_count bigint,created_at timestamptz,activity_at timestamptz,cover_key text)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_limit is null or p_limit not between 1 and 50 or (p_before is null)<>(p_before_id is null) then
 raise exception 'Invalid page' using errcode='22023'; end if;
 return query select c.id,c.listing_id,l.title,p.display_name,m.body,
 (select count(*) from public.messages x where x.conversation_id=c.id and x.sender_id<>auth.uid()
 and (r.last_read_message_id is null or (x.created_at,x.id)>(seen.created_at,seen.id))),c.created_at,coalesce(m.created_at,c.created_at),cover.object_key
 from public.conversations c join public.listings l on l.id=c.listing_id
 join public.profiles p on p.id=case when c.buyer_id=auth.uid() then l.owner_id else c.buyer_id end
 left join lateral (select z.body,z.created_at from public.messages z where z.conversation_id=c.id order by z.created_at desc,z.id desc limit 1) m on true
 left join public.conversation_read_states r on r.conversation_id=c.id and r.user_id=auth.uid()
 left join public.messages seen on seen.id=r.last_read_message_id
 left join lateral (
   select i.object_key from public.listing_images i
   where i.listing_id=c.listing_id and i.upload_state='ready'
     and app_private.can_read_photo(i.object_key)
   order by i.position limit 1
 ) cover on true
 where app_private.chat_participant(c.id) and (p_before is null or (coalesce(m.created_at,c.created_at),c.id)<(p_before,p_before_id))
 order by coalesce(m.created_at,c.created_at) desc,c.id desc limit p_limit;
end; $$;
create function public.get_chat_context(p_conversation_id uuid, p_listing_id uuid)
returns table(title text, peer_name text, peer_read_id uuid, peer_read_at timestamptz, listing_available boolean)
language sql stable security definer set search_path='' as $$
 select l.title,p.display_name,m.id,m.created_at,
   l.status='active' and l.moderation_status='visible' and app_private.can_read_listing(l.id)
 from public.conversations c
 join public.listings l on l.id=c.listing_id
 join public.profiles p on p.id=case when c.buyer_id=auth.uid() then l.owner_id else c.buyer_id end
 left join public.conversation_read_states r on r.conversation_id=c.id and r.user_id=p.id
 left join public.messages m on m.conversation_id=c.id and m.id=r.last_read_message_id
 where c.id=p_conversation_id and c.listing_id=p_listing_id and app_private.chat_participant(c.id);
$$;
create function public.read_chat_through(p_conversation_id uuid,p_message_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare target public.messages; previous public.messages;
begin
 if not app_private.chat_participant(p_conversation_id) then raise exception 'Conversation unavailable' using errcode='42501'; end if;
 perform 1 from public.conversations where id=p_conversation_id for update;
 select * into target from public.messages where id=p_message_id and conversation_id=p_conversation_id;
 if not found then raise exception 'Message unavailable' using errcode='42501'; end if;
 select m.* into previous from public.conversation_read_states r join public.messages m on m.id=r.last_read_message_id where r.conversation_id=p_conversation_id and r.user_id=auth.uid();
 if previous.id is null or (target.created_at,target.id)>(previous.created_at,previous.id) then
 insert into public.conversation_read_states(conversation_id,user_id,last_read_message_id) values(p_conversation_id,auth.uid(),p_message_id)
 on conflict(conversation_id,user_id) do update set last_read_message_id=excluded.last_read_message_id,updated_at=now();
 end if;
end; $$;
revoke execute on function public.list_chat_threads(timestamptz,uuid,integer),public.read_chat_through(uuid,uuid) from public,anon,authenticated;
grant execute on function public.list_chat_threads(timestamptz,uuid,integer),public.read_chat_through(uuid,uuid) to authenticated;
revoke execute on function public.get_chat_context(uuid,uuid) from public,anon,authenticated;
grant execute on function public.get_chat_context(uuid,uuid) to authenticated;
-- Participants may receive their peer's receipt changes. Writes remain RPC-only.
alter policy read_states_read on public.conversation_read_states
  using(app_private.chat_participant(conversation_id));
-- Publication may be absent in local SQL emulators. Hosted Supabase has it.
do $$ declare t text; begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
 foreach t in array array['conversations','messages','conversation_read_states'] loop
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
 execute format('alter publication supabase_realtime add table public.%I',t);
 end if; end loop; end if;
end $$;
