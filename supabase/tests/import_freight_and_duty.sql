\ir fixtures/market.sql
do $$
declare got numeric; want numeric; u uuid := gen_random_uuid(); board jsonb; row jsonb;
begin
  got := private.goods_import_landed(1000, 'cement');
  want := 1000 + 0.7 * private.pm_num('trade.freight_regional') + 1000 * private.pm_num('trade.handling') + 1000 * private.pm_num('trade.duty_processed');
  if got <> round(want, 4) then raise exception 'cement does not pay freight and duty: % %', got, want; end if;
  if private.goods_import_landed(1000, 'power') <> 1000 then raise exception 'a service pays no freight'; end if;
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, 'Ada', true, now() - interval '40 days', 'NO', now());
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  perform private.goods_market_update();
  board := public.goods_market('NO');
  select e into row from jsonb_array_elements(board -> 'goods') e where e ->> 'good' = 'cement';
  if row is null or (row ->> 'importPrice')::numeric <> private.goods_import_landed((row ->> 'price')::numeric, 'cement') then
    raise exception 'the market board does not quote the landed price: %', row;
  end if;
end $$;
