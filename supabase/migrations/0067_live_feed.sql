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
