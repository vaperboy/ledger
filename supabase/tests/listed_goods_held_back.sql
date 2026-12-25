\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;
create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Keep Seller')), ('buyer', pg_temp.mk_player('Keep Buyer'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
create function pg_temp.sync(wk int, q int) returns void language sql as $$
  select public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', 1000, 'netWorth', 1000, 'gameWeek', wk),
    case when q > 0 then jsonb_build_array(jsonb_build_object('kind', 'stockLot', 'id', 1, 'good', 'flour', 'quantity', q, 'value', q * 10)) else '[]'::jsonb end);
$$;
create function pg_temp.held() returns bigint language sql as $$
  select coalesce(sum(quantity), 0)::bigint from public.player_holdings where owner_id = pg_temp.id('seller') and good = 'flour';
$$;

insert into public.player_market_base_prices (country_code, subject, price) values ('NO', 'good:flour', 10)
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare lid uuid; msg text; q int;
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform pg_temp.sync(1, 100);
  lid := (public.player_market_create('goods', 'NO', 'flour', '[]', 80, 10, null, null, 10) ->> 'id')::uuid;
  perform pg_temp.sync(2, 100);
  if pg_temp.held() <> 100 then raise exception 'listed goods were counted twice: %', pg_temp.held(); end if;
  perform pg_temp.sync(3, 30);
  if pg_temp.held() <> 30 then raise exception 'held % after the stock went down', pg_temp.held(); end if;
  select quantity into q from public.player_market_listings where id = lid;
  if q <> 30 then raise exception 'listing still offers %', q; end if;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  begin
    perform pg_temp.pmb(lid, gen_random_uuid(), 80);
  exception when others then msg := sqlerrm;
  end;
  if msg is null or msg not like 'quantity_unavailable%' then raise exception 'gone goods could be bought: %', coalesce(msg, 'bought'); end if;
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform pg_temp.sync(4, 0);
  if (select status from public.player_market_listings where id = lid) <> 'withdrawn' then raise exception 'empty listing stayed up'; end if;
end $$;
