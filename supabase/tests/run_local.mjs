// Local PostgreSQL policy test. Stub Auth and Storage tables emulate SQL/RLS only.
// Does not call hosted Supabase or validate real Storage signing/HTTP behavior.
import { readFileSync } from 'node:fs';
import { PGlite } from '../../tmp/db-check/node_modules/@electric-sql/pglite/dist/index.js';

const db = new PGlite();
const migration = (name) => readFileSync(new URL(`../migrations/${name}`, import.meta.url), 'utf8');
const files = [
  '20261112000100_foundation.sql',
  '20261112000200_marketplace.sql',
  '20261112000300_api_storage_moderation.sql',
  '20261112000400_reference_data.sql',
  '20261112000500_conversation_read_state_covering_index.sql',
  '20261113000100_owner_listing_api.sql',
  '20261117000100_persistent_messaging.sql',
  '20261128000100_public_seller_profile.sql',
  '20261128000200_public_listing_image_reads.sql',
  '20261204000100_push_notifications.sql',
];
const ids = {
  seller: '10000000-0000-4000-8000-000000000001',
  buyer: '10000000-0000-4000-8000-000000000002',
  stranger: '10000000-0000-4000-8000-000000000003',
  operator: '10000000-0000-4000-8000-000000000004',
  listing: '20000000-0000-4000-8000-000000000001',
  listingRequest: '21000000-0000-4000-8000-000000000001',
};
let checks = 0;
const run = async (sql) => db.exec(sql);
const one = async (sql) => (await db.query(sql)).rows[0];
const assert = (condition, label) => {
  if (!condition) throw new Error(`FAIL: ${label}`);
  checks++;
};
const denied = async (sql, label) => {
  try { await run(sql); }
  catch (error) {
    if (error.code === '42501' || /permission denied|row-level security/i.test(error.message)) {
      checks++; return;
    }
    throw new Error(`${label}: unexpected ${error.message}`);
  }
  throw new Error(`FAIL: ${label} was allowed`);
};
const noRows = async (sql, label) => {
  const result = await db.query(sql);
  assert(result.rows.length === 0, label);
};
const as = async (role, id = '') => {
  await run('reset role');
  await run(`select set_config('request.jwt.claim.sub','${id}',false)`);
  await run(`set role ${role}`);
};

try {
  await run(`
    create role anon; create role authenticated; create role service_role bypassrls;
    create function public.rls_auto_enable() returns void language plpgsql as $$ begin end $$;
    create schema auth; create table auth.users(id uuid primary key);
    create function auth.uid() returns uuid language sql stable as $$
      select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema auth to anon,authenticated;
    create schema storage;
    create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text,name text,
      unique(bucket_id,name));
    alter table storage.objects enable row level security;
    grant usage on schema storage to anon,authenticated;
    grant select,insert,delete on storage.objects to anon,authenticated;
  `);
  for (const file of files) {
    await run(migration(file));
    console.log(`PASS migration ${file}`);
  }
  assert((await one('select count(*)::int n from public.categories')).n === 11, '11 categories');
  assert((await one('select count(*)::int n from public.subcategories')).n === 57, '57 subcategories');
  assert((await one("select count(*)::int n from public.subcategories where allows_salary")).n === 1,
    'salary only on job subcategory');
  assert(!(await one("select has_function_privilege('anon','public.rls_auto_enable()','EXECUTE') allowed")).allowed,
    'anon cannot execute legacy SECURITY DEFINER helper');
  assert(!(await one("select has_function_privilege('authenticated','public.rls_auto_enable()','EXECUTE') allowed")).allowed,
    'authenticated cannot execute legacy SECURITY DEFINER helper');
  const readCursorIndex = await one(`select pg_get_indexdef(indexrelid) indexdef
    from pg_index
    where indexrelid =
      'public.conversation_read_states_last_read_message_fk_idx'::regclass`);
  assert(readCursorIndex.indexdef ===
    'CREATE INDEX conversation_read_states_last_read_message_fk_idx ON public.conversation_read_states USING btree (conversation_id, last_read_message_id)',
  'read-state composite foreign key has exact covering index');
  const ownerPageIndex = await one(`select pg_get_indexdef(indexrelid) indexdef from pg_index
    where indexrelid='public.listings_owner_created_idx'::regclass`);
  assert(ownerPageIndex.indexdef ===
    'CREATE INDEX listings_owner_created_idx ON public.listings USING btree (owner_id, created_at DESC, id DESC)',
    'owner keyset page has matching composite index');
  // Every subcategory must support contact mode; all 56 other categories can publish free/fixed.
  for (const row of (await db.query('select id,allows_salary from public.subcategories')).rows) {
    assert(row.allows_salary === (row.id === 'jobs-postings'), `pricing taxonomy ${row.id}`);
  }
  await run(`insert into auth.users(id) values
    ('${ids.seller}'),('${ids.buyer}'),('${ids.stranger}'),('${ids.operator}');
    insert into public.profiles(id,display_name) values
    ('${ids.seller}','Seller'),('${ids.buyer}','Buyer'),('${ids.stranger}','Stranger'),('${ids.operator}','Operator');
    update public.profiles set area_id = (select id from public.areas where id <> 'gombe' limit 1)
    where id = '${ids.seller}';
    insert into app_private.operators(user_id) values('${ids.operator}');`);
  await as('anon');
  await denied('select count(*)::int n from public.profiles', 'anon profile read denied');
  await denied(`insert into public.listings(owner_id,client_request_id,subcategory_id,area_id,title,
    description,pricing_mode) values('${ids.seller}',gen_random_uuid(),'shopping-electronics','gombe',
    'Test item','A sufficiently detailed test item','contact')`, 'anon listing write');
  await as('authenticated', ids.seller);
  for (const sub of (await db.query('select id,has_condition,allows_salary from public.subcategories')).rows) {
    const condition = sub.has_condition ? ",'good'" : ',null';
    const modes = sub.allows_salary ? ['contact'] : ['contact','free','fixed'];
    for (const mode of modes) {
      const price = mode === 'fixed' ? ',25,\'USD\'' : ',null,null';
      await run(`insert into public.listings(client_request_id,subcategory_id,area_id,title,description,
        pricing_mode,condition_code,price_amount,currency_code) values(gen_random_uuid(),
        '${sub.id}','gombe','Category pricing test','Detailed category pricing validation',
        '${mode}'${condition}${price})`);
      checks++;
    }
  }
  await run(`insert into public.listings(id,client_request_id,subcategory_id,area_id,title,description,
    pricing_mode,condition_code) values('${ids.listing}','${ids.listingRequest}','shopping-electronics','gombe',
    'Test headphones','Detailed item description for security tests','contact','good');`);
  await run(`insert into public.listings(client_request_id,subcategory_id,area_id,title,description,
    pricing_mode) values(gen_random_uuid(),'jobs-postings','gombe',
    'Test job posting','A detailed description of this job posting','salary');`).then(
    () => { throw new Error('FAIL salary amount constraint'); },
    (error) => assert(error.code === '23514' ||
      (error.code === 'P0001' && error.message === 'Unsupported currency or price precision'),
    'salary needs amount and period'));
  await run(`insert into public.listings(client_request_id,subcategory_id,area_id,title,description,
    pricing_mode,price_amount,currency_code,salary_period) values(gen_random_uuid(),
    'jobs-postings','gombe','Test job posting','A detailed description of this job posting',
    'salary',100,'USD','month');`);
  await run(`insert into public.listings(client_request_id,subcategory_id,area_id,title,description,
    pricing_mode,condition_code) values(gen_random_uuid(),'shopping-books','gombe',
    'Free test book','A detailed description of this free book','free','good');`);
  await run(`insert into public.listings(client_request_id,subcategory_id,area_id,title,description,
    pricing_mode,price_amount,currency_code,condition_code) values(gen_random_uuid(),
    'shopping-phones','gombe','Fixed test phone','A detailed description of this phone',
    'fixed',25,'USD','good');`);
  await denied(`update public.profiles set verified=true where id='${ids.seller}'`, 'self verification');
  await denied(`update public.profiles set account_status='suspended' where id='${ids.seller}'`, 'self suspension');
  await denied(`update public.listings set moderation_status='hidden' where id='${ids.listing}'`, 'member moderation');
  await denied(`update public.listings set featured_until=now()+interval '1 day' where id='${ids.listing}'`,
    'member featuring');
  await denied(`update public.listings set owner_id='${ids.buyer}' where id='${ids.listing}'`,
    'owner identity protected');
  await denied(`insert into storage.objects(bucket_id,name) values('listing-images',
    '${ids.buyer}/${ids.listing}/spoof.jpg')`, 'image path spoof');
  const image = await one(`select id,object_key from public.reserve_listing_image('${ids.listing}',1::smallint,'jpg')`);
  assert(image.object_key.startsWith(`${ids.seller}/${ids.listing}/`), 'reserved owner path');
  await run(`insert into storage.objects(bucket_id,name) values('listing-images','${image.object_key}')`);
  assert((await one(`select count(id)::int n from public.listing_images where id='${image.id}'`)).n === 1,
    'draft owner can read pending image metadata');
  assert((await one(`select count(*)::int n from storage.objects where name='${image.object_key}'`)).n === 1,
    'draft owner can read reserved object');
  await as('anon');
  assert((await one(`select count(id)::int n from public.listing_images where id='${image.id}'`)).n === 0,
    'anonymous cannot see pending image metadata');
  assert((await one(`select count(*)::int n from storage.objects where name='${image.object_key}'`)).n === 0,
    'anon cannot sign pending object');
  await as('authenticated', ids.seller);
  await run(`select public.finalize_listing_image('${image.id}')`);
  await run(`update public.listings set status='active' where id='${ids.listing}'`);
  const ownListing = await one(`select * from public.get_own_listing('${ids.listing}')`);
  assert(ownListing.client_request_id === ids.listingRequest, 'owner retrieves retry identifier');
  assert(ownListing.status === 'active' && ownListing.moderation_status === 'visible',
    'owner retrieves edit and control state');
  const ownCollection = await one(`select * from public.list_own_listings()
    where id='${ids.listing}'`);
  assert(ownCollection.client_request_id === ids.listingRequest && ownCollection.status === 'active',
    'owner collection includes retry and lifecycle state');
  assert((await one(`select count(*)::int n from public.list_own_listings()
    where status='draft'`)).n > 0, 'owner collection includes private drafts');
  assert((await one(`select count(*)::int n from public.list_own_listings(p_limit=>1)`)).n === 1,
    'owner collection enforces requested page size');
  try {
    await run(`select * from public.list_own_listings(p_limit=>51)`);
    throw new Error('FAIL invalid owner page size was accepted');
  } catch (error) {
    assert(error.code === '22023', 'invalid owner page size rejected');
  }
  assert(JSON.stringify(Object.keys(ownCollection)) === JSON.stringify([
    'id','client_request_id','subcategory_id','area_id','title','description','pricing_mode',
    'price_amount','currency_code','salary_period','condition_code','negotiable','status',
    'moderation_status','featured_until','created_at','updated_at',
  ]), 'owner collection has exact explicit projection');
  const ownImage = await one(`select * from public.list_own_listing_images()
    where listing_id='${ids.listing}'`);
  assert(ownImage.id === image.id && ownImage.upload_state === 'ready',
    'owner image collection exposes retry state only to owner');
  await as('anon');
  await denied('select * from public.list_own_listings()', 'anon owner collection execution');
  await denied('select * from public.list_own_listing_images()', 'anon owner images execution');
  assert((await one(`select count(*)::int n from public.listings where id='${ids.listing}'`)).n === 1,
    'anon published listing');
  assert((await one(`select title from public.listings where id='${ids.listing}'`)).title === 'Test headphones',
    'anon can read approved public listing column');
  assert((await one(`select count(*)::int n from storage.objects where name='${image.object_key}'`)).n === 1,
    'anon may sign published object through SELECT policy');
  assert((await one(`select count(*)::int n from public.search_listings(p_query=>'headphones')
    where id='${ids.listing}'`)).n === 1, 'anon search includes published listing');
  await denied('select client_request_id from public.listings', 'anon client retry identifier');
  await denied('select moderation_status,featured_until,status,owner_id from public.listings',
    'anon protected listing controls');
  await denied('select * from public.listings', 'anon wildcard listing read');
  const publicListing = await one(`select * from public.search_listings(p_query=>'headphones')`);
  const publicColumns = [
    'id','subcategory_id','area_id','title','description','pricing_mode','price_amount',
    'currency_code','salary_period','condition_code','negotiable','seller_id',
    'seller_display_name','seller_verified','is_featured','created_at','updated_at',
  ];
  assert(JSON.stringify(Object.keys(publicListing)) === JSON.stringify(publicColumns),
    'search returns only approved public columns');
  assert(!('client_request_id' in publicListing) && !('moderation_status' in publicListing)
    && !('featured_until' in publicListing) && !('status' in publicListing),
  'search omits retry and control fields');
  const sellerProjection = await one(`select * from public.get_listing_seller('${ids.listing}')`);
  assert(JSON.stringify(Object.keys(sellerProjection)) ===
    JSON.stringify(['id','display_name','verified','joined_at']),
  'seller RPC remains limited to safe projection');
  await as('authenticated', ids.buyer);
  await denied('select client_request_id from public.listings', 'second user client retry identifier');
  await denied('select moderation_status,featured_until,status,owner_id from public.listings',
    'second user protected listing controls');
  assert((await one(`select count(*)::int n from public.get_own_listing('${ids.listing}')`)).n === 0,
    'second user cannot use owner projection');
  assert((await one(`select count(*)::int n from public.list_own_listings()
    where id='${ids.listing}'`)).n === 0, 'second user cannot enumerate owner listings');
  assert((await one(`select count(*)::int n from public.list_own_listing_images()
    where listing_id='${ids.listing}'`)).n === 0, 'second user cannot enumerate owner images');
  assert((await one(`select title from public.listings where id='${ids.listing}'`)).title === 'Test headphones',
    'second user can read approved public listing column');
  await denied(`insert into public.messages(conversation_id,sender_id,body,client_request_id)
    values(gen_random_uuid(),'${ids.seller}','Spoof',gen_random_uuid())`, 'direct sender spoof');
  await noRows(`update public.listings set title='Hijacked item' where id='${ids.listing}' returning id`,
    'second user listing update');
  const conversation = await one(`select public.start_conversation('${ids.listing}') id`);
  await run(`insert into public.favorites(user_id,listing_id) values('${ids.buyer}','${ids.listing}')`);
  assert((await one('select count(*)::int n from public.favorites')).n === 1, 'buyer sees saved favorite');
  try {
    await run(`insert into public.favorites(user_id,listing_id) values('${ids.buyer}','${ids.listing}')`);
    throw new Error('Duplicate favorite unexpectedly accepted');
  } catch (error) {
    assert(error.code === '23505', 'favorite composite key prevents duplicate saves');
  }
  await as('authenticated', ids.stranger);
  await noRows('select * from public.favorites', 'other account cannot read buyer favorites');
  await denied(`insert into public.favorites(user_id,listing_id) values('${ids.buyer}','${ids.listing}')`, 'other account cannot write buyer favorites');
  await noRows(`delete from public.favorites where user_id='${ids.buyer}' returning listing_id`, 'other account cannot remove buyer favorites');
  await as('authenticated', ids.buyer);
  assert((await one('delete from public.favorites returning listing_id')).listing_id === ids.listing, 'buyer can remove own favorite');
  assert((await one(`select public.start_conversation('${ids.listing}') id`)).id === conversation.id,
    'starting same listing conversation is idempotent');
  const message = await one(`select id,sender_id from public.send_message('${conversation.id}',
    'Hello seller',gen_random_uuid())`);
  assert(message.sender_id === ids.buyer, 'RPC derives sender');
  const retryId = '40000000-0000-4000-8000-000000000001';
  const firstSend = await one(`select id from public.send_message('${conversation.id}','Retry proof','${retryId}')`);
  const retrySend = await one(`select id from public.send_message('${conversation.id}','Retry proof','${retryId}')`);
  assert(firstSend.id === retrySend.id, 'retry returns same persisted message');
  assert(Number((await one('select * from public.list_chat_threads()')).unread_count) === 0, 'own sends not unread');
  assert((await one("select count(id)::int n from public.notification_history where kind='message'")).n === 0,
    'sender does not receive a message notification');
  await as('authenticated', ids.seller);
  assert((await one("select count(id)::int n from public.notification_history where kind='message'")).n === 2,
    'recipient receives one history entry per unique message');
  assert(Number((await one('select * from public.list_chat_threads()')).unread_count) === 2, 'incoming unread count');
  await run(`select public.read_chat_through('${conversation.id}','${message.id}')`);
  assert(Number((await one('select * from public.list_chat_threads()')).unread_count) === 1, 'snapshot preserves later unread');
  assert((await one("select count(id)::int n from public.notification_history where kind='message' and read_at is null")).n === 1,
    'chat read cursor clears only notifications through the same message');
  await run(`select public.read_chat_through('${conversation.id}','${firstSend.id}')`);
  await run(`select public.read_chat_through('${conversation.id}','${message.id}')`);
  assert(Number((await one('select * from public.list_chat_threads()')).unread_count) === 0, 'read cursor cannot regress');
  await denied(`select public.start_conversation('${ids.listing}')`, 'seller cannot message self');
  const reply = await one(`select id,sender_id from public.send_message(
    '${conversation.id}','Seller reply',gen_random_uuid())`);
  assert(reply.sender_id === ids.seller, 'seller reply derives authenticated sender');
  await as('authenticated', ids.buyer);
  const context = await one(`select * from public.get_chat_context('${conversation.id}','${ids.listing}')`);
  assert(context.peer_read_id === firstSend.id, 'buyer receives seller receipt');
  const buyerThread = await one('select * from public.list_chat_threads()');
  assert(buyerThread.last_body === 'Seller reply' && Number(buyerThread.unread_count) === 1,
    'seller reply becomes latest buyer activity and unread');
  assert(buyerThread.cover_key === image.object_key, 'public ready cover can be signed through Storage');
  await noRows(`select * from public.get_chat_context('${conversation.id}',gen_random_uuid())`, 'thread rejects mismatched listing');
  assert((await one(`select count(*)::int n from public.conversation_read_states
    where conversation_id='${conversation.id}'`)).n === 2, 'participants may subscribe to both read states');
  await denied(`update public.conversation_read_states set last_read_message_id=null
    where conversation_id='${conversation.id}'`, 'receipt writes require RPC');
  await as('authenticated', ids.stranger);
  await noRows('select * from public.list_chat_threads()', 'stranger inbox empty');
  await denied(`select public.read_chat_through('${conversation.id}','${message.id}')`, 'stranger read denied');
  await noRows(`select * from public.get_chat_context('${conversation.id}','${ids.listing}')`, 'stranger context denied');
  await noRows(`select * from public.conversation_read_states where conversation_id='${conversation.id}'`, 'stranger receipts hidden');
  await as('anon');
  await denied('select * from public.list_chat_threads()', 'anon inbox denied');
  await denied(`select * from public.get_chat_context('${conversation.id}','${ids.listing}')`, 'anon context denied');
  await denied(`select public.read_chat_through('${conversation.id}','${message.id}')`, 'anon read denied');
  await as('authenticated', ids.buyer);
  await run(`insert into public.blocks(blocked_id) values('${ids.seller}')`);
  assert((await one(`select count(*)::int n from public.listings where id='${ids.listing}'`)).n === 0,
    'blocked user cannot discover seller listing');
  assert((await one(`select count(*)::int n from public.get_public_seller('${ids.seller}')`)).n === 0,
    'blocked user cannot discover seller profile');
  assert((await one(`select count(*)::int n from public.list_public_seller_listings('${ids.seller}')`)).n === 0,
    'blocked user cannot discover seller public listings');
  await as('anon');
  const sellerProfile = await one(`select * from public.get_public_seller('${ids.seller}')`);
  assert(Object.keys(sellerProfile).sort().join(',') === 'active_count,avatar_url,display_name,joined_at,location',
    'public profile projects only public fields');
  assert(Number(sellerProfile.active_count) === 1, 'public seller count excludes drafts');
  assert(sellerProfile.location === 'Gombe', 'public seller location comes from the listing, not the account');
  assert((await one(`select id from public.list_public_seller_listings('${ids.seller}')`)).id === ids.listing,
    'public seller exposes the active listing');
  assert((await one(`select count(id)::int n from public.listing_images where id='${image.id}'`)).n === 1,
    'anonymous can read ready metadata for a public listing');
  await as('authenticated', ids.buyer);
  assert((await one(`select count(*)::int n from storage.objects where name='${image.object_key}'`)).n === 0,
    'blocked user cannot sign seller image');
  assert((await one('select * from public.list_chat_threads()')).cover_key === null,
    'blocked user receives no private image key in inbox');
  await denied(`select public.send_message('${conversation.id}','Blocked',gen_random_uuid())`,
    'blocked sender');
  await as('authenticated', ids.seller);
  await denied(`select public.send_message('${conversation.id}','Reverse block',gen_random_uuid())`,
    'blocked recipient');
  await as('authenticated', ids.stranger);
  assert((await one(`select count(*)::int n from public.messages where conversation_id='${conversation.id}'`)).n === 0,
    'stranger cannot read messages');
  await denied(`select public.send_message('${conversation.id}','Spoof',gen_random_uuid())`,
    'stranger cannot spoof participant');
  await denied(`select public.moderate_profile('${ids.operator}','${ids.seller}',
    'suspended',false,'Policy violation')`, 'member cannot invoke moderation');
  const report = await one(`insert into public.reports(listing_id,reason) values('${ids.listing}','spam') returning id`);
  await denied(`update public.reports set status='resolved' where id='${report.id}'`,
    'member cannot resolve report');
  await as('service_role', ids.operator);
  await denied(`select public.moderate_profile('${ids.stranger}','${ids.seller}',
    'suspended',false,'Policy violation')`, 'nonoperator cannot moderate');
  await run(`select public.moderate_profile('${ids.operator}','${ids.seller}',
    'suspended',false,'Policy violation')`);
  assert((await one(`select count(*)::int n from app_private.moderation_events
    where subject_type='profile' and actor_id='${ids.operator}'`)).n === 1, 'audit of suspension');
  await run(`select public.moderate_listing('${ids.operator}','${ids.listing}',
    'hidden',now()+interval '1 day','Fraud investigation')`);
  assert((await one(`select count(*)::int n from app_private.moderation_events
    where subject_type='listing' and actor_id='${ids.operator}'`)).n === 1, 'audit of listing controls');
  await run(`select public.resolve_report('${ids.operator}','${report.id}','resolved','Confirmed spam')`);
  assert((await one(`select status from public.reports where id='${report.id}'`)).status === 'resolved',
    'operator resolved report');
  assert((await one(`select count(*)::int n from app_private.moderation_events
    where subject_type='report' and actor_id='${ids.operator}'`)).n === 1, 'audit of report resolution');
  await as('authenticated', ids.seller);
  await noRows(`update public.listings set title='Suspended edit' where id='${ids.listing}' returning id`,
    'suspended owner cannot edit');
  assert((await one(`select count(*)::int n from public.list_own_listings()
    where id='${ids.listing}'`)).n === 1, 'suspended owner may still read own listing history');
  await as('anon');
  assert((await one(`select count(*)::int n from public.listings where id='${ids.listing}'`)).n === 0,
    'suspended and hidden listing invisible');
  assert((await one(`select count(*)::int n from public.get_public_seller('${ids.seller}')`)).n === 0,
    'suspended seller profile invisible');
  assert((await one(`select count(*)::int n from storage.objects where name='${image.object_key}'`)).n === 0,
    'anon cannot sign hidden image');
  await denied('select id from public.notification_history', 'anonymous notification history denied');
  const installation = '30000000-0000-4000-8000-000000000001';
  const broadcast = '30000000-0000-4000-8000-000000000002';
  await as('authenticated', ids.buyer);
  await run(`select public.register_push_installation('${installation}', 'fixture-token-for-local-sql-checks','android','fr')`);
  await run('select public.set_push_preference(true)');
  await denied('select token from app_private.push_installations', 'member cannot read device tokens');
  await denied('select * from public.claim_push_notifications()', 'member cannot claim delivery jobs');
  await denied(`select public.schedule_push_broadcast('${broadcast}','Hello','Test')`, 'ordinary member cannot broadcast');
  await as('authenticated', ids.operator);
  const schedule = `select public.schedule_push_broadcast('${broadcast}','Hello','Test',now(),array['${ids.buyer}']::uuid[])`;
  await run(schedule);
  await run(schedule);
  await as('service_role');
  const delivery = await one('select * from public.claim_push_notifications()');
  assert(delivery.installation_id === installation && delivery.language === 'fr', 'selected push claimed in device locale');
  assert((await one('select count(*)::int n from public.claim_push_notifications()')).n === 0, 'claimed delivery is not resent');
  await run(`select public.finish_push_notification('${delivery.notification_id}','${installation}','${delivery.attempt_id}','accepted')`);
  await as('authenticated', ids.stranger);
  assert((await one(`select count(id)::int n from public.notification_history where id='${delivery.notification_id}'`)).n === 0,
    'another user cannot read notification history');
  await denied("select public.register_push_installation('30000000-0000-4000-8000-000000000003','fixture-token-for-local-sql-checks','android','en')",
    'another account cannot claim a bound token using a different installation');
  await run(`select public.read_notification('${delivery.notification_id}')`);
  await run(`select public.unregister_push_installation('${installation}')`);
  await as('authenticated', ids.buyer);
  assert((await one(`select read_at from public.notification_history where id='${delivery.notification_id}'`)).read_at === null,
    'another user cannot mark a notification read');
  await run(`select public.read_notification('${delivery.notification_id}')`);
  assert((await one(`select read_at from public.notification_history where id='${delivery.notification_id}'`)).read_at !== null,
    'recipient can mark a notification read');
  await as('authenticated', ids.operator);
  const receipt = await one(`select * from public.push_broadcast_status('${broadcast}')`);
  assert(receipt.published && Number(receipt.inbox_rows) === 1 && Number(receipt.accepted) === 1,
    'operator sees one published notification and its accepted dispatch');
  console.log(`PASS ${checks} authorization/schema assertions (local SQL emulator)`);
} finally { await db.close(); }
