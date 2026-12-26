create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  return u;
end $$;
create temp table who (seller uuid, friend uuid, other uuid);
insert into who values (pg_temp.mk('Sia'), pg_temp.mk('Fred'), pg_temp.mk('Otto'));
insert into public.player_holdings (owner_id, kind, item_id, quantity, value) select seller, 'plot', 1, 1, 1000 from who union all select seller, 'plot', 2, 1, 1000 from who;
grant select on who to authenticated;
insert into public.player_market_listings (seller_id, kind, country_code, currency, quantity_listed, quantity, unit_price, expires_at, assets, asset_keys, method, to_id, reserve)
  select seller, 'plot', 'NO', 'NOK', 1, 1, 1000, now() + interval '1 day', '[{"kind":"plot","id":1}]'::jsonb, array['plot:1'], 'private', friend, null from who
  union all
  select seller, 'plot', 'NO', 'NOK', 1, 1, 1000, now() + interval '1 day', '[{"kind":"plot","id":2}]'::jsonb, array['plot:2'], 'auction', null, 1700 from who;

select pg_temp.as_user((select other from who));
set local role authenticated;
do $$
declare n int; msg text; r numeric;
begin
  select count(id) into n from public.player_market_listings where method = 'private';
  if n <> 0 then raise exception 'a stranger reads a private sale'; end if;
  begin
    select reserve into r from public.player_market_listings where method = 'auction';
  exception when insufficient_privilege then msg := 'denied';
  end;
  if msg is distinct from 'denied' then raise exception 'a bidder reads the hidden reserve: %', r; end if;
  if (select count(id) from public.player_market_listings where method = 'auction') <> 1 then raise exception 'a public sale disappeared'; end if;
end $$;
select pg_temp.as_user((select friend from who));
do $$
begin
  if (select count(id) from public.player_market_listings where method = 'private') <> 1 then raise exception 'the invited buyer lost the private sale'; end if;
end $$;
reset role;
