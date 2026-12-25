\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;

do $$
declare n int;
begin
  select count(*) into n from (
    select t.good, a.code as a, b.code as b
      from private.trade_goods t
      cross join private.trade_countries a
      cross join private.trade_countries b
      cross join lateral private.trade_quote(a.code, b.code, t.good) x
      cross join lateral private.trade_quote(b.code, a.code, t.good) y
     where a.code < b.code
       and (x.price - x.freight - x.duty) / (private.trade_price(a.code, t.good) * 1.25)
         * (y.price - y.freight - y.duty) / (private.trade_price(b.code, t.good) * 1.25) >= 1) bad;
  if n <> 0 then raise exception 'a round trip earns money: %', n; end if;
end $$;

create function pg_temp.stock(u uuid, g text, n int, item bigint) returns void language sql as $$
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (u, 'stockLot', item, g, n, n);
$$;
create function pg_temp.held(u uuid, g text) returns numeric language sql as $$
  select coalesce(sum(quantity), 0) from public.player_holdings where owner_id = u and good = g;
$$;
create function pg_temp.sell(u uuid, req uuid, f text, t text, g text, n numeric) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.sell_exports(req, jsonb_build_array(jsonb_build_object('good', g, 'from', f, 'to', t, 'units', n)));
end $$;

do $$
declare
  a uuid := pg_temp.mk('Ada');
  b uuid := pg_temp.mk('Bo');
  first uuid := gen_random_uuid();
  r jsonb;
  again jsonb;
  room numeric;
  held numeric;
  cash numeric;
begin
  perform pg_temp.as_user(a);
  r := public.export_quotes('NO');
  if not (r #> '{goods,grain,0}') ?& array['to', 'price', 'freight', 'duty', 'days', 'room'] then raise exception 'no grain quote: %', r -> 'goods' -> 'grain'; end if;
  room := private.trade_room(a, 'DE', 'grain');
  perform private.money_wallet(a);
  cash := private.money_balance(a);
  r := pg_temp.sell(a, gen_random_uuid(), 'NO', 'DE', 'grain', 100);
  if r -> 'lines' <> '[]'::jsonb or private.money_balance(a) <> cash then raise exception 'goods the server does not hold were paid: %', r; end if;

  perform pg_temp.stock(a, 'grain', room::int + 500, 1);
  r := pg_temp.sell(a, first, 'NO', 'DE', 'grain', 1000000000);
  if (r #>> '{lines,0,units}')::numeric <> room then raise exception 'one account is capped at %: %', room, r; end if;
  if private.money_balance(a) <> cash then raise exception 'money was paid before the goods arrived: % % %', cash, private.money_balance(a), r; end if;
  if (r #>> '{lines,0,days}')::int <> (select q.days from private.trade_quote('NO', 'DE', 'grain') q)
     or (r #>> '{lines,0,arrivesAt}')::bigint <> extract(epoch from now() + make_interval(days => (r #>> '{lines,0,days}')::int))::bigint then raise exception 'no arrival time: %', r; end if;
  if private.trade_arrivals() <> 0 or private.money_balance(a) <> cash then raise exception 'paid while at sea'; end if;
  update private.trade_shipments set arrives_at = now() - interval '1 second' where user_id = a;
  if private.trade_arrivals() <> 1 then raise exception 'the due shipment was not paid'; end if;
  if private.money_balance(a) <> cash + (r ->> 'amount')::numeric then raise exception 'the wallet does not hold the answer: % % %', cash, private.money_balance(a), r; end if;
  if private.trade_arrivals() <> 0 or private.money_balance(a) <> cash + (r ->> 'amount')::numeric then raise exception 'a shipment was paid twice'; end if;
  if (select count(*) from public.settlements s where s.recipient_id = a and s.kind = 'export_sale' and s.applied and s.meta ->> 'shipment' = r #>> '{lines,0,shipment}' and s.amount = (r ->> 'amount')::numeric) <> 1 then
    raise exception 'the game is not told what arrived';
  end if;
  if (r ->> 'amount')::numeric <> round(room * ((r #>> '{lines,0,price}')::numeric - (r #>> '{lines,0,freight}')::numeric - (r #>> '{lines,0,duty}')::numeric), 2) then raise exception 'the server price is not what was paid: %', r; end if;
  if pg_temp.held(a, 'grain') <> 500 then raise exception 'the sold goods stayed: %', pg_temp.held(a, 'grain'); end if;
  cash := private.money_balance(a);
  again := pg_temp.sell(a, first, 'NO', 'DE', 'grain', 1000000000);
  if again <> r or private.money_balance(a) <> cash or pg_temp.held(a, 'grain') <> 500 then raise exception 'a replay paid twice: %', again; end if;
  r := pg_temp.sell(a, gen_random_uuid(), 'NO', 'DE', 'grain', 100);
  if r -> 'lines' <> '[]'::jsonb or private.money_balance(a) <> cash or pg_temp.held(a, 'grain') <> 500 then raise exception 'the cap is per week: %', r; end if;
  r := pg_temp.sell(a, gen_random_uuid(), 'DE', 'NO', 'grain', 100);
  if r -> 'lines' <> '[]'::jsonb or private.money_balance(a) <> cash then raise exception 'the same week round trip is refused: %', r; end if;
  r := public.export_quotes('DE');
  if exists (select 1 from jsonb_array_elements(coalesce(r #> '{goods,grain}', '[]')) e where e ->> 'to' = 'NO') then raise exception 'the way back is quoted: %', r #> '{goods,grain}'; end if;
  r := public.sell_exports(gen_random_uuid(), '[{"good":"grain","from":"NO","to":"NO","units":5},{"good":"nothing","from":"NO","to":"DE","units":5},{"good":"grain","from":"NO","to":"SE","units":-5},{"good":"grain","from":"NO","to":"SE","units":"9"}]');
  if r -> 'lines' <> '[]'::jsonb or private.money_balance(a) <> cash or pg_temp.held(a, 'grain') <> 500 then raise exception 'bad lines pass: %', r; end if;

  held := private.trade_supply('DE', 'grain');
  if held <> room then raise exception 'the market sees % not %', held, room; end if;
  perform pg_temp.stock(b, 'grain', 40, 2);
  r := pg_temp.sell(b, first, 'DE', 'NO', 'grain', 1000000000);
  if (r #>> '{lines,0,units}')::numeric <> 40 or r::text like '%' || a::text || '%' then raise exception 'a second account is capped at what it holds: %', r; end if;
  if (select count(*) from private.trade_exports where user_id = a) <> 1 or private.money_balance(a) <> cash then raise exception 'the second account changed the first'; end if;
end $$;

do $$
declare before numeric; after numeric;
begin
  perform private.goods_market_update();
  select supply into after from private.goods_prices where country_code = 'DE' and good = 'grain';
  update private.goods_prices set updated_at = now() - interval '2 days' where country_code in ('DE', 'FR') and good = 'grain';
  perform private.goods_market_update();
  select supply / baseline into after from private.goods_prices where country_code = 'DE' and good = 'grain';
  select supply / baseline into before from private.goods_prices where country_code = 'FR' and good = 'grain';
  if not after > before then raise exception 'exports do not add supply where they land: % %', after, before; end if;
end $$;
