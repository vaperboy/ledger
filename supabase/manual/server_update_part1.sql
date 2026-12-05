create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);
do $run0067$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0067') then
    execute $mig0067$
create table public.live_feed (
  id bigint generated always as identity primary key,
  topic text not null check (char_length(topic) between 1 and 80),
  kind text not null check (char_length(kind) between 1 and 40),
  ref text not null default '' check (char_length(ref) <= 80),
  at timestamptz not null default now()
);
create index live_feed_topic_id on public.live_feed (topic, id);
create index live_feed_at on public.live_feed (at);
alter table public.live_feed enable row level security;
revoke all on public.live_feed from anon, authenticated;
grant select on public.live_feed to authenticated;
create policy live_feed_read on public.live_feed for select to authenticated using (
  topic in ('auctions', 'market', 'exchange', 'startups', 'news', 'world')
  or topic like 'exchange:%'
  or topic = 'u:' || auth.uid()::text);

create function private.pulse(p_topic text, p_kind text, p_ref text default '') returns void
language plpgsql security definer set search_path = '' as $$
declare fid bigint; r text := left(coalesce(p_ref, ''), 80); k text := left(coalesce(p_kind, ''), 40);
begin
  if p_topic is null or p_topic = 'u:' or k = '' then return; end if;
  if exists (select 1 from public.live_feed where topic = p_topic and kind = k and ref = r and at >= now() - interval '1 second') then return; end if;
  insert into public.live_feed (topic, kind, ref) values (p_topic, k, r) returning id into fid;
  if fid % 500 = 0 then delete from public.live_feed where at < now() - interval '2 days'; end if;
end $$;

create function private.pulse_row() returns trigger language plpgsql security definer set search_path = '' as $$
declare j jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end; k text := lower(tg_op);
begin
  case tg_table_name
    when 'market_listings' then perform private.pulse('market', k, j ->> 'id'); perform private.pulse('u:' || (j ->> 'seller_id'), 'listing', j ->> 'id');
    when 'market_offers' then perform private.pulse('u:' || (j ->> 'seller_id'), 'deal', j ->> 'id'); perform private.pulse('u:' || (j ->> 'buyer_id'), 'deal', j ->> 'id');
    when 'auctions' then perform private.pulse('auctions', k, j ->> 'id');
    when 'auction_bids' then perform private.pulse('auctions', 'bid', j ->> 'auction_id');
    when 'exchange_listings' then perform private.pulse('exchange', k, j ->> 'id');
    when 'exchange_orders' then perform private.pulse('exchange:' || (j ->> 'listing_id'), 'order', j ->> 'id');
    when 'exchange_trades' then perform private.pulse('exchange:' || (j ->> 'listing_id'), 'trade', j ->> 'id'); perform private.pulse('exchange', 'trade', j ->> 'listing_id');
    when 'startups' then perform private.pulse('startups', k, j ->> 'id');
    when 'startup_offers' then perform private.pulse('startups', 'offer', j ->> 'startup_id');
    when 'startup_investments' then perform private.pulse('startups', 'invest', j ->> 'startup_id');
    when 'friendships' then perform private.pulse('u:' || (j ->> 'requester_id'), 'friends', j ->> 'id'); perform private.pulse('u:' || (j ->> 'addressee_id'), 'friends', j ->> 'id');
    when 'friend_gifts' then perform private.pulse('u:' || (j ->> 'recipient_id'), 'gift', j ->> 'id');
    when 'settlements' then perform private.pulse('u:' || (j ->> 'recipient_id'), 'settlement', j ->> 'id');
    when 'company_listings' then perform private.pulse('market', 'company', j ->> 'id');
    when 'company_offers' then
      perform private.pulse('u:' || (j ->> 'buyer_id'), 'deal', j ->> 'id');
      perform private.pulse('u:' || (select l.owner_id::text from public.company_listings l where l.id = (j ->> 'listing_id')::uuid), 'deal', j ->> 'id');
    when 'venture_votes' then
      perform private.pulse('u:' || p.member_id::text, 'vote', j ->> 'item_id')
        from public.venture_items i join public.venture_meetings m on m.id = i.meeting_id join public.venture_partners p on p.venture_id = m.venture_id
       where i.id = (j ->> 'item_id')::uuid;
    when 'venture_invites' then perform private.pulse('u:' || (j ->> 'invitee_id'), 'venture', j ->> 'id');
    when 'venture_buybacks' then perform private.pulse('u:' || (j ->> 'buyer_id'), 'venture', j ->> 'id'); perform private.pulse('u:' || (j ->> 'seller_id'), 'venture', j ->> 'id');
    when 'supply_contracts' then perform private.pulse('u:' || (j ->> 'buyer_id'), 'supply', j ->> 'id'); perform private.pulse('u:' || (j ->> 'supplier_id'), 'supply', j ->> 'id');
    when 'elections' then perform private.pulse('world', 'election', j ->> 'id');
    when 'election_ballots' then perform private.pulse('world', 'ballot', j ->> 'election_id');
    when 'world_rules' then perform private.pulse('world', 'rule', j ->> 'key');
    when 'country_policy' then perform private.pulse('world', 'policy', j ->> 'country_code');
    when 'player_events' then perform private.pulse('news', 'event', j ->> 'id');
    else null;
  end case;
  return null;
end $$;

do $$
declare t text;
begin
  foreach t in array array['market_listings', 'market_offers', 'auctions', 'auction_bids', 'exchange_listings', 'exchange_orders', 'exchange_trades', 'startups',
                           'startup_offers', 'startup_investments', 'friendships', 'friend_gifts', 'settlements', 'company_listings', 'company_offers', 'venture_votes',
                           'venture_invites', 'venture_buybacks', 'supply_contracts', 'elections', 'election_ballots', 'world_rules', 'country_policy', 'player_events'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_pulse', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function private.pulse_row()', t || '_pulse', t);
  end loop;
end $$;

create function public.live_since(p_after bigint default null, p_topics text[] default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); want text[]; rows jsonb; last bigint; oldest bigint;
begin
  select coalesce(array_agg(t), '{}') into want from unnest(coalesce(p_topics, array['auctions', 'market', 'exchange', 'startups', 'news', 'world'])) t
   where t in ('auctions', 'market', 'exchange', 'startups', 'news', 'world') or t like 'exchange:%';
  want := want || array['u:' || uid::text];
  if p_after is null then
    return jsonb_build_object('cursor', coalesce((select max(id) from public.live_feed), 0), 'events', '[]'::jsonb, 'reset', false, 'now', extract(epoch from now()));
  end if;
  select min(id) into oldest from public.live_feed;
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'topic', f.topic, 'kind', f.kind, 'ref', f.ref) order by f.id), '[]'::jsonb), coalesce(max(f.id), p_after)
    into rows, last from (select * from public.live_feed where id > p_after and topic = any (want) order by id limit 200) f;
  return jsonb_build_object('cursor', last, 'events', rows, 'reset', oldest is not null and p_after < oldest - 1 and p_after > 0, 'now', extract(epoch from now()));
end $$;
revoke execute on function public.live_since(bigint, text[]) from public, anon;
grant execute on function public.live_since(bigint, text[]) to authenticated;
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'live_feed') then
    alter publication supabase_realtime add table public.live_feed;
  end if;
end $$;

$mig0067$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0067', 'live_feed');
    raise notice 'applied 0067';
  else
    raise notice 'already applied 0067';
  end if;
end $run0067$;

do $run0068$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0068') then
    execute $mig0068$
create table public.device_leases (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  device_id text not null check (char_length(device_id) between 8 and 200),
  epoch bigint not null default 1,
  leased_at timestamptz not null default now(),
  renewed_at timestamptz not null default now()
);
alter table public.device_leases enable row level security;
revoke all on public.device_leases from anon, authenticated;

create function private.require_lease(uid uuid, p_device text) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.device_leases;
begin
  if p_device is null then return; end if;
  if char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into l from public.device_leases where user_id = uid for update;
  if not found then
    insert into public.device_leases (user_id, device_id) values (uid, p_device) on conflict (user_id) do nothing;
    return;
  end if;
  if l.device_id = p_device then
    if l.renewed_at < now() - interval '20 seconds' then update public.device_leases set renewed_at = now() where user_id = uid; end if;
    return;
  end if;
  if l.renewed_at > now() - interval '120 seconds' then raise exception 'other_device' using errcode = 'P0001'; end if;
  update public.device_leases set device_id = p_device, epoch = epoch + 1, leased_at = now(), renewed_at = now() where user_id = uid;
end $$;

create function public.claim_device(p_device text, p_takeover boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.device_leases;
begin
  if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into l from public.device_leases where user_id = uid for update;
  if not found then
    insert into public.device_leases (user_id, device_id) values (uid, p_device) returning * into l;
  elsif l.device_id <> p_device and (p_takeover or l.renewed_at <= now() - interval '120 seconds') then
    update public.device_leases set device_id = p_device, epoch = epoch + 1, leased_at = now(), renewed_at = now() where user_id = uid returning * into l;
  elsif l.device_id = p_device then
    update public.device_leases set renewed_at = now() where user_id = uid returning * into l;
  end if;
  return jsonb_build_object('holder', case when l.device_id = p_device then 'me' else 'other' end, 'epoch', l.epoch,
                            'since', extract(epoch from l.leased_at), 'idleSeconds', extract(epoch from (now() - l.renewed_at)), 'now', extract(epoch from now()));
end $$;

alter table public.save_blobs add column if not exists rev bigint not null default 0;

create function public.save_game(p_slot int, p_payload text, p_expect bigint default null, p_force boolean default false, p_device text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur public.save_blobs;
begin
  if p_slot is null or p_slot not between 0 and 9 or p_payload is null or char_length(p_payload) > 8000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_lease(uid, p_device);
  select * into cur from public.save_blobs where user_id = uid and slot = p_slot for update;
  if not found then
    insert into public.save_blobs (user_id, slot, payload, version, updated_at, rev) values (uid, p_slot, p_payload, 1, now(), 1);
    return jsonb_build_object('rev', 1);
  end if;
  if not p_force and coalesce(p_expect, 0) <> cur.rev then raise exception 'save_conflict' using errcode = 'P0001'; end if;
  update public.save_blobs set payload = p_payload, updated_at = now(), rev = cur.rev + 1 where user_id = uid and slot = p_slot;
  return jsonb_build_object('rev', cur.rev + 1);
end $$;
create function public.save_rev(p_slot int default 0) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce((select rev from public.save_blobs where user_id = private.require_player() and slot = p_slot), 0);
$$;

alter table public.settlements add column if not exists reserved_by text, add column if not exists reserved_until timestamptz;
create function public.reserve_settlements(p_device text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); rows jsonb;
begin
  if p_device is null or char_length(p_device) not between 8 and 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  with picked as (
    select id from public.settlements where recipient_id = uid and claimed_at is null
       and (reserved_until is null or reserved_until < now() or reserved_by = p_device) order by created_at, id limit 200 for update skip locked),
  upd as (
    update public.settlements s set reserved_by = p_device, reserved_until = now() + interval '5 minutes' from picked where s.id = picked.id returning s.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'amount', u.amount, 'currency', u.currency, 'kind', u.kind, 'ref', u.ref, 'label', u.label,
           'meta', u.meta, 'createdAt', u.created_at) order by u.created_at, u.id), '[]'::jsonb) into rows from upd u;
  return rows;
end $$;
revoke execute on function public.claim_device(text, boolean), public.save_game(int, text, bigint, boolean, text), public.save_rev(int), public.reserve_settlements(text) from public, anon;
grant execute on function public.claim_device(text, boolean), public.save_game(int, text, bigint, boolean, text), public.save_rev(int), public.reserve_settlements(text) to authenticated;

$mig0068$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0068', 'device_lease');
    raise notice 'applied 0068';
  else
    raise notice 'already applied 0068';
  end if;
end $run0068$;

do $run0069$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0069') then
    execute $mig0069$
create function private.bump_rev() returns trigger language plpgsql as $$
begin new.rev := old.rev + 1; return new; end $$;
do $$
declare t text;
begin
  foreach t in array array['market_listings', 'market_offers', 'company_listings', 'company_offers', 'startup_offers', 'venture_invites', 'venture_buybacks', 'auctions'] loop
    execute format('alter table public.%I add column if not exists rev int not null default 0', t);
    execute format('drop trigger if exists %I on public.%I', t || '_rev', t);
    execute format('create trigger %I before update on public.%I for each row execute function private.bump_rev()', t || '_rev', t);
  end loop;
end $$;

create or replace function private.market_deal_json(o public.market_offers, viewer uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare l public.market_listings; other uuid; p public.profiles;
begin
  select * into l from public.market_listings where id = o.listing_id;
  other := case when viewer = o.buyer_id then o.seller_id else o.buyer_id end;
  select * into p from public.profiles where id = other;
  return jsonb_build_object(
    'id', o.id, 'rev', o.rev, 'listingID', o.listing_id, 'role', case when viewer = o.buyer_id then 'buyer' else 'seller' end,
    'kind', o.kind, 'price', o.price, 'specialPrice', o.special_price, 'finalPrice', o.final_price, 'status', o.status,
    'title', l.title, 'itemKind', l.kind, 'family', l.item ->> 'family', 'currency', l.currency, 'listingPrice', l.price, 'listingStatus', l.status,
    'otherID', other, 'otherName', coalesce(p.display_name, 'Player'), 'otherCode', p.code,
    'otherOnline', coalesce(p.last_seen_at > now() - interval '5 minutes', false),
    'createdAt', extract(epoch from o.created_at),
    'answeredAt', case when o.answered_at is null then null else to_jsonb(extract(epoch from o.answered_at)) end);
end $$;

create or replace function private.market_listing_json(l public.market_listings, viewer uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare p public.profiles; mine public.market_offers;
begin
  select * into p from public.profiles where id = l.seller_id;
  select * into mine from public.market_offers where listing_id = l.id and buyer_id = viewer order by created_at desc limit 1;
  return jsonb_build_object(
    'id', l.id, 'rev', l.rev, 'sellerID', l.seller_id, 'sellerName', coalesce(p.display_name, 'Player'), 'sellerCode', p.code,
    'avatarColour', p.avatar_colour, 'avatarIcon', p.avatar_icon, 'sellerCountry', p.country_code, 'sellerLevel', p.level,
    'sellerOnline', coalesce(p.last_seen_at > now() - interval '5 minutes', false),
    'sellerLastSeen', case when p.last_seen_at is null then null else to_jsonb(extract(epoch from p.last_seen_at)) end,
    'kind', l.kind, 'title', l.title, 'item', l.item, 'price', l.price, 'currency', l.currency, 'status', l.status,
    'postedAt', extract(epoch from l.created_at), 'mine', l.seller_id = viewer,
    'offerUsed', exists (select 1 from public.market_offers where listing_id = l.id and buyer_id = viewer and kind = 'offer'),
    'myDeal', case when mine.id is null then null else private.market_deal_json(mine, viewer) end);
end $$;

create function private.check_expect(a jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare t text := a #>> '{expect,table}'; cur int;
begin
  if a -> 'expect' is null then return; end if;
  if t is null or t not in ('market_listings', 'market_offers', 'company_listings', 'company_offers', 'startup_offers', 'venture_invites', 'venture_buybacks', 'auctions') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  execute format('select rev from public.%I where id = $1', t) into cur using (a #>> '{expect,id}')::uuid;
  if cur is null then raise exception 'gone' using errcode = 'P0001'; end if;
  if cur <> (a #>> '{expect,rev}')::int then raise exception 'changed_meanwhile' using errcode = 'P0001'; end if;
end $$;

create function private.money_ops() returns text[] language sql immutable as $$
  select array['market_buy', 'market_offer', 'market_answer', 'market_respond', 'make_company_offer', 'answer_company_offer', 'place_live_order', 'sign_supply_contract',
               'buy_startup_offer', 'place_bid', 'buy_now', 'invest_in_startup', 'reply_to_venture_offer', 'reply_to_venture_buyback'] $$;

create function private.dispatch(p_op text, a jsonb, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r jsonb;
begin
  case p_op
    when 'market_buy' then r := public.market_buy((a ->> 'listing')::uuid);
    when 'market_offer' then r := public.market_offer((a ->> 'listing')::uuid, (a ->> 'price')::numeric);
    when 'market_list' then r := public.market_list(a -> 'item', (a ->> 'price')::numeric, a ->> 'currency');
    when 'market_cancel' then perform public.market_cancel((a ->> 'listing')::uuid);
    when 'market_respond' then r := public.market_respond((a ->> 'deal')::uuid, a ->> 'action', (a ->> 'price')::numeric);
    when 'market_answer' then r := public.market_answer((a ->> 'deal')::uuid, (a ->> 'accept')::boolean);
    when 'market_withdraw' then r := public.market_withdraw((a ->> 'deal')::uuid);
    when 'make_company_offer' then r := public.make_company_offer((a ->> 'listing')::uuid, (a ->> 'price')::numeric, (a ->> 'cash')::numeric);
    when 'answer_company_offer' then r := public.answer_company_offer((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
    when 'place_live_order' then r := public.place_live_order((a ->> 'listing')::uuid, (a ->> 'side')::public.exchange_side, (a ->> 'shares')::bigint, (a ->> 'price')::numeric, a ->> 'currency', (a ->> 'cash')::numeric);
    when 'cancel_exchange_order' then perform public.cancel_exchange_order((a ->> 'order')::uuid);
    when 'send_friend_request' then perform public.send_friend_request((a ->> 'target')::uuid);
    when 'accept_friend_request' then perform public.accept_friend_request((a ->> 'from')::uuid);
    when 'send_friend_gift' then r := jsonb_build_object('giftID', public.send_friend_gift((a ->> 'to')::uuid, a ->> 'def', (a ->> 'serial')::int));
    when 'claim_race_gold' then r := public.claim_race_gold((a ->> 'week')::int);
    when 'claim_friend_goal' then r := jsonb_build_object('claimed', public.claim_friend_goal((a ->> 'week')::int));
    when 'cast_ballot' then perform public.cast_ballot((a ->> 'election')::uuid, (a ->> 'candidate')::uuid);
    when 'cast_venture_vote' then perform public.cast_venture_vote((a ->> 'item')::uuid, (a ->> 'choice')::public.venture_choice);
    when 'reply_to_venture_offer' then perform public.reply_to_venture_offer((a ->> 'invite')::uuid, (a ->> 'accept')::boolean, a ->> 'currency');
    when 'reply_to_venture_buyback' then perform public.reply_to_venture_buyback((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
    when 'buy_startup_offer' then r := public.buy_startup_offer((a ->> 'offer')::uuid, a ->> 'currency');
    when 'sign_supply_contract' then r := public.sign_supply_contract(a ->> 'company', a ->> 'line', (a ->> 'listing')::uuid, (a ->> 'units')::int, a ->> 'currency');
    when 'place_bid' then r := public.place_bid((a ->> 'auction')::uuid, (a ->> 'amount')::bigint, (a ->> 'cash')::bigint, p_request);
    when 'buy_now' then r := public.buy_now((a ->> 'auction')::uuid, (a ->> 'cash')::bigint, p_request);
    when 'invest_in_startup' then r := public.invest_in_startup((a ->> 'startup')::uuid, (a ->> 'amount')::numeric, a ->> 'currency', p_request);
    else raise exception 'unknown_action' using errcode = 'P0001';
  end case;
  return case when r is null then '{}'::jsonb when jsonb_typeof(r) = 'object' then r else jsonb_build_object('value', r) end;
end $$;

create function public.run_once(p_request text, p_op text, p_args jsonb default '{}'::jsonb, p_device text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a jsonb := coalesce(p_args, '{}'::jsonb); prev jsonb; out jsonb;
        own boolean := p_op in ('place_bid', 'buy_now', 'invest_in_startup');
begin
  if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_op = any (private.money_ops()) then perform private.require_lease(uid, p_device); end if;
  if not own then
    prev := private.store_request(uid, p_request, 'once:' || left(p_op, 32), 120, 3000);
    if prev is not null then return prev || jsonb_build_object('replayed', true); end if;
  end if;
  perform private.check_expect(a);
  out := private.dispatch(p_op, a, p_request);
  if not own then perform private.store_done(uid, p_request, 'once:' || left(p_op, 32), out); end if;
  return out;
end $$;

create function public.request_status(p_request text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.store_requests;
begin
  select * into r from public.store_requests where user_id = uid and request_id = p_request;
  if not found then
    if exists (select 1 from public.startup_investments where investor_id = uid and ref = p_request) then return jsonb_build_object('done', true, 'kind', 'invest'); end if;
    return jsonb_build_object('done', false);
  end if;
  return jsonb_build_object('done', true, 'kind', r.kind, 'result', r.result);
end $$;
revoke execute on function public.run_once(text, text, jsonb, text), public.request_status(text) from public, anon;
grant execute on function public.run_once(text, text, jsonb, text), public.request_status(text) to authenticated;

$mig0069$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0069', 'write_once');
    raise notice 'applied 0069';
  else
    raise notice 'already applied 0069';
  end if;
end $run0069$;

do $run0070$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0070') then
    execute $mig0070$
create table public.chat_messages (
  id bigint generated always as identity primary key,
  thread text not null check (char_length(thread) between 8 and 90),
  sender_id uuid references public.profiles (id) on delete set null,
  kind text not null check (kind in ('text', 'offer', 'figures', 'payTrack', 'vote', 'system')),
  body text not null default '' check (char_length(body) <= 200),
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) <= 2000),
  request_id text check (request_id is null or char_length(request_id) between 8 and 64),
  created_at timestamptz not null default now()
);
create unique index chat_messages_once on public.chat_messages (sender_id, request_id) where request_id is not null;
create index chat_messages_thread on public.chat_messages (thread, id);
create table public.chat_reads (
  thread text not null, user_id uuid not null references public.profiles (id) on delete cascade,
  delivered_upto bigint not null default 0, read_upto bigint not null default 0, primary key (thread, user_id));
alter table public.chat_messages enable row level security; alter table public.chat_reads enable row level security;
revoke all on public.chat_messages, public.chat_reads from anon, authenticated;

create function private.chat_members(p_thread text) returns uuid[] language plpgsql stable security definer set search_path = '' as $$
declare k text := split_part(p_thread, ':', 1); r uuid[];
begin
  if k = 'friend' and p_thread ~ '^friend:[0-9a-f-]{36}:[0-9a-f-]{36}$' then
    r := array[split_part(p_thread, ':', 2)::uuid, split_part(p_thread, ':', 3)::uuid];
    if r[1] >= r[2] or not private.are_friends(r[1], r[2]) or private.is_blocked_between(r[1], r[2]) then return '{}'; end if;
    return r;
  elsif k = 'deal' and p_thread ~ '^deal:[0-9a-f-]{36}$' then
    select array[o.buyer_id, o.seller_id] into r from public.market_offers o where o.id = split_part(p_thread, ':', 2)::uuid;
    return coalesce(r, '{}');
  elsif k = 'venture' and p_thread ~ '^venture:[0-9a-f-]{36}$' then
    select coalesce(array_agg(member_id), '{}') into r from public.venture_partners where venture_id = split_part(p_thread, ':', 2)::uuid;
    return r;
  end if;
  return '{}';
end $$;

create function private.message_problem(t text) returns text language plpgsql immutable as $$
declare flat text := regexp_replace(translate(lower(t), '0134578@$', 'oieatsass'), '[^a-z0-9]', '', 'g'); w text;
begin
  if t ~ '[[:cntrl:]]' then return 'bad'; end if;
  foreach w in array array['fuck', 'shit', 'cunt', 'nazi', 'bitch', 'whore', 'rape', 'nigg', 'fagg'] loop
    if position(w in flat) > 0 then return 'bad'; end if;
  end loop;
  return null;
end $$;

create function public.send_chat(p_thread text, p_kind text, p_body text, p_data jsonb, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); m public.chat_messages; b text := btrim(coalesce(p_body, '')); mem uuid[]; u uuid;
begin
  if p_request is null or char_length(p_request) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into m from public.chat_messages where sender_id = uid and request_id = p_request;
  if found then return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at), 'replayed', true); end if;
  mem := private.chat_members(p_thread);
  if not (uid = any (mem)) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  if p_kind not in ('text', 'offer', 'figures', 'payTrack', 'vote') then raise exception 'invalid_request' using errcode = 'P0001'; end if;

  if p_kind = 'text' and split_part(p_thread, ':', 1) <> 'friend' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'text' and (char_length(b) not between 1 and 200 or private.message_problem(b) is not null) then raise exception 'message_rejected' using errcode = 'P0001'; end if;
  if (select count(*) from public.chat_messages where sender_id = uid and created_at > now() - interval '1 minute') >= 20 then raise exception 'rate_limited' using errcode = 'P0001'; end if;
  insert into public.chat_messages (thread, sender_id, kind, body, data, request_id) values (p_thread, uid, p_kind, b, coalesce(p_data, '{}'::jsonb), p_request) returning * into m;
  foreach u in array mem loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat', p_thread); end if;
  end loop;
  return jsonb_build_object('id', m.id, 'at', extract(epoch from m.created_at));
end $$;

create function public.chat_since(p_thread text, p_after bigint default 0, p_limit int default 60) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); rows jsonb; top bigint; other record;
begin
  if not (uid = any (private.chat_members(p_thread))) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'sender', c.sender_id, 'kind', c.kind, 'body', c.body, 'data', c.data, 'at', extract(epoch from c.created_at)) order by c.id), '[]'::jsonb),
         coalesce(max(c.id), 0) into rows, top
    from (select * from public.chat_messages where thread = p_thread and id > coalesce(p_after, 0) order by id limit least(greatest(coalesce(p_limit, 60), 1), 100)) c;

  insert into public.chat_reads (thread, user_id, delivered_upto) values (p_thread, uid, top)
    on conflict (thread, user_id) do update set delivered_upto = greatest(public.chat_reads.delivered_upto, excluded.delivered_upto);
  return jsonb_build_object('messages', rows,
    'theirs', coalesce((select jsonb_object_agg(r.user_id::text, jsonb_build_object('delivered', r.delivered_upto, 'read', r.read_upto)) from public.chat_reads r where r.thread = p_thread and r.user_id <> uid), '{}'::jsonb));
end $$;

create function public.chat_read(p_thread text, p_upto bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); u uuid;
begin
  if not (uid = any (private.chat_members(p_thread))) then raise exception 'not_your_thread' using errcode = 'P0001'; end if;
  insert into public.chat_reads (thread, user_id, delivered_upto, read_upto) values (p_thread, uid, p_upto, p_upto)
    on conflict (thread, user_id) do update set read_upto = greatest(public.chat_reads.read_upto, p_upto), delivered_upto = greatest(public.chat_reads.delivered_upto, p_upto);
  foreach u in array private.chat_members(p_thread) loop
    if u <> uid then perform private.pulse('u:' || u::text, 'chat-read', p_thread); end if;
  end loop;
end $$;

create function public.chat_unread() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('thread', t.thread, 'count', t.n, 'last', t.last)), '[]'::jsonb) from (
    select c.thread, count(*) as n, max(c.id) as last from public.chat_messages c
     left join public.chat_reads r on r.thread = c.thread and r.user_id = private.require_player()
     where c.sender_id is distinct from private.require_player() and c.id > coalesce(r.read_upto, 0)
       and private.require_player() = any (private.chat_members(c.thread)) group by c.thread order by max(c.id) desc limit 50) t
$$;

create function public.friends_presence() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object('now', extract(epoch from now()),
    'friends', coalesce((select jsonb_agg(jsonb_build_object('playerID', p.id, 'lastSeen', extract(epoch from p.last_seen_at),
               'online', coalesce(p.last_seen_at > now() - interval '150 seconds', false)))
          from public.profiles p where p.deleted_at is null and private.are_friends(uid, p.id) and p.privacy <> 'private'
           and not private.is_blocked_between(uid, p.id)), '[]'::jsonb));
end $$;

create function private.may_talk(topic text) returns boolean language sql stable security definer set search_path = '' as $$
  select case when topic ~ '^thread:(friend|deal|venture):[0-9a-f:-]+$' then auth.uid() = any (private.chat_members(substr(topic, 8))) else false end $$;
do $$ begin
  if to_regclass('realtime.messages') is not null then
    execute 'drop policy if exists chat_listen on realtime.messages';
    execute 'create policy chat_listen on realtime.messages for select to authenticated using (realtime.messages.extension = ''broadcast'' and private.may_talk((select realtime.topic())))';
    execute 'drop policy if exists chat_speak on realtime.messages';
    execute 'create policy chat_speak on realtime.messages for insert to authenticated with check (realtime.messages.extension = ''broadcast'' and private.may_talk((select realtime.topic())))';
  end if;
end $$;

revoke execute on function public.send_chat(text, text, text, jsonb, text), public.chat_since(text, bigint, int), public.chat_read(text, bigint), public.chat_unread(), public.friends_presence() from public, anon;
grant execute on function public.send_chat(text, text, text, jsonb, text), public.chat_since(text, bigint, int), public.chat_read(text, bigint), public.chat_unread(), public.friends_presence() to authenticated;

$mig0070$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0070', 'chat_presence');
    raise notice 'applied 0070';
  else
    raise notice 'already applied 0070';
  end if;
end $run0070$;

do $run0071$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0071') then
    execute $mig0071$
alter table public.company_listings add column if not exists share numeric(5, 4) not null default 1;
alter table public.company_listings drop constraint if exists company_listings_share_check;
alter table public.company_listings add constraint company_listings_share_check check (share > 0 and share <= 1);

drop function if exists public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb);
create or replace function public.publish_company_listing(p_company_key text, p_name text, p_trade text, p_country text, p_currency text, p_value numeric,
    p_ask numeric, p_days int, p_snapshot jsonb, p_share numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); old public.company_listings;
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_name is null or char_length(btrim(p_name)) not between 1 and 60
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$' or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_value is null or p_value <= 0 or p_value > 1000000000 or p_ask is null or p_ask <= 0 or p_ask > 1250000000 or p_days is null or p_days not between 1 and 30
     or p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or char_length(p_snapshot::text) > 4000 or p_share is null or p_share <= 0 or p_share > 1 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  if p_ask < p_value * private.rule_num('band.startup_low') - 0.005 or p_ask > p_value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select * into old from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if found then
    if old.status = 'sold' and old.share >= 1 then return; end if;
    if old.status = 'open' and now() - old.value_reported_at < interval '1 day' and old.value <> round(p_value, 2)
       and (p_value > old.value * 1.25 or p_value < old.value * 0.75) then
      raise exception 'value_jump' using errcode = 'P0001';
    end if;
  elsif (select count(*) from public.company_listings where owner_id = uid and status = 'open') >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  insert into public.company_listings (owner_id, company_key, company_name, trade, country, currency, value, ask, snapshot, expires_at, share)
    values (uid, p_company_key, btrim(p_name), p_trade, coalesce(p_country, ''), p_currency, round(p_value, 2), round(p_ask, 2), p_snapshot,
            now() + make_interval(days => p_days), round(p_share, 4))
  on conflict (owner_id, company_key) do update set company_name = excluded.company_name, trade = excluded.trade, country = excluded.country, currency = excluded.currency,
    value = excluded.value, value_reported_at = case when public.company_listings.value = excluded.value and public.company_listings.status = 'open'
                                                      then public.company_listings.value_reported_at else now() end,
    ask = excluded.ask, snapshot = excluded.snapshot, status = 'open', expires_at = excluded.expires_at, share = excluded.share, sold_at = null, sold_seen_at = null,
    updated_at = now()
    where public.company_listings.status <> 'sold' or public.company_listings.share < 1;
end $$;

create or replace function public.company_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.company_expire();
  return jsonb_build_object(
    'myLinkKey', coalesce((select link_key from public.profiles where id = uid), ''),
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'linkKey', coalesce(p.link_key, ''),
        'isFriend', private.are_friends(uid, l.owner_id), 'currency', l.currency, 'value', l.value, 'ask', l.ask, 'share', l.share,
        'daysLeft', greatest(0, ceil(extract(epoch from l.expires_at - now()) / 86400.0)), 'snapshot', l.snapshot) order by l.ask, l.id)
      from public.company_listings l join public.profiles p on p.id = l.owner_id
     where l.status = 'open' and l.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, l.owner_id)), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object(
        'id', o.id, 'companyKey', l.company_key, 'name', p.display_name, 'profileCode', p.code, 'price', o.price, 'currency', l.currency) order by o.created_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id join public.profiles p on p.id = o.buyer_id
     where l.owner_id = uid and o.status = 'pending' and o.delivered_at is null), '[]'::jsonb),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', l.company_name, 'price', o.price, 'currency', l.currency) order by o.answered_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id
     where o.buyer_id = uid and o.status in ('declined', 'expired') and o.seen_at is null), '[]'::jsonb),
    'sold', coalesce((select jsonb_agg(l.company_key) from public.company_listings l
                       where l.owner_id = uid and l.status = 'sold' and l.share >= 1 and l.sold_seen_at is null), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(l.company_key) from public.company_listings l where l.owner_id = uid and l.status = 'open'), '[]'::jsonb),
    'offered', coalesce((select jsonb_agg(o.listing_id) from public.company_offers o where o.buyer_id = uid and o.status = 'pending'), '[]'::jsonb));
end $$;

create or replace function private.real_players() returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.profiles where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days';
$$;

create or replace function private.bot_offer_rate(base numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select base / (1 + private.real_players() / 30.0);
$$;

create or replace function private.bot_company_offers(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; b public.bots; price numeric; made int := 0; salt text; rate numeric := private.bot_offer_rate(0.06);
begin
  perform private.company_expire();
  for l in select cl.* from public.company_listings cl join public.profiles o on o.id = cl.owner_id
            where cl.status = 'open' and o.deleted_at is null and not o.is_bot and cl.updated_at < now() - interval '2 hours' loop
    salt := l.id::text || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 10000 then continue; end if;
    if exists (select 1 from public.company_offers co join public.profiles bp on bp.id = co.buyer_id where co.listing_id = l.id and co.status = 'pending' and bp.is_bot) then continue; end if;
    if (select count(*) from public.company_offers where listing_id = l.id and status = 'pending') >= 6 then continue; end if;
    select bt.* into b from public.bots bt
     where bt.active and not bt.supplier and private.bot_awake(bt.user_id) and bt.user_id <> l.owner_id
       and not private.is_blocked_between(bt.user_id, l.owner_id)
       and (select count(*) from public.company_offers where buyer_id = bt.user_id and status = 'pending') < 10
     order by hashtext(salt || bt.user_id::text) limit 1;
    if not found then continue; end if;
    price := round(l.value * (0.86 + (abs(hashtext(salt || 'price')) % 1000) / 1000.0 * 0.22), 2);
    if price < l.value * private.rule_num('band.startup_low') + 0.01 or price > l.value * private.rule_num('band.startup_high') - 0.01 then continue; end if;
    insert into public.company_offers (listing_id, buyer_id, price, buyer_cash, cash_at)
      values (l.id, b.user_id, price, round(price * 1.2, 2), now())
      on conflict do nothing;
    made := made + 1;
  end loop;
  update public.company_offers o set buyer_cash = round(o.price * 1.2, 2), cash_at = now()
   where o.status = 'pending' and exists (select 1 from public.profiles p where p.id = o.buyer_id and p.is_bot);
  return made;
end $$;

create or replace function private.bot_trade(hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.bot_company_offers(hour_key);
end $$;

revoke execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb, numeric), public.company_market() from public, anon;
grant execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb, numeric), public.company_market() to authenticated;

$mig0071$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0071', 'company_offers_from_bots');
    raise notice 'applied 0071';
  else
    raise notice 'already applied 0071';
  end if;
end $run0071$;

do $run0072$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0072') then
    execute $mig0072$
create table if not exists public.bot_trades (
  trade_id text primary key,
  words text[] not null,
  needs text[] not null
);
alter table public.bot_trades enable row level security;
revoke all on public.bot_trades from anon, authenticated;
insert into public.bot_trades (trade_id, words, needs) values
  ('bakery', array['Bakery','Bakehouse','Bakers'], array['produce','machines']),
  ('brewery', array['Brewing','Brewery','Ales'], array['produce','machines']),
  ('farm', array['Farm','Growers','Produce'], array['machines','clean']),
  ('furniture', array['Furniture','Woodworks','Interiors'], array['produce','machines']),
  ('hardware', array['Hardware','Tools','Trade Centre'], array['wares','upkeep']),
  ('cleaning', array['Cleaning','Clean Team','Facility Care'], array['care','carserv']),
  ('carrepair', array['Garage','Motors','Auto'], array['parts','machines']),
  ('electrician', array['Electrical','Electric','Wiring'], array['build','machines']),
  ('plumber', array['Plumbing','Heating','Pipes'], array['build','machines']),
  ('salmon', array['Salmon','Aqua','Seafood'], array['fuel','machines']),
  ('factory', array['Industries','Works','Manufacturing'], array['parts','machines']),
  ('handy', array['Property Care','Fix-It','Home Services'], array['build','carserv']),
  ('carclean', array['Car Care','Valeting','Shine'], array['care','carserv'])
  on conflict (trade_id) do nothing;

create table if not exists public.bot_companies (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  trade_id text not null references public.bot_trades (trade_id),
  trade text not null,
  name text not null check (char_length(name) between 1 and 40),
  city text not null,
  country text not null check (country ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  staff int not null default 2 check (staff between 1 and 100000),
  price_level smallint not null default 0 check (price_level between -1 and 1),
  status text not null default 'open' check (status in ('open', 'closing', 'closed')),
  opened_at timestamptz not null default now(),
  closing_at timestamptz,
  closed_at timestamptz,
  last_tick timestamptz,
  revenue numeric(18, 2) not null default 0,
  costs numeric(18, 2) not null default 0,
  cash numeric(18, 2) not null default 0,
  unique (owner_id, company_key)
);
create index if not exists bot_companies_market on public.bot_companies (lower(trade), lower(city), country) where status = 'open';
create index if not exists bot_companies_owner on public.bot_companies (owner_id, status);
alter table public.bot_companies enable row level security;
revoke all on public.bot_companies from anon, authenticated;

create table if not exists public.bot_ledger (
  id bigint generated always as identity primary key,
  entry uuid not null,
  company_id uuid not null references public.bot_companies (id) on delete cascade,
  posted_at timestamptz not null default now(),
  account text not null check (account in ('cash', 'revenue', 'costs', 'equity')),
  amount numeric(18, 2) not null check (amount <> 0)
);
create index if not exists bot_ledger_company on public.bot_ledger (company_id, posted_at desc);
alter table public.bot_ledger enable row level security;
revoke all on public.bot_ledger from anon, authenticated;

delete from public.companies_public c using public.bots b where c.owner_id = b.user_id and c.company_key ~ '^bot-[0-9]+-[ab]$';

create or replace function private.bot_act(uid uuid) returns void language sql security definer set search_path = '' as $$
  select set_config('request.jwt.claim.sub', coalesce(uid::text, ''), true),
         set_config('request.jwt.claims', case when uid is null then '' else jsonb_build_object('sub', uid, 'role', 'authenticated')::text end, true);
$$;

create or replace function private.bot_cities(cc text) returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce((select sp.cities from private.supply_places() sp where sp.country = cc),
                  case cc when 'IN' then array['Mumbai','Pune','Delhi','Chennai','Bengaluru'] when 'ZA' then array['Cape Town','Durban','Johannesburg','Pretoria'] end);
$$;

create or replace function private.bot_market_room(tr text, town text, cc text) returns int language sql stable security definer set search_path = '' as $$
  select greatest(0, 4
    - 2 * (select count(distinct c.owner_id)::int from public.companies_public c join public.profiles p on p.id = c.owner_id
            where not p.is_bot and p.deleted_at is null and p.last_seen_at > now() - interval '14 days'
              and lower(c.trade) = lower(tr) and lower(c.city) = lower(town) and c.country = cc)
    - (select count(distinct c.owner_id)::int from public.companies_public c join public.profiles p on p.id = c.owner_id
        where not p.is_bot and p.deleted_at is null and p.last_seen_at > now() - interval '14 days'
          and lower(c.city) = lower(town) and c.country = cc) / 4);
$$;

create or replace function private.bot_market_bots(tr text, town text, cc text) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.bot_companies c where c.status = 'open' and lower(c.trade) = lower(tr) and lower(c.city) = lower(town) and c.country = cc;
$$;

create or replace function private.bot_post(cid uuid, dr text, cr text, amt numeric) returns void language plpgsql security definer set search_path = '' as $$
declare e uuid := gen_random_uuid(); a numeric := round(amt, 2);
begin
  if a is null or a <= 0 then return; end if;
  insert into public.bot_ledger (entry, company_id, account, amount) values (e, cid, dr, a), (e, cid, cr, -a);
  update public.bot_companies set
    cash = cash + case when dr = 'cash' then a when cr = 'cash' then -a else 0 end,
    revenue = revenue + case when cr = 'revenue' then a else 0 end,
    costs = costs + case when dr = 'costs' then a else 0 end
   where id = cid;
end $$;

create or replace function private.bot_company_open(uid uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare p public.profiles; b public.bots; t record; cities text[]; town text; k int := 0; n int; trades_n int; cur text; sc numeric; key text; nm text;
        surname text; n_staff int; cid uuid; tname text; wk int;
begin
  select * into p from public.profiles where id = uid;
  select * into b from public.bots where user_id = uid;
  cities := private.bot_cities(p.country_code);
  if cities is null then return false; end if;
  cur := private.market_currency(p.country_code);
  sc := private.currency_scale(cur);
  select count(*) into trades_n from public.bot_trades;
  select count(*) into n from public.bot_companies where owner_id = uid;
  surname := coalesce(nullif(split_part(p.display_name, ' ', 2), ''), p.display_name);
  wk := floor(extract(epoch from now() - p.created_at) / 604800)::int;
  while k < 16 loop
    select x.trade_id, x.words into t from (select bt.trade_id, bt.words, row_number() over (order by bt.trade_id) rn from public.bot_trades bt) x
     where x.rn = 1 + abs(hashtext(uid::text || ':t:' || n || ':' || k)) % trades_n;
    town := cities[1 + abs(hashtext(uid::text || ':c:' || n || ':' || k)) % cardinality(cities)];
    tname := left(private.supply_trade_name(t.trade_id), 40);
    if private.bot_market_bots(tname, town, p.country_code) < private.bot_market_room(tname, town, p.country_code)
       and not exists (select 1 from public.bot_companies c where c.owner_id = uid and c.status <> 'closed' and c.trade_id = t.trade_id and lower(c.city) = lower(town)) then
      key := 'bot-' || b.slot || '-' || n;
      nm := left(surname || ' ' || t.words[1 + abs(hashtext(key)) % cardinality(t.words)], 40);
      n_staff := 2 + abs(hashtext(key || 's')) % 6;
      insert into public.bot_companies (owner_id, company_key, trade_id, trade, name, city, country, currency, staff, price_level, opened_at)
        values (uid, key, t.trade_id, tname, nm, town, p.country_code, cur, n_staff, (abs(hashtext(key)) % 3 - 1)::smallint,
                now() - make_interval(days => least(wk * 7, abs(hashtext(key || 'd')) % 120)))
        returning id into cid;
      perform private.bot_post(cid, 'cash', 'equity', n_staff * 40000 * sc);
      insert into public.companies_public (owner_id, company_key, name, trade, city, country, health, price_level, staff)
        values (uid, key, nm, tname, town, p.country_code, 'new', (abs(hashtext(key)) % 3 - 1)::smallint, n_staff)
        on conflict (owner_id, company_key) do nothing;
      return true;
    end if;
    k := k + 1;
  end loop;
  return false;
end $$;

create or replace function private.bot_company_tick(c public.bot_companies, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare wk int; closing boolean := c.status = 'closing'; base int; n_staff int; sc numeric := private.currency_scale(c.currency); rev numeric; cost numeric;
        ratio numeric; margin numeric; fresh public.bot_companies; h public.company_health;
begin
  if c.last_tick is not null and c.last_tick > now() - interval '50 minutes' then return; end if;
  wk := floor(extract(epoch from now() - c.opened_at) / 604800)::int;
  base := 2 + abs(hashtext(c.company_key || 's')) % 6;
  n_staff := case when closing then greatest(1, least(60, base + wk / 5) - floor(extract(epoch from now() - c.closing_at) / 172800)::int)
                  else least(60, base + wk / 5) end;
  rev := n_staff * 6000 * sc / 168 * (0.85 + (abs(hashtext(c.id::text || hour_key::text)) % 30) / 100.0) * case when closing then 0.5 else 1 end;
  ratio := 0.8 + (abs(hashtext(c.company_key || 'r')) % 16) / 100.0 + ((abs(hashtext(c.id::text || hour_key::text || 'w')) % 5) - 2) / 100.0;
  cost := rev * ratio * case when closing then 1.1 else 1 end;
  perform private.bot_post(c.id, 'cash', 'revenue', rev);
  perform private.bot_post(c.id, 'costs', 'cash', cost);
  select * into fresh from public.bot_companies where id = c.id;
  margin := (fresh.revenue - fresh.costs) / nullif(fresh.revenue, 0);
  h := case when wk < 8 then 'new' when fresh.cash < 0 then 'struggling' when margin >= 0.15 then 'thriving' when margin >= 0.1 then 'growing' else 'steady' end;
  update public.bot_companies set staff = n_staff, last_tick = now() where id = c.id;
  update public.companies_public set health = h, staff = n_staff, price_level = c.price_level, updated_at = now()
   where owner_id = c.owner_id and company_key = c.company_key;
end $$;

create or replace function private.bot_sync_supply(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare offers jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'companyKey', c.company_key, 'companyName', c.name, 'tradeID', c.trade_id, 'lineID', l.line_id, 'currency', c.currency, 'city', c.city,
      'capacity', least(private.supply_player_capacity(), greatest(5, c.staff * 4)), 'priceTier', 1, 'qualityTier', 1,
      'unitValue', round(private.supply_market_price(c.currency) * (0.9 + (abs(hashtext(c.company_key || l.line_id)) % 20) / 100.0), 2))), '[]'::jsonb)
    into offers
    from public.bot_companies c join public.supply_trade_lines l on l.trade_id = c.trade_id
   where c.owner_id = uid and c.status = 'open' and exists (select 1 from private.supply_places() sp where sp.currency = c.currency);
  perform private.bot_act(uid);
  perform public.sync_supply_offers(offers);
end $$;

create or replace function private.bot_company_close(c public.bot_companies) returns void language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; left_cash numeric;
begin
  for l in select * from public.supply_listings s where s.owner_id = c.owner_id and s.company_key = c.company_key and not s.stopped for update loop
    update public.supply_listings set stopped = true where id = l.id;
    perform private.supply_end_contracts(l.id, null, 'stopped');
  end loop;
  update public.supply_contracts set ended_at = now(), end_reason = 'stopped', acknowledged = true
   where buyer_id = c.owner_id and buyer_company_key = c.company_key and ended_at is null;
  begin
    perform private.bot_act(c.owner_id);
    perform public.withdraw_franchise_listing(c.company_key);
  exception when others then
    raise warning 'bot franchise withdraw failed: %', sqlerrm;
  end;
  select cash into left_cash from public.bot_companies where id = c.id;
  perform private.bot_post(c.id, 'equity', 'cash', left_cash);
  update public.bot_companies set status = 'closed', closed_at = now() where id = c.id;
  delete from public.companies_public where owner_id = c.owner_id and company_key = c.company_key;
end $$;

create or replace function private.bot_retire() returns int language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; seen text[] := '{}'; mkt text; n int := 0; live boolean;
begin
  for c in select * from public.bot_companies where status = 'open' order by opened_at desc loop
    mkt := lower(c.trade) || '|' || lower(c.city) || '|' || c.country;
    live := coalesce((select b.active from public.bots b where b.user_id = c.owner_id), false);
    if mkt = any (seen) and live then continue; end if;
    if not live or private.bot_market_bots(c.trade, c.city, c.country) > private.bot_market_room(c.trade, c.city, c.country) then
      update public.bot_companies set status = 'closing', closing_at = now() where id = c.id;
      begin
        perform private.bot_sync_supply(c.owner_id);
      exception when others then
        raise warning 'bot supply sync failed: %', sqlerrm;
      end;
      seen := seen || mkt;
      n := n + 1;
    end if;
  end loop;
  for c in select * from public.bot_companies where status = 'closing' and closing_at < now() - interval '21 days' loop
    perform private.bot_company_close(c);
  end loop;
  return n;
end $$;

create or replace function private.bot_net(uid uuid) returns numeric[] language sql stable security definer set search_path = '' as $$
  select array[
    coalesce(sum((c.cash + greatest(0, c.revenue - c.costs)) * private.market_fx(c.currency)), 0),
    coalesce(sum((c.revenue - c.costs) * private.market_fx(c.currency)), 0)]
    from public.bot_companies c where c.owner_id = uid and c.status <> 'closed';
$$;

create or replace function private.bot_create(slot int) returns void language plpgsql security definer set search_path = '' as $$
declare
  nordic_f text[] := array['Ingrid','Magnus','Sofie','Henrik','Kari','Mikkel','Freja','Eino','Aino','Astrid','Erik','Silje','Isak','Maja','Jakob','Nora'];
  nordic_l text[] := array['Solheim','Berg','Lund','Dahl','Nordby','Holm','Jensen','Virtanen','Korhonen','Haugen','Eriksen','Strand','Bakke','Moen','Hagen','Lindqvist'];
  brit_f text[] := array['Oliver','Priya','Callum','Eleanor','Harriet','Marcus','Tyler','Chloe','Aoife','Noah','Thandi','Daniel','Grace','Owen','Imogen','Rhys'];
  brit_l text[] := array['Whitfield','Shah','Reid','Hughes','Cole','Carter','Bell','Nguyen','Tremblay','Brennan','Dlamini','Mitchell','Fraser','Hale','Pearce','Doyle'];
  fr_f text[] := array['Camille','Julien','Manon','Hugo','Louise','Theo','Lea','Mathis','Chloe','Lucas','Jade','Nathan','Ines','Remi','Alix','Sacha'];
  fr_l text[] := array['Laurent','Moreau','Girard','Bernard','Petit','Roux','Fournier','Lambert','Mercier','Blanc','Garnier','Chevalier','Faure','Lemaire','Perrin','Colin'];
  de_f text[] := array['Lukas','Anna','Jonas','Sanne','Daan','Emma','Felix','Lena','Paul','Sophie','Max','Hanna','Jens','Lotte','Bas','Femke'];
  de_l text[] := array['Schneider','Fischer','Weber','de Vries','Bakker','Wagner','Becker','Hoffmann','Visser','Smit','Meijer','Koch','Richter','Bos','Klein','Wolf'];
  med_f text[] := array['Lucia','Marco','Matteo','Elena','Pablo','Carmen','Beatriz','Diego','Sofia','Luca','Marta','Andres','Giulia','Rafael','Paula','Enzo'];
  med_l text[] := array['Ferrari','Conti','Navarro','Ortega','Santos','Almeida','Rossi','Moretti','Castro','Vega','Serra','Costa','Ricci','Prieto','Lopes','Bianchi'];
  jp_f text[] := array['Haruto','Yuki','Aiko','Kenji','Hana','Ayaka','Ren','Sakura','Daichi','Mio','Takumi','Nanami','Sota','Riko','Yuto','Emi'];
  jp_l text[] := array['Sato','Tanaka','Suzuki','Watanabe','Kobayashi','Yamada','Ito','Nakamura','Kato','Yoshida','Matsuda','Hayashi','Mori','Saito','Ogawa','Fujita'];
  in_f text[] := array['Arjun','Mehul','Ravi','Sana','Anika','Rohan','Priya','Vikram','Neha','Kabir','Ishaan','Divya','Aditya','Meera','Rahul','Tara'];
  in_l text[] := array['Mehta','Kapoor','Iyer','Nair','Rao','Menon','Sharma','Gupta','Reddy','Joshi','Bose','Patel','Chopra','Desai','Banerjee','Malhotra'];
  pl_f text[] := array['Kasia','Tomasz','Piotr','Agnieszka','Marek','Ola','Jakub','Zofia','Pawel','Magda','Lukasz','Ewa','Michal','Natalia','Bartek','Julia'];
  pl_l text[] := array['Nowak','Wisniewski','Kowalczyk','Zielinski','Kaminski','Lewandowski','Wojcik','Szymanski','Dabrowski','Kozlowski','Jankowski','Mazur','Krawczyk','Piotrowski','Grabowski','Pawlak'];
  region int := slot % 8; fnames text[]; lnames text[]; fname text; lname text; nm text; cc text; uid uuid := gen_random_uuid(); k int := 0;
  nw numeric := round(15000 * power(1.19, slot)); days int := 20 + (slot * 37) % 160;
begin
  fnames := case region when 0 then nordic_f when 1 then brit_f when 2 then fr_f when 3 then de_f when 4 then med_f when 5 then jp_f when 6 then in_f else pl_f end;
  lnames := case region when 0 then nordic_l when 1 then brit_l when 2 then fr_l when 3 then de_l when 4 then med_l when 5 then jp_l when 6 then in_l else pl_l end;
  cc := case region when 0 then (array['NO','SE','DK','FI'])[1 + slot % 4] when 1 then (array['UK','IE','US','CA','AU','ZA'])[1 + slot % 6]
             when 2 then 'FR' when 3 then (array['DE','NL'])[1 + slot % 2] when 4 then (array['ES','IT','BR'])[1 + slot % 3] when 5 then 'JP' when 6 then 'IN' else 'PL' end;
  loop
    fname := fnames[1 + abs(hashtext('f' || slot || ':' || k)) % cardinality(fnames)];
    lname := lnames[1 + abs(hashtext('l' || slot || ':' || k)) % cardinality(lnames)];
    nm := private.bot_handle(fname, lname, 'b' || slot || ':' || k);
    exit when private.bot_name_free(nm);
    k := k + 1;
    exit when k > 40;
  end loop;
  insert into auth.users (id, aud, role, banned_until, created_at, updated_at)
    values (uid, 'authenticated', 'authenticated', 'infinity', now(), now());
  insert into public.profiles (id, display_name, avatar_colour, country_code, level, privacy, game_week, trades_completed, created_at,
                               adult_confirmed, is_bot, last_seen_at)
    values (uid, nm, slot % 8, cc, 1 + days * 3 / 14, 'public', days * 3, days * 2 + slot, now() - make_interval(days => days), true, true, now());
  insert into public.bots (user_id, slot) values (uid, slot);
  perform private.bot_dress(uid, nm);
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week)
    values (uid, nw, round(nw * 0.02), days * 3);
end $$;
create or replace function private.bot_actions(p public.profiles, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; h int := abs(hashtext(p.id::text || ':a:' || hour_key)); ln text; lid uuid; fl uuid; club text; ref record; cash_nok numeric; amt bigint;
        au public.auctions; cap numeric; applicant record; sc numeric; fee numeric;
begin
  if h % 6 = 0 then
    begin
      perform private.bot_sync_supply(p.id);
    exception when others then
      raise warning 'bot supply offers failed: %', sqlerrm;
    end;
  end if;

  if h % 3 = 1 then
    for c in select * from public.bot_companies where owner_id = p.id and status = 'open' loop
      for ln in select unnest(t.needs) from public.bot_trades t where t.trade_id = c.trade_id loop
        if exists (select 1 from public.supply_contracts k where k.buyer_id = p.id and k.buyer_company_key = c.company_key and k.line_id = ln and k.ended_at is null) then continue; end if;
        select l.id into lid from public.supply_listings l join public.profiles o on o.id = l.owner_id
         where l.line_id = ln and l.currency = c.currency and not l.stopped and not l.paused and l.owner_id <> p.id and o.deleted_at is null
         order by o.is_bot, hashtext(l.id::text || p.id::text) limit 1;
        if lid is null then continue; end if;
        begin
          perform private.bot_act(p.id);
          perform public.sign_supply_contract(c.company_key, ln, lid, greatest(1, c.staff * 2), c.currency);
        exception when others then
          raise warning 'bot contract failed: %', sqlerrm;
        end;
        exit;
      end loop;
    end loop;
  end if;

  if h % 24 = 2 then
    for c in select * from public.bot_companies where owner_id = p.id and status = 'open' and staff >= 10 and opened_at < now() - interval '140 days' loop
      sc := private.currency_scale(c.currency);
      begin
        perform private.bot_act(p.id);
        perform public.publish_franchise_listing(c.company_key, c.name, c.trade, c.country, round(30000 * sc * (1 + c.staff / 10.0), 2), 0.06, 0.02, 1, 5, 5,
          least(95, 40 + floor(extract(epoch from now() - c.opened_at) / 1209600))::numeric, 60, true);
      exception when others then
        raise warning 'bot franchise listing failed: %', sqlerrm;
      end;
    end loop;
  end if;

  for applicant in select a.id, l.company_key, l.base_fee, a.capital, a.skill, pr.code
                     from public.franchise_applications a join public.franchise_listings l on l.id = a.listing_id join public.profiles pr on pr.id = a.applicant_id
                    where l.owner_id = p.id and a.status = 'pending' and a.created_at < now() - interval '6 hours' loop
    begin
      perform private.bot_act(p.id);
      perform public.answer_franchise_applicant(applicant.company_key, applicant.code, applicant.capital >= applicant.base_fee * 1.2 and applicant.skill >= 45);
    exception when others then
      raise warning 'bot franchise answer failed: %', sqlerrm;
    end;
  end loop;

  if h % 50 = 3 then
    select * into c from public.bot_companies bc where bc.owner_id = p.id and bc.status = 'open' and bc.cash > 0 order by hashtext(bc.id::text || hour_key::text) limit 1;
    if found then
      select l.id into fl from public.franchise_listings l
       where l.active and l.open and l.owner_id <> p.id and lower(l.trade) = lower(c.trade) and (l.country = '' or l.country = c.country) and l.base_fee * 1.2 <= c.cash
       order by hashtext(l.id::text || p.id::text) limit 1;
      if fl is not null then
        begin
          perform private.bot_act(p.id);
          perform public.apply_to_franchise(fl, c.city, c.cash, 50 + abs(hashtext(p.id::text)) % 30, 2 + p.game_week / 52, 24 + abs(hashtext(p.id::text || 'age')) % 30);
        exception when others then
          raise warning 'bot franchise application failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;

  if h % 50 = 4 then
    select * into c from public.bot_companies bc where bc.owner_id = p.id and bc.status = 'open' order by hashtext(bc.id::text || hour_key::text) limit 1;
    if found then
      select k.id into club from public.association_clubs k
       where (k.owner_id is null or k.owner_id <> p.id) and k.min_level <= p.level and (k.region is null or k.region = c.country)
         and (k.trade_name is null or private.assoc_slug(k.trade_name) = private.assoc_slug(c.trade))
       order by hashtext(k.id || p.id::text) limit 1;
      if club is not null then
        begin
          perform private.bot_act(p.id);
          perform public.apply_to_group(club, c.company_key, c.name, c.trade, c.country, '');
        exception when others then
          raise warning 'bot group application failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;

  if h % 25 = 5 then
    select * into c from public.bot_companies bc where bc.owner_id = p.id and bc.status = 'open' limit 1;
    if found then
      select m.kind, m.ref into ref from public.market_refs m where m.kind in ('equipment', 'car') and not m.lux and char_length(m.ref) > 3
       order by hashtext(m.kind || m.ref || p.id::text || hour_key::text) limit 1;
      if ref.ref is not null then
        cap := private.market_ref_cap(ref.kind, ref.ref, c.currency);
        begin
          perform private.bot_act(p.id);
          perform public.market_list(jsonb_build_object('id', 'bot-' || p.id || '-' || hour_key, 'kind', ref.kind, 'ref', ref.ref,
                                       'title', 'Used ' || initcap(replace(ref.ref, '_', ' ')), 'cond', 0.5 + (h % 40) / 100.0, 'age', 1 + h % 8),
                                     round(cap * (0.3 + (h % 30) / 100.0), 2), c.currency);
        exception when others then
          raise warning 'bot market listing failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;

  if h % 16 = 6 and p.level >= 8 then
    select coalesce(sum(c.cash * private.market_fx(c.currency)), 0) into cash_nok from public.bot_companies c where c.owner_id = p.id and c.status = 'open';
    select x.* into au from public.auctions x join public.profiles s on s.id = x.seller_id
     where x.status = 'live' and x.cabinet and x.ends_at > now() and not s.is_bot
     order by hashtext(x.id::text || p.id::text || hour_key::text) limit 1;
    if found then
      amt := private.auction_minimum(au);
      if amt <= cash_nok * 0.2 and amt <= private.auction_max(au.def_id) then
        begin
          perform private.bot_act(p.id);
          perform public.place_bid(au.id, amt, floor(cash_nok)::bigint, 'bot' || md5(p.id::text || hour_key::text || au.id::text));
        exception when others then
          raise warning 'bot bid failed: %', sqlerrm;
        end;
      end if;
    end if;
  end if;
end $$;

create or replace function private.bot_companies_run(p public.profiles, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare c public.bot_companies; open_n int; want int; wk int := floor(extract(epoch from now() - p.created_at) / 604800)::int; net numeric[];
begin
  select count(*) into open_n from public.bot_companies where owner_id = p.id and status = 'open';
  want := least(1 + abs(hashtext(p.id::text)) % 3, 1 + wk / 8);
  if open_n < want and (open_n = 0 or abs(hashtext(p.id::text || hour_key::text)) % 24 = 0) then
    perform private.bot_company_open(p.id);
  end if;
  for c in select * from public.bot_companies where owner_id = p.id and status <> 'closed' loop
    perform private.bot_company_tick(c, hour_key);
  end loop;
  net := private.bot_net(p.id);
  update public.leaderboard_entries set net_worth = round(net[1]), trading_result = round(net[2]), updated_at = now() where user_id = p.id;
  if private.bot_awake(p.id) then
    begin
      perform private.bot_actions(p, hour_key);
    exception when others then
      raise warning 'bot actions failed: %', sqlerrm;
    end;
  end if;
end $$;

create or replace function private.bot_target() returns int language sql stable security definer set search_path = '' as $$
  select case when private.fakes_removed() then 0
              else least(40, greatest(0, 36 - (select count(*) / 2 from public.profiles
                                                where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days')::int)) end;
$$;

create or replace function private.bot_quote(l public.exchange_listings, hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
declare cb numeric[]; ref numeric; bot uuid; held bigint; px numeric; qty bigint; budget numeric; min_ask numeric; max_bid numeric; o record;
begin
  for o in select x.id, x.trader_id from public.exchange_orders x join public.profiles p on p.id = x.trader_id and p.is_bot
            where x.listing_id = l.id and x.status = 'open' loop
    begin
      perform private.bot_act(o.trader_id);
      perform public.cancel_exchange_order(o.id);
    exception when others then
      raise warning 'bot cancel failed: %', sqlerrm;
    end;
  end loop;
  cb := private.exchange_close_bounds(l);
  ref := least(greatest(coalesce(private.exchange_last_price(l.id), private.exchange_nav(l)), cb[1]), cb[2]);
  select min(price) into min_ask from public.exchange_orders where listing_id = l.id and status = 'open' and side = 'sell';
  select max(price) into max_bid from public.exchange_orders where listing_id = l.id and status = 'open' and side = 'buy';
  select b.user_id into bot from public.bots b where b.active and not b.supplier and not b.collector
   order by hashtext(b.user_id::text || l.id::text || hour_key::text) limit 1;
  if bot is null then return; end if;
  px := round(least(greatest(ref * 0.97, cb[1]), cb[2]), 4);
  budget := l.value * 0.01 - coalesce((select sum(t.shares * t.price) from public.exchange_trades t join public.profiles p on p.id = t.buyer_id and p.is_bot
                                        where t.listing_id = l.id and t.traded_at > now() - interval '24 hours'), 0);
  qty := least(floor(l.total_shares * 0.002)::bigint, floor(greatest(0, budget) / px)::bigint,
               floor(l.total_shares * 0.15)::bigint - coalesce((select shares from public.exchange_holdings where listing_id = l.id and owner_id = bot), 0),
               private.exchange_buyable(l, bot));
  if qty >= 1 and (min_ask is null or px < min_ask) then
    begin
      perform private.bot_act(bot);
      perform public.place_exchange_order(l.id, 'buy', qty, px, l.currency);
    exception when others then
      raise warning 'bot buy quote failed: %', sqlerrm;
    end;
  end if;
  select h.owner_id, h.shares into bot, held from public.exchange_holdings h join public.profiles p on p.id = h.owner_id and p.is_bot
   where h.listing_id = l.id and h.shares > 0 order by h.shares desc limit 1;
  if bot is not null then
    px := round(least(greatest(ref * 1.03, cb[1]), cb[2]), 4);
    if held >= 1 and (max_bid is null or px > max_bid) then
      begin
        perform private.bot_act(bot);
        perform public.place_exchange_order(l.id, 'sell', held, px, l.currency);
      exception when others then
        raise warning 'bot sell quote failed: %', sqlerrm;
      end;
    end if;
  end if;
end $$;

create or replace function private.bot_tick() returns int language plpgsql security definer set search_path = '' as $$
declare target int := private.bot_target(); b public.bots; p public.profiles; hour_key bigint := floor(extract(epoch from now()) / 3600)::bigint;
        l public.exchange_listings; n int := 0; wk int;
begin
  begin
    perform private.supply_fill();
  exception when others then
    raise warning 'supply_fill failed: %', sqlerrm;
  end;
  if private.fakes_removed() then return 0; end if;
  perform private.bot_ensure(target);
  update public.bots set active = slot < target where not supplier and not collector;
  for b in select * from public.bots where active and not supplier and not collector order by slot loop
    select * into p from public.profiles where id = b.user_id;
    wk := floor(extract(epoch from now() - p.created_at) / 86400 * 3)::int;
    update public.profiles set game_week = wk, level = 1 + wk / 14, trades_completed = greatest(trades_completed, wk * 2 / 3),
           last_seen_at = case when private.bot_awake(p.id) then now() else last_seen_at end
     where id = p.id returning * into p;
    update public.leaderboard_entries set game_week = wk where user_id = p.id;
    begin
      perform private.bot_companies_run(p, hour_key);
    exception when others then
      raise warning 'bot companies failed: %', sqlerrm;
    end;
    begin
      perform private.bot_events(b, p, hour_key);
    exception when others then
      raise warning 'bot events failed: %', sqlerrm;
    end;
    n := n + 1;
  end loop;
  begin
    perform private.bot_trade(hour_key);
  exception when others then
    raise warning 'bot trade failed: %', sqlerrm;
  end;
  perform private.bot_retire();
  for l in select * from public.exchange_listings where delisted_at is null and not exists (select 1 from public.profiles o where o.id = owner_id and o.is_bot) loop
    perform private.bot_quote(l, hour_key);
  end loop;
  perform private.bot_act(null);
  return n;
end $$;

create or replace function private.market_competitor_json(viewer uuid, c public.companies_public, p public.profiles, near boolean) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare shown boolean;
begin
  shown := p.privacy = 'public' or (p.privacy = 'friends' and private.are_friends(viewer, p.id));
  return jsonb_build_object(
    'id', md5(c.owner_id::text || ':' || c.company_key), 'companyKey', c.company_key,
    'name', c.name, 'trade', c.trade, 'city', c.city, 'countryCode', c.country, 'health', c.health, 'sameCity', near,
    'priceLevel', c.price_level, 'staff', c.staff,
    'owner', case when shown then jsonb_build_object('id', p.id, 'code', p.code, 'displayName', p.display_name, 'avatarColour', p.avatar_colour,
                                                    'avatarLook', p.avatar_look)
                  else 'null'::jsonb end);
end $$;

create or replace function public.market_competitors(p_trade text, p_city text, p_country text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); tr text := trim(coalesce(p_trade, '')); town text := trim(coalesce(p_city, ''));
        cc text := upper(trim(coalesce(p_country, '')));
begin
  if char_length(tr) not between 1 and 40 or char_length(town) > 60 or cc !~ '^[A-Z]{2}$' then raise exception 'invalid_market' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'market_competitors', 400);
  return coalesce((select jsonb_agg(private.market_competitor_json(uid, x.c, x.p, x.near) order by x.near desc, x.rank desc, x.nm)
    from (select c, p, lower(c.city) = lower(town) as near, c.name as nm,
                 case c.health when 'thriving' then 4 when 'growing' then 3 when 'steady' then 2 when 'new' then 1 else 0 end as rank
            from public.companies_public c join public.profiles p on p.id = c.owner_id
           where p.deleted_at is null and c.owner_id <> uid and lower(c.trade) = lower(tr) and c.country = cc
             and not private.is_blocked_between(uid, c.owner_id)
           order by lower(c.city) = lower(town) desc, c.updated_at desc
           limit 30) x), '[]'::jsonb);
end $$;

create or replace function public.heartbeat() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); online int; total int; by_country jsonb;
begin
  update public.profiles set last_seen_at = now() where id = uid and (last_seen_at is null or last_seen_at < now() - interval '45 seconds');
  perform private.run_due_jobs();
  select count(*) filter (where (not is_bot and last_seen_at > now() - interval '10 minutes') or (is_bot and private.bot_awake(id))),
         count(*)
    into online, total
    from public.profiles p where p.deleted_at is null and p.adult_confirmed and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active));
  select coalesce(jsonb_object_agg(x.country_code, x.n), '{}'::jsonb) into by_country
    from (select p.country_code, count(*) as n from public.profiles p
           where not p.is_bot and p.deleted_at is null and p.adult_confirmed and p.country_code is not null and p.last_seen_at > now() - interval '14 days'
           group by p.country_code) x;
  return jsonb_build_object('online', online, 'players', total, 'now', extract(epoch from now()), 'activeByCountry', by_country);
end $$;

drop function if exists public.admin_remove_fake_players(text);

revoke execute on all functions in schema public from public, anon;
revoke execute on function private.market_competitor_json(uuid, public.companies_public, public.profiles, boolean) from public, anon, authenticated;
grant execute on function public.market_competitors(text, text, text), public.heartbeat() to authenticated;

$mig0072$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0072', 'bot_companies');
    raise notice 'applied 0072';
  else
    raise notice 'already applied 0072';
  end if;
end $run0072$;

do $run0073$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0073') then
    execute $mig0073$
create table if not exists public.desk_prices (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  product text not null check (char_length(product) between 1 and 40),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  unit_price numeric(18, 2) not null check (unit_price > 0 and unit_price <= 1000000000),
  stock int not null default 0 check (stock >= 0 and stock <= 100000000),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_key, product)
);

create table if not exists public.desk_requests (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'goods' check (kind in ('goods', 'volume', 'account')),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  seller_key text not null check (char_length(seller_key) between 1 and 64),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  buyer_key text not null check (char_length(buyer_key) between 1 and 64),
  buyer_name text not null check (char_length(buyer_name) between 1 and 60),
  product text not null default '' check (char_length(product) <= 40),
  currency text check (currency is null or currency ~ '^[A-Z]{3}$'),
  quantity int not null default 0 check (quantity between 0 and 1000000),
  price numeric(18, 2) check (price is null or (price > 0 and price <= 1000000000)),
  counter_price numeric(18, 2) check (counter_price is null or (counter_price > 0 and counter_price <= 1000000000)),
  delivery_days int not null default 7 check (delivery_days between 1 and 60),
  units numeric(8, 1) not null default 0 check (units >= 0 and units <= 100000),
  discount numeric(4, 2) not null default 0 check (discount between -0.2 and 0.4),
  weeks int not null default 0 check (weeks between 0 and 156),
  pay_weeks int not null default 0 check (pay_weeks between 0 and 26),
  reliability numeric(3, 2) not null default 0.8 check (reliability between 0 and 1),
  share numeric(3, 2) not null default 0 check (share between 0 and 0.3),
  trade text not null default '' check (char_length(trade) <= 40),
  status text not null default 'pending' check (status in ('pending', 'countered', 'accepted', 'delivered', 'declined', 'expired', 'short')),
  delivered_units int not null default 0 check (delivered_units >= 0),
  buyer_cash numeric(18, 2) not null default 0,
  cash_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  changed_at timestamptz not null default now(),
  answered_at timestamptz,
  due_at timestamptz,
  delivered_at timestamptz,
  seller_seen_at timestamptz,
  buyer_seen_at timestamptz not null default now(),
  check (seller_id <> buyer_id),
  check ((kind = 'goods' and quantity >= 1 and price is not null and currency is not null and product <> '')
      or (kind = 'volume' and units >= 1 and weeks >= 1)
      or (kind = 'account' and share > 0 and trade <> ''))
);
create index if not exists desk_requests_seller on public.desk_requests (seller_id, seller_key, status);
create index if not exists desk_requests_buyer on public.desk_requests (buyer_id, status);
create unique index if not exists desk_request_open on public.desk_requests (buyer_id, buyer_key, seller_id, seller_key, kind, product) where status in ('pending', 'countered');

alter table public.desk_prices enable row level security;
alter table public.desk_requests enable row level security;
revoke all on public.desk_prices, public.desk_requests from anon, authenticated;
grant select on public.desk_prices, public.desk_requests to authenticated;
drop policy if exists desk_prices_open on public.desk_prices;
create policy desk_prices_open on public.desk_prices for select to authenticated using (true);
drop policy if exists desk_requests_party on public.desk_requests;
create policy desk_requests_party on public.desk_requests for select to authenticated using (seller_id = auth.uid() or buyer_id = auth.uid());

drop function if exists public.make_order_request(text, text, uuid, text, text, numeric, numeric, int, int, numeric, numeric);
drop function if exists public.answer_order_request(uuid, boolean);
drop function if exists public.order_requests_inbox();
drop function if exists public.ack_order_requests(uuid[], uuid[]);
drop function if exists private.bot_order_requests(bigint);
drop function if exists private.order_request_expire();
drop table if exists public.order_requests;

create or replace function private.desk_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.desk_requests set status = 'expired', answered_at = now(), changed_at = clock_timestamp()
   where status in ('pending', 'countered') and created_at < now() - interval '7 days';
  update public.desk_requests set status = 'short', answered_at = now(), changed_at = clock_timestamp()
   where status = 'accepted' and kind = 'goods' and due_at < now() - interval '14 days';
end $$;

create or replace function private.desk_bot_cash(p_bot uuid, p_key text, p_currency text) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select round(greatest(0, c.cash) * private.market_fx(c.currency) / private.market_fx(p_currency), 2)
                     from public.bot_companies c where c.owner_id = p_bot and c.company_key = p_key and c.status = 'open'), 0);
$$;

create or replace function public.set_desk_price(p_company_key text, p_product text, p_currency text, p_price numeric, p_stock int) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_product is null or char_length(p_product) not between 1 and 40
     or coalesce(p_currency, '') !~ '^[A-Z]{3}$' or p_price is null or p_price <= 0 or p_price > 1000000000 or p_stock is null or p_stock < 0 or p_stock > 100000000 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_price', 200);
  insert into public.desk_prices (owner_id, company_key, product, currency, unit_price, stock)
    values (uid, p_company_key, p_product, p_currency, round(p_price, 2), p_stock)
    on conflict (owner_id, company_key, product) do update set currency = excluded.currency, unit_price = excluded.unit_price, stock = excluded.stock, updated_at = now();
end $$;

create or replace function public.remove_desk_price(p_company_key text, p_product text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  delete from public.desk_prices where owner_id = uid and company_key = p_company_key and product = p_product;
  update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp()
   where seller_id = uid and seller_key = p_company_key and kind = 'goods' and product = p_product and status in ('pending', 'countered');
end $$;

create or replace function public.report_desk_cash(p_company_key text, p_cash numeric, p_currency text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_cash is null or p_cash < 0 or p_cash > 1000000000000 or coalesce(p_currency, '') !~ '^[A-Z]{3}$' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.desk_requests r set buyer_cash = round(p_cash * private.market_fx(p_currency) / private.market_fx(r.currency), 2), cash_at = now()
   where r.buyer_id = uid and r.buyer_key = p_company_key and r.kind = 'goods' and r.status in ('pending', 'countered', 'accepted');
end $$;

create or replace function public.send_desk_request(p_kind text, p_seller uuid, p_seller_key text, p_buyer_key text, p_product text, p_quantity int, p_price numeric,
    p_days int, p_units numeric, p_discount numeric, p_weeks int, p_pay int, p_reliability numeric, p_share numeric, p_trade text, p_cash numeric) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); me public.companies_public; l public.desk_prices; made uuid;
begin
  if p_kind not in ('goods', 'volume', 'account') or p_seller is null or coalesce(p_seller_key, '') = '' or coalesce(p_buyer_key, '') = '' then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_seller = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_request', 60);
  perform private.desk_expire();
  if private.is_blocked_between(uid, p_seller) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  select * into me from public.companies_public where owner_id = uid and company_key = p_buyer_key;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.companies_public c join public.profiles p on p.id = c.owner_id
                  where c.owner_id = p_seller and c.company_key = p_seller_key and p.deleted_at is null) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if (select count(*) from public.desk_requests where buyer_id = uid and status in ('pending', 'countered')) >= 30 then raise exception 'too_many_requests' using errcode = 'P0001'; end if;
  if exists (select 1 from public.desk_requests where buyer_id = uid and buyer_key = p_buyer_key and seller_id = p_seller and seller_key = p_seller_key
                and kind = p_kind and product = coalesce(case when p_kind = 'goods' then p_product end, '') and status in ('pending', 'countered')) then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if p_kind = 'goods' then
    if p_quantity is null or p_quantity not between 1 and 1000000 or p_price is null or p_price <= 0 or p_days is null or p_days not between 1 and 60
       or p_cash is null or p_cash < 0 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    select * into l from public.desk_prices where owner_id = p_seller and company_key = p_seller_key and product = p_product;
    if not found then raise exception 'no_price' using errcode = 'P0001'; end if;
    if p_price < l.unit_price * 0.5 or p_price > l.unit_price * 2 then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if p_cash < round(p_price * p_quantity, 2) then raise exception 'buyer_short' using errcode = 'P0001'; end if;
    insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, delivery_days, buyer_cash)
      values ('goods', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), p_product, l.currency, p_quantity, round(p_price, 2), p_days, round(p_cash, 2))
      returning id into made;
  else
    if (select count(*) from public.desk_requests where seller_id = p_seller and seller_key = p_seller_key and kind <> 'goods' and status = 'pending') >= 3 then
      raise exception 'requests_full' using errcode = 'P0001';
    end if;
    if p_kind = 'volume' then
      if p_units is null or p_units < 1 or p_units > 100000 or p_weeks is null or p_weeks not between 1 and 156 or p_pay is null or p_pay not between 0 and 26
         or p_discount is null or p_discount not between -0.2 and 0.4 or p_reliability is null or p_reliability not between 0 and 1 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, units, discount, weeks, pay_weeks, reliability)
        values ('volume', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), round(p_units, 1), round(p_discount, 2), p_weeks, p_pay, round(p_reliability, 2))
        returning id into made;
    else
      if p_share is null or p_share <= 0 or p_share > 0.3 or coalesce(p_trade, '') = '' or char_length(p_trade) > 40 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, share, trade)
        values ('account', p_seller, p_seller_key, uid, p_buyer_key, left(me.name, 60), round(p_share, 2), p_trade)
        returning id into made;
    end if;
  end if;
  perform private.pulse('u:' || p_seller::text, 'desk', made::text);
  return made;
end $$;

create or replace function public.answer_desk_request(p_request uuid, p_action text, p_counter numeric default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests;
begin
  perform private.desk_expire();
  select * into r from public.desk_requests where id = p_request and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status not in ('pending', 'countered') then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if p_action = 'decline' then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  elsif p_action = 'counter' then
    if r.kind <> 'goods' or r.status <> 'pending' or p_counter is null or p_counter <= 0 or p_counter > 1000000000 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.desk_prices where owner_id = uid and company_key = r.seller_key and product = r.product
                    and p_counter between unit_price * 0.5 and unit_price * 2) then
      raise exception 'outside_band' using errcode = 'P0001';
    end if;
    update public.desk_requests set status = 'countered', counter_price = round(p_counter, 2), answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  elsif p_action = 'accept' then
    if r.status <> 'pending' then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    perform private.require_free(uid, 'trade');
    if private.is_blocked_between(uid, r.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
    if r.kind = 'goods' and (r.buyer_cash < round(r.price * r.quantity, 2) or r.cash_at < now() - interval '3 days') then
      update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
      perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
    update public.desk_requests set status = 'accepted', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp(),
           due_at = case when kind = 'goods' then now() + make_interval(days => delivery_days) end
     where id = r.id;
  else
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', (select status from public.desk_requests where id = r.id), 'repeated', false);
end $$;

create or replace function public.accept_desk_counter(p_request uuid, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests;
begin
  perform private.desk_expire();
  select * into r from public.desk_requests where id = p_request and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'countered' then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if not p_accept then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp() where id = r.id;
  elsif r.buyer_cash < round(r.counter_price * r.quantity, 2) or r.cash_at < now() - interval '3 days' then
    update public.desk_requests set status = 'declined', answered_at = now(), changed_at = clock_timestamp() where id = r.id;
  else
    update public.desk_requests set status = 'accepted', answered_at = now(), changed_at = clock_timestamp(), buyer_seen_at = clock_timestamp(),
           due_at = now() + make_interval(days => delivery_days)
     where id = r.id;
  end if;
  perform private.pulse('u:' || r.seller_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', (select status from public.desk_requests where id = r.id), 'repeated', false);
end $$;

create or replace function public.deliver_desk_request(p_request uuid, p_units int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; unit numeric; total numeric; seller_name text; buyer_bot boolean; bc record;
begin
  select * into r from public.desk_requests where id = p_request and seller_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'accepted' or r.kind <> 'goods' then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if p_units is null or p_units < 1 or p_units > r.quantity then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  unit := coalesce(r.counter_price, r.price);
  total := round(unit * p_units, 2);
  select is_bot into buyer_bot from public.profiles where id = r.buyer_id;
  if buyer_bot then
    select c.id, c.currency into bc from public.bot_companies c where c.owner_id = r.buyer_id and c.company_key = r.buyer_key and c.status = 'open'
       and c.cash * private.market_fx(c.currency) >= total * private.market_fx(r.currency) for update;
    if not found then
      update public.desk_requests set status = 'short', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
  elsif r.buyer_cash < total then
    update public.desk_requests set status = 'short', answered_at = now(), changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
    perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
    return jsonb_build_object('status', 'buyer_short', 'repeated', false);
  end if;
  seller_name := coalesce((select name from public.companies_public where owner_id = uid and company_key = r.seller_key), private.display_name(uid));
  update public.desk_prices set stock = greatest(0, stock - p_units), updated_at = now() where owner_id = uid and company_key = r.seller_key and product = r.product;
  update public.desk_requests set status = 'delivered', delivered_at = now(), delivered_units = p_units, changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  update public.desk_requests set buyer_cash = greatest(0, buyer_cash - total) where buyer_id = r.buyer_id and buyer_key = r.buyer_key and status in ('pending', 'countered', 'accepted');
  perform private.settle(uid, total, r.currency, 'desk_sale', r.id::text, 'Sold ' || p_units || ' ' || r.product || ' to ' || r.buyer_name,
    jsonb_build_object('requestID', r.id, 'product', r.product, 'units', p_units, 'unitPrice', unit, 'companyKey', r.seller_key, 'buyer', r.buyer_name));
  if buyer_bot then
    perform private.bot_post(bc.id, 'costs', 'cash', round(total * private.market_fx(r.currency) / private.market_fx(bc.currency), 2));
  else
    perform private.settle(r.buyer_id, -total, r.currency, 'desk_purchase', r.id::text, 'Bought ' || p_units || ' ' || r.product || ' from ' || seller_name,
      jsonb_build_object('requestID', r.id, 'product', r.product, 'units', p_units, 'unitPrice', unit, 'companyKey', r.buyer_key, 'seller', seller_name));
  end if;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('status', 'delivered', 'units', p_units, 'total', total, 'repeated', false);
end $$;

create or replace function public.desk_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', q.id, 'role', q.role, 'kind', q.kind, 'status', q.status, 'companyKey', q.mine, 'partyKey', q.party, 'otherName', q.other, 'fromBot', q.bot,
      'product', q.product, 'currency', q.currency, 'quantity', q.quantity, 'price', q.price, 'counter', q.counter_price, 'days', q.delivery_days,
      'units', q.units, 'discount', q.discount, 'weeks', q.weeks, 'payWeeks', q.pay_weeks, 'reliability', q.reliability, 'share', q.share, 'trade', q.trade,
      'delivered', q.delivered_units) order by q.changed_at)
    from (select r.*, 'seller' as role, r.seller_key as mine, r.buyer_id::text || ':' || r.buyer_key as party, r.buyer_name as other, bp.is_bot as bot
            from public.desk_requests r join public.profiles bp on bp.id = r.buyer_id
           where r.seller_id = uid and (r.seller_seen_at is null or r.seller_seen_at < r.changed_at) and bp.deleted_at is null
          union all
          select r.*, 'buyer', r.buyer_key, r.seller_id::text || ':' || r.seller_key,
                 coalesce((select c.name from public.companies_public c where c.owner_id = r.seller_id and c.company_key = r.seller_key), private.display_name(r.seller_id)), sp.is_bot
            from public.desk_requests r join public.profiles sp on sp.id = r.seller_id
           where r.buyer_id = uid and r.buyer_seen_at < r.changed_at
          order by changed_at limit 100) q), '[]'::jsonb);
end $$;

create or replace function public.ack_desk_inbox(p_ids uuid[]) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if coalesce(cardinality(p_ids), 0) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.desk_requests set seller_seen_at = clock_timestamp() where seller_id = uid and id = any (coalesce(p_ids, '{}'));
  update public.desk_requests set buyer_seen_at = clock_timestamp() where buyer_id = uid and id = any (coalesce(p_ids, '{}'));
end $$;

create or replace function public.desk_price_lists(p_seller uuid default null, p_company_key text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('seller', d.owner_id, 'sellerName', private.display_name(d.owner_id), 'companyKey', d.company_key,
                    'companyName', coalesce(c.name, ''), 'product', d.product, 'currency', d.currency, 'price', d.unit_price, 'stock', d.stock) order by d.product, d.unit_price)
                     from (select x.* from public.desk_prices x join public.profiles p on p.id = x.owner_id
                            where x.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, x.owner_id)
                              and (p_seller is null or x.owner_id = p_seller) and (p_company_key is null or x.company_key = p_company_key)
                              and x.updated_at > now() - interval '14 days'
                            order by x.updated_at desc limit 300) d
                     left join public.companies_public c on c.owner_id = d.owner_id and c.company_key = d.company_key), '[]'::jsonb);
end $$;

create or replace function private.bot_desk(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare l public.desk_prices; t public.companies_public; r public.desk_requests; b public.bots; bc public.bot_companies; salt text; made int := 0;
        rate numeric := private.bot_offer_rate(0.04); qty int; price numeric; account boolean; cash numeric;
        catalog text[] := array['cleaning', 'hardware', 'trucking', 'courier', 'bakery', 'brewery', 'farm', 'furniture', 'webdev', 'mktg', 'staffing', 'law', 'acctfirm', 'engcons', 'factory'];
        terms int[] := array[4, 8, 13]; pays int[] := array[0, 2, 4];
begin
  perform private.desk_expire();
  update public.desk_requests q set buyer_cash = private.desk_bot_cash(q.buyer_id, q.buyer_key, q.currency), cash_at = now()
   where q.kind = 'goods' and q.status in ('pending', 'countered', 'accepted') and exists (select 1 from public.profiles p where p.id = q.buyer_id and p.is_bot);

  for l in select d.* from public.desk_prices d join public.profiles o on o.id = d.owner_id
            where not o.is_bot and o.deleted_at is null and d.stock > 0 and d.updated_at > now() - interval '7 days' loop
    salt := l.owner_id::text || ':' || l.company_key || ':' || l.product || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 10000 then continue; end if;
    if (select count(*) from public.desk_requests q join public.profiles p on p.id = q.buyer_id
         where q.seller_id = l.owner_id and q.seller_key = l.company_key and q.status = 'pending' and p.is_bot) >= 2 then continue; end if;
    select c.* into bc from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
     where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, l.owner_id)
       and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
     order by hashtext(salt || c.id::text) limit 1;
    if not found then continue; end if;
    qty := 1 + abs(hashtext(salt || 'qty')) % greatest(1, least(l.stock, 40));
    price := round(l.unit_price * (0.85 + (abs(hashtext(salt || 'price')) % 21) / 100.0), 2);
    cash := private.desk_bot_cash(bc.owner_id, bc.company_key, l.currency);
    if cash < price * qty then continue; end if;
    begin
      perform private.bot_act(bc.owner_id);
      perform public.send_desk_request('goods', l.owner_id, l.company_key, bc.company_key, l.product, qty, price, 7 * (1 + abs(hashtext(salt || 'days')) % 3),
                                       0, 0, 0, 0, 0.8, 0, '', cash);
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for t in select c.* from public.companies_public c join public.profiles o on o.id = c.owner_id
            where not o.is_bot and o.deleted_at is null and o.adult_confirmed and o.last_seen_at > now() - interval '14 days'
              and not exists (select 1 from public.desk_prices d where d.owner_id = c.owner_id and d.company_key = c.company_key) loop
    salt := t.owner_id::text || ':' || t.company_key || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 7500 then continue; end if;
    if (select count(*) from public.desk_requests where seller_id = t.owner_id and seller_key = t.company_key and kind <> 'goods' and status = 'pending') >= 2 then continue; end if;
    select c.* into bc from public.bot_companies c join public.bots bt on bt.user_id = c.owner_id
     where c.status = 'open' and bt.active and not bt.supplier and private.bot_awake(c.owner_id) and not private.is_blocked_between(c.owner_id, t.owner_id)
       and (select count(*) from public.desk_requests where buyer_id = c.owner_id and status in ('pending', 'countered')) < 10
     order by hashtext(salt || c.id::text) limit 1;
    if not found then continue; end if;
    account := abs(hashtext(salt || 'kind')) % 10 < 3;
    begin
      perform private.bot_act(bc.owner_id);
      if account then
        perform public.send_desk_request('account', t.owner_id, t.company_key, bc.company_key, '', 0, null, 7, 0, 0, 0, 0, 0.8,
                                         0.08 + (abs(hashtext(salt || 'share')) % 21) / 100.0, catalog[1 + abs(hashtext(salt || 'trade')) % cardinality(catalog)], 0);
      else
        perform public.send_desk_request('volume', t.owner_id, t.company_key, bc.company_key, '', 0, null, 7, 2 + abs(hashtext(salt || 'units')) % 11,
                                         0.02 + (abs(hashtext(salt || 'disc')) % 11) / 100.0, terms[1 + abs(hashtext(salt || 'weeks')) % 3],
                                         pays[1 + abs(hashtext(salt || 'pay')) % 3], 0.5 + (abs(hashtext(salt || 'rel')) % 51) / 100.0, 0, '', 0);
      end if;
      made := made + 1;
    exception when others then
      raise warning 'bot desk request failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.buyer_id
            where q.status = 'countered' and p.is_bot and q.answered_at < now() - interval '1 hour' loop
    begin
      perform private.bot_act(r.buyer_id);
      perform public.accept_desk_counter(r.id, r.counter_price <= r.price * (1.04 + (abs(hashtext(r.id::text || 'take')) % 9) / 100.0));
    exception when others then
      raise warning 'bot counter answer failed: %', sqlerrm;
    end;
  end loop;

  for r in select q.* from public.desk_requests q join public.profiles p on p.id = q.seller_id
            where q.status = 'pending' and p.is_bot and q.created_at < now() - interval '2 hours' loop
    begin
      perform private.bot_act(r.seller_id);
      perform public.answer_desk_request(r.id, case when abs(hashtext(r.id::text || 'yes')) % 10 < 6 then 'accept' else 'decline' end, null);
    exception when others then
      raise warning 'bot desk answer failed: %', sqlerrm;
    end;
  end loop;
  return made;
end $$;

create or replace function private.bot_trade(hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.bot_company_offers(hour_key);
  perform private.bot_desk(hour_key);
end $$;

revoke all on function public.set_desk_price(text, text, text, numeric, int), public.remove_desk_price(text, text), public.report_desk_cash(text, numeric, text),
  public.send_desk_request(text, uuid, text, text, text, int, numeric, int, numeric, numeric, int, int, numeric, numeric, text, numeric),
  public.answer_desk_request(uuid, text, numeric), public.accept_desk_counter(uuid, boolean), public.deliver_desk_request(uuid, int),
  public.desk_inbox(), public.ack_desk_inbox(uuid[]), public.desk_price_lists(uuid, text) from public, anon;
grant execute on function public.set_desk_price(text, text, text, numeric, int), public.remove_desk_price(text, text), public.report_desk_cash(text, numeric, text),
  public.send_desk_request(text, uuid, text, text, text, int, numeric, int, numeric, numeric, int, int, numeric, numeric, text, numeric),
  public.answer_desk_request(uuid, text, numeric), public.accept_desk_counter(uuid, boolean), public.deliver_desk_request(uuid, int),
  public.desk_inbox(), public.ack_desk_inbox(uuid[]), public.desk_price_lists(uuid, text) to authenticated;

$mig0073$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0073', 'sales_desk');
    raise notice 'applied 0073';
  else
    raise notice 'already applied 0073';
  end if;
end $run0073$;

do $run0074$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0074') then
    execute $mig0074$
create or replace function public.answer_company_offer(p_offer uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; tax numeric; bcc text; buyer_name text; seller_name text;
  buyer_bot boolean; ledger boolean := to_regclass('public.bot_ledger') is not null; bc record; need numeric; stake boolean;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  if not p_accept then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'declined', 'repeated', false);
  end if;
  perform private.require_free(uid, 'trade');
  if l.status <> 'open' then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, o.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, o.buyer_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if o.price < l.value * private.rule_num('band.startup_low') - 0.005 or o.price > l.value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select country_code, is_bot into bcc, buyer_bot from public.profiles where id = o.buyer_id;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  if buyer_bot and ledger then
    select c.id, c.currency into bc from public.bot_companies c
     where c.owner_id = o.buyer_id and c.status = 'open' and c.cash * private.market_fx(c.currency) >= (o.price + tax) * private.market_fx(l.currency)
     order by c.cash * private.market_fx(c.currency) desc limit 1 for update of c;
    if not found then
      update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
  elsif o.buyer_cash < o.price + tax or o.cash_at < now() - interval '3 days' then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'buyer_short', 'repeated', false);
  end if;
  buyer_name := private.display_name(o.buyer_id);
  seller_name := private.display_name(uid);
  update public.company_offers set status = 'accepted', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
  update public.company_offers set status = 'declined', answered_at = now() where listing_id = l.id and status = 'pending';
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  stake := l.share < 1;
  perform private.settle(uid, o.price, l.currency, case when stake then 'company_stake_sale' else 'company_sale' end, o.id::text,
    case when stake then 'Sold ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name else 'Sold ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('listingKey', l.company_key, 'price', o.price, 'buyer', buyer_name, 'name', l.company_name, 'share', l.share));
  if buyer_bot and ledger then
    need := round((o.price + tax) * private.market_fx(l.currency) / private.market_fx(bc.currency), 2);
    perform private.bot_post(bc.id, 'equity', 'cash', need);
  elsif stake then
    perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_stake_purchase', o.id::text,
      'Bought ' || round(l.share * 100) || '% of ' || l.company_name || ' from ' || seller_name,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'share', l.share));
  else
    perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_purchase', o.id::text, 'Bought ' || l.company_name || ' from ' || seller_name,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'snapshot', l.snapshot));
  end if;
  perform private.treasury_post(bcc, tax, 'company_transfer_tax', l.id::text);
  update public.company_offers set buyer_cash = greatest(0, buyer_cash - o.price - tax) where buyer_id = o.buyer_id and status = 'pending';
  return jsonb_build_object('status', 'accepted', 'price', o.price, 'repeated', false);
end $$;

revoke execute on function public.answer_company_offer(uuid, boolean) from public, anon;
grant execute on function public.answer_company_offer(uuid, boolean) to authenticated;

$mig0074$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0074', 'bot_buyers_pay');
    raise notice 'applied 0074';
  else
    raise notice 'already applied 0074';
  end if;
end $run0074$;

do $run0075$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0075') then
    execute $mig0075$
create function private.same_person(a uuid, b uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select a is not null and b is not null and (a = b or exists (
    select 1 from auth.identities x join auth.identities y
      on y.provider = x.provider and coalesce(y.provider_id, y.identity_data ->> 'sub') = coalesce(x.provider_id, x.identity_data ->> 'sub')
    where x.user_id = a and y.user_id = b and x.provider in ('apple', 'google')
      and coalesce(x.provider_id, x.identity_data ->> 'sub') is not null));
$$;

create function private.bot_release_name(bot uuid) returns void language plpgsql security definer set search_path = '' as $$
declare nm text; k int := 0;
begin
  loop
    nm := 'Player ' || upper(substr(md5(bot::text || ':' || k::text || clock_timestamp()::text), 1, 4));
    k := k + 1;
    exit when private.bot_name_free(nm) or k > 40;
  end loop;
  delete from public.username_reservations where owner_id = bot;
  update public.profiles set username = null, display_name = nm where id = bot and is_bot;
end $$;

create or replace function private.username_state(uid uuid, n text) returns text language plpgsql stable security definer set search_path = '' as $$
declare k text := lower(coalesce(n, ''));
begin
  if not private.username_ok(n) then return 'invalid'; end if;
  if exists (
    select 1 from public.username_reservations r
      join public.profiles p on p.id = r.owner_id and p.deleted_at is null and not p.is_bot
     where r.name_key = k and not private.same_person(uid, r.owner_id)
  ) then return 'taken'; end if;
  if exists (
    select 1 from public.profiles p
     where p.deleted_at is null and not p.is_bot and p.id <> uid
       and (lower(p.display_name) = k or lower(p.username) = k)
       and not private.same_person(uid, p.id)
  ) then return 'taken'; end if;
  return 'ok';
end $$;

create or replace function public.claim_username(p_username text) returns text language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n text := btrim(p_username); k text; st text; b record; held uuid;
begin
  st := private.username_state(uid, n);
  if st <> 'ok' then return st; end if;
  k := lower(n);
  begin
    for b in select id from public.profiles
              where is_bot and (lower(display_name) = k or lower(username) = k
                                or id in (select owner_id from public.username_reservations where name_key = k))
              order by id for update loop
      perform private.bot_release_name(b.id);
    end loop;
    select owner_id into held from public.username_reservations where name_key = k for update;
    if found and held <> uid then
      if not private.same_person(uid, held) and exists (select 1 from public.profiles where id = held and deleted_at is null and not is_bot) then
        return 'taken';
      end if;
      update public.profiles set username = null where id = held and lower(username) = k;
      delete from public.username_reservations where name_key = k and owner_id = held;
    end if;
    insert into public.username_reservations (name_key, owner_id) values (k, uid) on conflict (name_key) do nothing;
    if not exists (select 1 from public.username_reservations where name_key = k and owner_id = uid) then
      return 'taken';
    end if;
    update public.profiles set username = n, display_name = n where id = uid and deleted_at is null;
  exception when unique_violation then
    return 'taken';
  end;
  return 'ok';
end $$;

do $$
declare b record;
begin
  for b in select distinct bp.id from public.profiles bp
            where bp.is_bot and exists (
              select 1 from public.profiles rp
               where rp.id <> bp.id and rp.deleted_at is null and not rp.is_bot
                 and (lower(rp.display_name) in (lower(bp.display_name), lower(coalesce(bp.username, '')))
                      or lower(rp.username) in (lower(bp.display_name), lower(coalesce(bp.username, '')))))
  loop
    perform private.bot_release_name(b.id);
  end loop;
end $$;

revoke execute on function private.same_person(uuid, uuid), private.bot_release_name(uuid) from public, anon, authenticated;

$mig0075$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0075', 'username_owner');
    raise notice 'applied 0075';
  else
    raise notice 'already applied 0075';
  end if;
end $run0075$;

do $run0076$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0076') then
    execute $mig0076$
create table if not exists public.bot_settings (
  id boolean primary key default true check (id),
  paused boolean not null default false,
  count_override int check (count_override between 0 and 40)
);
alter table public.bot_settings enable row level security;
revoke all on public.bot_settings from anon, authenticated;
insert into public.bot_settings (id) values (true) on conflict do nothing;

create or replace function private.bot_target_auto() returns int language sql stable security definer set search_path = '' as $$
  select least(40, greatest(0, 36 - (select count(*) / 2 from public.profiles
                                      where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days')::int));
$$;

create or replace function private.bot_target() returns int language sql stable security definer set search_path = '' as $$
  select case when private.fakes_removed() then 0
              else coalesce((select s.count_override from public.bot_settings s where s.id), private.bot_target_auto()) end;
$$;

alter function private.bot_tick() rename to bot_tick_run;

create or replace function private.bot_tick() returns int language plpgsql security definer set search_path = '' as $$
begin
  if coalesce((select s.paused from public.bot_settings s where s.id), false) then return 0; end if;
  return private.bot_tick_run();
end $$;

create or replace function private.bot_actions_json(cid uuid, owner uuid, ckey text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', u.at, 'kind', u.kind, 'amount', u.amount) order by u.at desc), '[]'::jsonb)
    from (select x.at, x.kind, x.amount
            from (select extract(epoch from l.posted_at)::double precision as at,
                         case k.account when 'revenue' then 'sales' when 'costs' then 'costs' else 'capital' end as kind,
                         abs(l.amount) as amount
                    from public.bot_ledger l join public.bot_ledger k on k.entry = l.entry and k.account <> 'cash'
                   where l.company_id = cid and l.account = 'cash'
                   union all
                  select extract(epoch from s.signed_at)::double precision, 'contract', null::numeric
                    from public.supply_contracts s where s.buyer_id = owner and s.buyer_company_key = ckey) x
           order by x.at desc limit 5) u;
$$;

create or replace function public.admin_bots() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); st public.bot_settings;
begin
  select * into st from public.bot_settings where id;
  return jsonb_build_object(
    'paused', st.paused,
    'count', st.count_override,
    'automatic', private.bot_target_auto(),
    'active', (select count(*) from public.bots b where b.active and not b.supplier and not b.collector),
    'companies', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', c.id, 'name', c.name, 'trade', c.trade, 'city', c.city, 'country', c.country, 'currency', c.currency,
               'cash', c.cash, 'status', c.status, 'staff', c.staff,
               'health', coalesce(cp.health::text, 'steady'),
               'actions', private.bot_actions_json(c.id, c.owner_id, c.company_key)) order by c.cash desc, c.name)
        from (select * from public.bot_companies where status <> 'closed' order by cash desc, name limit 100) c
        left join public.companies_public cp on cp.owner_id = c.owner_id and cp.company_key = c.company_key), '[]'::jsonb));
end $$;

create or replace function public.admin_bots_pause(p_paused boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old boolean;
begin
  if p_paused is null then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select paused into old from public.bot_settings where id;
  update public.bot_settings set paused = p_paused where id;
  if old is distinct from p_paused then
    perform private.audit(uid, 'bots_pause', 'bots', to_jsonb(old), to_jsonb(p_paused), case when p_paused then 'bots paused' else 'bots resumed' end);
  end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_bots_count(p_count int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); old int;
begin
  if p_count is not null and p_count not between 0 and 40 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  select count_override into old from public.bot_settings where id;
  update public.bot_settings set count_override = p_count where id;
  if old is distinct from p_count then
    perform private.audit(uid, 'bots_count', 'bots', to_jsonb(old), to_jsonb(p_count), case when p_count is null then 'bot count automatic' else 'bot count set' end);
  end if;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function public.admin_bots(), public.admin_bots_pause(boolean), public.admin_bots_count(int) from public, anon;
grant execute on function public.admin_bots(), public.admin_bots_pause(boolean), public.admin_bots_count(int) to authenticated;
revoke execute on function private.bot_actions_json(uuid, uuid, text), private.bot_target_auto(), private.bot_tick_run() from public, anon, authenticated;

$mig0076$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0076', 'admin_bots');
    raise notice 'applied 0076';
  else
    raise notice 'already applied 0076';
  end if;
end $run0076$;
