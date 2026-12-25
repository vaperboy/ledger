\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, cc, now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.free(p_area int, p_skip int default 0, p_kind text default null) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and (p_kind is null or p.kind = p_kind)
     and p.role not in ('home', 'public') and not p.starter and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot offset p_skip limit 1;
$$;

create function pg_temp.home(k bigint) returns uuid language sql as $$
  select (public.home_list(gen_random_uuid(), k, 'nordic.4', 'NO', 'oslo', 'Home ' || k, 6000000, '{"buildingID":1}'::jsonb) ->> 'id')::uuid;
$$;

create function pg_temp.own(u uuid, k bigint, v numeric default 6000000) returns void language sql as $$
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (u, 'building', k, 1, v);
$$;

create function pg_temp.auction(seller uuid, buyer uuid, k bigint) returns uuid language plpgsql as $$
declare l uuid;
begin
  perform pg_temp.own(seller, k);
  perform pg_temp.as_user(seller);
  l := pg_temp.home(k);
  update public.home_listings set method = 'auction', reserve = price, ends_at = now() + interval '1 day' where id = l;
  perform pg_temp.as_user(buyer);
  perform public.sale_bid('home', l, 6500000, gen_random_uuid());
  return l;
end $$;

create function pg_temp.win(l uuid) returns void language plpgsql as $$
begin
  update public.home_listings set ends_at = now() - interval '1 second' where id = l;
  perform private.sales_tick();
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Sale'); ben uuid := pg_temp.mk('Ben Sale'); l uuid; bal numeric; req uuid; other uuid;
begin
  l := pg_temp.auction(ann, ben, 1);
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.player_market_create(''buildingForSale'', ''NO'', null, ''[{"kind":"building","id":1}]'', 1, 6000000, null, null, null, %L)', gen_random_uuid()), 'listed_elsewhere');
  perform pg_temp.fails(format('select public.sale_repossess(''building'', 1, ''NO'', %L, null, null, null, null)', gen_random_uuid()), 'listed_elsewhere');
  bal := private.money_balance(ben) + (select coalesce(sum(held), 0) from public.private_offers where buyer_id = ben);
  perform pg_temp.win(l);
  if (select status from public.home_listings where id = l) <> 'agreed' then raise exception 'not agreed'; end if;
  perform pg_temp.fails(format('select public.player_market_create(''buildingForSale'', ''NO'', null, ''[{"kind":"building","id":1}]'', 1, 6000000, null, null, null, %L)', gen_random_uuid()), 'listed_elsewhere');
  delete from public.player_holdings where owner_id = ann and kind = 'building' and item_id = 1;
  update public.home_listings set due_at = now() - interval '1 second' where id = l;
  perform private.sales_tick();
  if private.money_balance(ben) <> bal then raise exception 'the winner lost % because the seller got rid of the home', bal - private.money_balance(ben); end if;

  l := pg_temp.auction(ann, ben, 2);
  bal := private.money_balance(ben) + (select coalesce(sum(held), 0) from public.private_offers where buyer_id = ben and held > 0);
  perform pg_temp.win(l);
  update public.home_listings set due_at = now() - interval '1 second' where id = l;
  perform private.sales_tick();
  if private.money_balance(ben) >= bal then raise exception 'a winner who does not pay must still lose the down payment'; end if;

  perform pg_temp.own(ann, 3);
  perform pg_temp.own(ann, 4);
  perform pg_temp.as_user(ann);
  req := gen_random_uuid();
  other := (public.home_list(req, 3, 'nordic.4', 'NO', 'oslo', 'Three', 6000000, '{"buildingID":3}'::jsonb) ->> 'id')::uuid;
  perform pg_temp.fails(format('select public.sale_repossess(''home'', 4, ''NO'', %L, ''{}'', ''nordic.4'', ''oslo'', ''Four'')', req), 'invalid_request');
  if (select forced or price <> 6000000 from public.home_listings where id = other) then raise exception 'another listing was rewritten'; end if;

  perform pg_temp.own(ann, 5);
  perform pg_temp.fails(format('select public.sale_list_place(%L, ''building'', 5, ''NO'', 6000000, jsonb_build_object(''k'', ''building'', ''d'', jsonb_build_object(''x'', repeat(''a'', 50000))))', gen_random_uuid()), 'invalid_listing');
end $$;
