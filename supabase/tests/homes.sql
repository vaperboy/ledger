\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.sell(k uuid, b bigint, price numeric, title text default 'Home') returns jsonb language sql as $$
  select public.home_list(k, b, 'nordic.4', 'NO', 'oslo', title, price, '{"buildingID":1}'::jsonb);
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Home'); ben uuid := pg_temp.mk('Ben Home'); cat uuid := pg_temp.mk('Cat Home');
  k uuid := gen_random_uuid(); b uuid := gen_random_uuid(); r jsonb; lid uuid; n uuid; before numeric; after numeric;
begin
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ann, 'building', 11, 1, 6000000), (ann, 'building', 12, 1, 6000000), (ann, 'building', 13, 1, 1000000);

  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.home_browse()', 'not_signed_in');

  perform pg_temp.as_user(ann);
  r := public.home_terms(11, 'nordic.4', 'NO');
  if (r ->> 'value')::numeric <> 6000000 or (r ->> 'low')::numeric <> 5100000 or (r ->> 'high')::numeric <> 7200000 then raise exception 'terms %', r; end if;
  perform pg_temp.fails('select public.home_terms(99, ''nordic.4'', ''NO'')', 'not_held');
  perform pg_temp.fails('select public.home_terms(13, ''nordic.4'', ''NO'')', 'wrong_design');
  perform pg_temp.fails('select public.home_terms(11, ''europe.4'', ''NO'')', 'invalid_home');
  perform pg_temp.fails('select public.home_terms(11, ''nordic.9'', ''NO'')', 'invalid_home');
  perform pg_temp.fails(format('select public.home_list(%L, 13, ''nordic.5'', ''NO'', ''oslo'', ''Home'', 1000000, ''{}''::jsonb)', gen_random_uuid()), 'wrong_design');
  perform pg_temp.fails(format('select pg_temp.sell(%L, 11, 5099999)', gen_random_uuid()), 'outside_band');
  perform pg_temp.fails(format('select pg_temp.sell(%L, 11, 7200001)', gen_random_uuid()), 'outside_band');
  perform pg_temp.fails(format('select pg_temp.sell(%L, 99, 6000000)', gen_random_uuid()), 'not_held');
  perform pg_temp.fails(format('select pg_temp.sell(%L, 11, 1000000)', gen_random_uuid()), 'outside_band');
  perform pg_temp.fails(format('select pg_temp.sell(%L, 11, 60000000)', gen_random_uuid()), 'outside_band');
  perform pg_temp.fails(format('select pg_temp.sell(%L, 11, 6000000, ''Shit house'')', gen_random_uuid()), 'text_not_allowed');
  r := pg_temp.sell(k, 11, 6000000);
  lid := (r ->> 'id')::uuid;
  r := pg_temp.sell(k, 11, 6000000);
  if not (r ->> 'duplicate')::boolean or (r ->> 'id')::uuid <> lid then raise exception 'listing not repeatable %', r; end if;
  perform pg_temp.fails(format('select public.home_buy(%L, %L)', lid, gen_random_uuid()), 'own_listing');
  if jsonb_array_length(public.home_browse('NO')) <> 0 then raise exception 'own home shown'; end if;

  perform pg_temp.as_user(ben);
  if jsonb_array_length(public.home_browse('NO')) <> 1 or public.home_browse('NO') -> 0 ->> 'design' <> 'nordic.4' then raise exception 'home not shown'; end if;
  perform pg_temp.fails(format('select public.home_buy(%L, %L)', lid, b), 'insufficient_funds');
  perform pg_temp.fund(ben, 10000000);
  before := private.money_balance(ben);
  r := public.home_buy(lid, b);
  if (r ->> 'status') <> 'sold' or (r ->> 'duplicate')::boolean then raise exception 'buy %', r; end if;
  r := public.home_buy(lid, b);
  if not (r ->> 'duplicate')::boolean then raise exception 'buy not repeatable'; end if;
  after := private.money_balance(ben);
  if before - after <> 6000000 then raise exception 'paid %', before - after; end if;
  if jsonb_array_length(public.home_browse('NO')) <> 0 then raise exception 'sold home still shown'; end if;
  if exists (select 1 from public.player_holdings where owner_id = ann and item_id = 11) then raise exception 'seller still holds'; end if;
  perform public.home_confirm(lid, 501);
  perform public.home_confirm(lid, 501);
  perform pg_temp.fails(format('select public.home_confirm(%L, 502)', lid), 'invalid_request');
  if (select count(*) from public.player_holdings where owner_id = ben and kind = 'building' and item_id = 501) <> 1 then raise exception 'buyer does not hold'; end if;
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.home_buy(%L, %L)', lid, gen_random_uuid()), 'gone');

  perform pg_temp.as_user(ann);
  r := pg_temp.sell(gen_random_uuid(), 12, 6000000);
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.home_buy(%L, %L)', r ->> 'id', gen_random_uuid()), 'pair_limit');

  if not exists (select 1 from public.settlements where recipient_id = ann and kind = 'home_sale' and (meta ->> 'price')::numeric = 6000000 and (meta ->> 'fee')::numeric = 240000) then
    raise exception 'sale notice'; end if;
  perform pg_temp.as_user(ann);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ann, 'building', 11, 1, 6000000);
  perform pg_temp.fails(format('select pg_temp.sell(%L, 11, 6000000)', gen_random_uuid()), 'not_held');
  perform pg_temp.as_user(ben);
  perform public.home_share('b501', '{"title":"Hill View"}');
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.home_visit(%L)', ben), 'not_found');
  insert into public.friendships (requester_id, addressee_id, status) values (cat, ben, 'accepted');
  if jsonb_array_length(public.home_visit(ben)) <> 1 then raise exception 'no visit'; end if;
  r := public.home_like(ben, 'b501', 'living');
  r := public.home_like(ben, 'b501', 'living');
  if (r ->> 'likes')::int <> 1 then raise exception 'liked twice %', r; end if;
  perform pg_temp.fails(format('select public.home_note(%L, %L, ''b501'', ''shit'')', gen_random_uuid(), ben), 'text_not_allowed');
  k := gen_random_uuid();
  n := (public.home_note(k, ben, 'b501', 'Lovely garden') ->> 'id')::uuid;
  if not (public.home_note(k, ben, 'b501', 'Lovely garden') ->> 'duplicate')::boolean then raise exception 'note twice'; end if;
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.home_like(%L, ''b501'', ''living'')', ben), 'own_listing');
  perform public.home_note_report(n);
  perform public.home_note_report(n);
  if (select count(*) from public.reports where reporter_id = ben) <> 1 then raise exception 'report count'; end if;
  insert into public.blocks (blocker_id, blocked_id) values (ben, cat);
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.home_visit(%L)', ben), 'not_found');
  perform pg_temp.as_user(ben);
  perform public.home_note_remove(n);
  if exists (select 1 from public.home_notes) then raise exception 'note stayed'; end if;

  perform pg_temp.as_user(cat);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (cat, 'building', 31, 1, 6000000);
  perform pg_temp.fails('select public.home_rent_publish(gen_random_uuid(), 31, ''europe.4'', ''NO'', ''oslo'', ''Centre'', ''Home'', 33000)', 'invalid_home');
  perform pg_temp.fails('select public.home_rent_publish(gen_random_uuid(), 99, ''nordic.4'', ''NO'', ''oslo'', ''Centre'', ''Home'', 33000)', 'not_held');
  k := gen_random_uuid();
  r := public.home_rent_publish(k, 31, 'nordic.4', 'NO', 'oslo', 'Centre', 'Home', 33000);
  if r ->> 'design' <> 'nordic.4' or r ->> 'kind' <> 'buildingForRent' then raise exception 'rent %', r; end if;
  if public.home_rent_publish(k, 31, 'nordic.4', 'NO', 'oslo', 'Centre', 'Home', 33000) ->> 'id' <> r ->> 'id' then raise exception 'rent twice'; end if;
  perform pg_temp.as_user(ann);
  if (select count(*) from jsonb_array_elements(public.player_market_browse('NO', 'buildingForRent')) e where e ->> 'design' = 'nordic.4' and not (e ->> 'mine')::boolean) <> 1 then
    raise exception 'rent not shown';
  end if;
end $$;
