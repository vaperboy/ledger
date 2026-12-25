create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, level, game_week) values (u, nm, true, now() - interval '40 days', 40, 500);
  return u;
end $$;
create function pg_temp.fails(q text, code text) returns void language plpgsql as $$
begin
  begin
    execute q;
  exception when others then
    if sqlerrm like code || '%' then return; end if;
    raise;
  end;
  raise exception 'expected % but the call worked: %', code, q;
end $$;

do $$
declare bea uuid := pg_temp.mk_player('Bea Brink'); nor uuid := pg_temp.mk_player('Nora North'); ada uuid := pg_temp.mk_player('Ada Ames'); got jsonb;
begin
  insert into public.admins (user_id) values (ada);
  got := public.storefront_rules();
  if got <> '[{"lookTrade": false, "paidBoxes": false, "storefront": "BEL"}, {"lookTrade": false, "paidBoxes": false, "storefront": "NLD"}]'::jsonb then
    raise exception 'defaults %', got; end if;
  perform pg_temp.as_user(bea);
  perform public.set_storefront('BEL');
  perform pg_temp.fails('select public.set_storefront(''be'')', 'invalid_input');
  perform pg_temp.fails('select public.admin_set_storefront_rule(''BEL'', true, true)', 'not_admin');
  if private.storefront_allows(bea, 'boxes') or private.storefront_allows(bea, 'look') then raise exception 'open in BEL'; end if;
  if not private.storefront_allows(nor, 'boxes') or not private.storefront_allows(nor, 'look') then raise exception 'closed by default'; end if;
  perform pg_temp.fails(format('select private.store_spend(%L, 10, ''box'', ''cabinet:r1'')', bea), 'boxes_unavailable');
  perform pg_temp.fails(format('select private.store_spend(%L, 10, ''bundle'', ''b'')', bea), 'boxes_unavailable');
  perform pg_temp.fails(format('select private.store_spend(%L, 10, ''starter'', ''starter'')', bea), 'boxes_unavailable');
  begin
    perform private.store_spend(bea, 10, 'box', 'cabinet:xray:r1');
  exception when others then
    if sqlerrm like 'boxes_unavailable%' then raise; end if;
  end;
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (bea, 'outfit.suit', 'box');
  perform pg_temp.fails(format('insert into public.look_listings (look_id, seller_id, method, price, ends_at) values (''outfit.suit'', %L, ''price'', 10, now() + interval ''1 day'')', bea), 'look_trade_unavailable');

  perform pg_temp.as_user(ada);
  got := public.admin_set_storefront_rule('BEL', true, true);
  if not private.storefront_allows(bea, 'boxes') or not private.storefront_allows(bea, 'look') then raise exception 'switch did nothing'; end if;
  perform public.admin_set_storefront_rule('BRA', false, true);
  if (select count(*) from public.storefront_rules) <> 3 then raise exception 'count'; end if;
  perform pg_temp.as_user(bea);
  perform public.delete_my_account();
  if exists (select 1 from private.player_storefronts where user_id = bea) then raise exception 'storefront kept after deletion'; end if;
end $$;
