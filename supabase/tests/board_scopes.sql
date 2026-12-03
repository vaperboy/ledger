create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise; end if;
end $$;

create function pg_temp.mk_in(nm text, cc text, town text, bot boolean) returns uuid language plpgsql as $$
declare u uuid := pg_temp.mk_player(nm);
begin
  update public.profiles set country_code = cc, is_bot = bot where id = u;
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'c1', nm || ' Co', 'bakery', town, cc);
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values (u, 1000, 10, 5);
  if bot then insert into public.bots (user_id, slot) values (u, (select coalesce(max(slot), -1) + 1 from public.bots)); end if;
  return u;
end $$;

delete from public.leaderboard_entries;
create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'me', pg_temp.mk_in('Mia Scope', 'GB', 'London', false);
insert into cast_ids select 'same_city', pg_temp.mk_in('Lon Don', 'GB', 'London', false);
insert into cast_ids select 'same_country', pg_temp.mk_in('Man Chester', 'GB', 'Leeds', false);
insert into cast_ids select 'elsewhere', pg_temp.mk_in('Par Is', 'FR', 'Paris', false);
insert into cast_ids select 'bot_city', pg_temp.mk_in('Bot Ford', 'GB', 'London', true);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

create function pg_temp.names(r jsonb) returns text language sql as $$
  select coalesce(string_agg(x ->> 'name', ',' order by x ->> 'name'), '') from jsonb_array_elements(r) x $$;

do $$
declare r jsonb;
begin
  perform pg_temp.as_user(pg_temp.id('me'));
  r := public.read_leaderboards('global');
  if pg_temp.names(r) <> 'Bot Ford,Lon Don,Man Chester,Par Is' then raise exception 'global: %', pg_temp.names(r); end if;
  r := public.read_leaderboards('country');
  if pg_temp.names(r) <> 'Bot Ford,Lon Don,Man Chester' then raise exception 'country: %', pg_temp.names(r); end if;
  r := public.read_leaderboards('city');
  if pg_temp.names(r) <> 'Bot Ford,Lon Don' then raise exception 'city: %', pg_temp.names(r); end if;
  r := public.read_leaderboards();
  if jsonb_array_length(r) <> 4 then raise exception 'default: %', r; end if;
  update public.bots set active = false where user_id = pg_temp.id('bot_city');
  if pg_temp.names(public.read_leaderboards('city')) <> 'Lon Don' then raise exception 'paused bot listed'; end if;
  perform pg_temp.fails('select public.read_leaderboards(''planet'')', 'invalid_scope');
end $$;

do $$
declare a uuid := pg_temp.id('me'); b uuid := pg_temp.id('same_city'); c uuid := pg_temp.id('elsewhere'); l uuid := gen_random_uuid(); o uuid := gen_random_uuid(); r jsonb;
begin
  insert into public.company_listings (id, owner_id, company_key, company_name, trade, currency, value, ask, snapshot, expires_at, share)
    values (l, b, 'c1', 'Lon Don Co', 'bakery', 'GBP', 1000, 1100, '{}', now() + interval '5 days', 0.3);
  insert into public.company_offers (id, listing_id, buyer_id, price) values (o, l, a, 1000);
  perform pg_temp.as_user(b);
  r := public.chat_since('deal:' || o::text, 0);
  if jsonb_array_length(r -> 'messages') <> 1 or (r #>> '{messages,0,kind}') <> 'offer' or (r #>> '{messages,0,data,line}') <> 'Stake bid'
     or (r #>> '{messages,0,sender}') <> a::text or (r #>> '{messages,0,data,details,1,value}') <> '30%' then raise exception 'offer card: %', r; end if;
  perform pg_temp.as_user(c);
  perform pg_temp.fails(format('select public.chat_since(%L, 0)', 'deal:' || o::text), 'not_your_thread');
  update public.company_offers set status = 'accepted' where id = o;
  perform pg_temp.as_user(a);
  r := public.chat_since('deal:' || o::text, 0);
  if jsonb_array_length(r -> 'messages') <> 2 or (r #>> '{messages,1,kind}') <> 'system' or (r #>> '{messages,1,data,decision}') <> 'signed' then raise exception 'decision: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('me'); b uuid := pg_temp.id('same_city'); q uuid := gen_random_uuid(); l uuid := gen_random_uuid(); r jsonb;
begin
  insert into public.supply_listings (id, owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week, lead_days, min_order, terms_days, unit_value, currency)
    values (l, b, 'c1', 'Lon Don Co', 'bakery', 'London', '', 'bread', 100, 1, 1, 14, 2.5, 'GBP');
  insert into public.desk_requests (id, kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, weeks, listing_id)
    values (q, 'supply', b, 'c1', a, 'c1', 'Mia Scope Co', 'bread', 'GBP', 40, 2.5, 8, l);
  perform pg_temp.as_user(b);
  r := public.chat_since('deal:' || q::text, 0);
  if (r #>> '{messages,0,data,line}') <> 'Supply offer' or (r #>> '{messages,0,data,details,3,value}') <> '100.00' then raise exception 'supply card: %', r; end if;
  update public.desk_requests set status = 'countered', counter_price = 3 where id = q;
  perform pg_temp.as_user(a);
  r := public.chat_since('deal:' || q::text, 0);
  if jsonb_array_length(r -> 'messages') <> 2 or (r #>> '{messages,1,sender}') <> b::text or (r #>> '{messages,1,data,decision}') <> 'countered' then raise exception 'counter: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('me'); b uuid := pg_temp.id('same_city'); l uuid := gen_random_uuid(); o uuid := gen_random_uuid(); r jsonb;
begin
  insert into public.company_listings (id, owner_id, company_key, company_name, trade, currency, value, ask, snapshot, expires_at, share)
    values (l, b, 'c2', 'Lon Don Two', 'bakery', 'GBP', 1000, 1100, '{}', now() + interval '5 days', 1);
  insert into public.company_offers (id, listing_id, buyer_id, price) values (o, l, a, 1000);
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.send_chat(%L, %L, %L, %L, %L)', 'deal:' || o::text, 'offer', 'Lon Don Two',
                               '{"line": "Company bid", "amount": 1}', 'forged-offer-1'), 'invalid_request');
  r := public.send_chat('deal:' || o::text, 'figures', '', '{}'::jsonb, 'deal-figures-1');
  if r ->> 'id' is null then raise exception 'figures were refused in a deal thread: %', r; end if;
  r := public.chat_since('deal:' || o::text, 0);
  if (select count(*) from jsonb_array_elements(r -> 'messages') x where x ->> 'kind' = 'offer') <> 1 then raise exception 'deal thread offer cards: %', r; end if;
end $$;
