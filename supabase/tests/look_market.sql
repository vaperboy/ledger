create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text, gold int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, level, created_at) values (u, nm, true, 10, now() - interval '40 days');
  perform private.store_credit(u, gold, 'test', '');
  insert into public.device_tokens (token, user_id, environment, categories) values (replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['auction', 'bid', 'property']);
  return u;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.held(u uuid) returns int language sql as $$ select coalesce((select held from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.all_gold() returns bigint language sql as $$ select coalesce(sum(balance - debt), 0) from public.gold_wallets $$;
create function pg_temp.give(u uuid, look text, src text) returns void language sql as $$ insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (u, look, src) $$;
create function pg_temp.owner(look text) returns uuid[] language sql as $$ select array_agg(user_id order by user_id) from public.cosmetic_grants where cosmetic_id = look $$;

create function pg_temp.expect_error(q text, code text) returns void language plpgsql as $$
begin
  execute q;
  raise exception 'expected % but the call worked: %', code, q;
exception when others then
  if sqlerrm not like code || '%' then raise; end if;
end $$;

create function pg_temp.listing(r jsonb, i text) returns jsonb language sql as $$ select e from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = i $$;
create function pg_temp.own(r jsonb, l text) returns text language sql as $$ select e ->> 'state' from jsonb_array_elements(r -> 'own') e where e ->> 'look' = l $$;

do $$
declare s uuid := pg_temp.mk_player('Sela Seller', 100); b uuid := pg_temp.mk_player('Bo Buyer', 1000); c uuid := pg_temp.mk_player('Cy Bidder', 1000); d uuid := pg_temp.mk_player('Dee Late', 1000);
        k uuid := pg_temp.mk_player('Kin Linked', 1000); n uuid := pg_temp.mk_player('Nia New', 1000); r jsonb; lot text; g int; total bigint; x text; i int; f text;
begin
  perform pg_temp.give(s, 'outfit.navypin', 'store');
  perform pg_temp.give(s, 'gold.flair.bull', 'box');
  perform pg_temp.give(s, 'hair.afro', 'store');

  perform pg_temp.as_user(s);
  update public.profiles set avatar_look = 'round,afro,2,navypin|bd=gold.backdrop.aurora|fl=gold.flair.bull' where profiles.id = s;

  perform pg_temp.expect_error('select public.look_list(''outfit.astronaut'', 600, ''price'', null, ''req-00001'')', 'not_yours');
  foreach x in array array['pass', 'collection', 'mission', 'gift', 'plan', 'admin', 'import', 'legacy_free', 'season'] loop
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (s, 'card.burgundy', x);
    perform pg_temp.expect_error('select public.look_list(''card.burgundy'', 20, ''price'', null, ''req-src-' || x || ''')', 'auction_bound');
    delete from public.cosmetic_grants where user_id = s and cosmetic_id = 'card.burgundy';
  end loop;
  perform pg_temp.give(s, 'outfit.hoodie', 'store');
  perform pg_temp.expect_error('select public.look_list(''outfit.hoodie'', 20, ''price'', null, ''req-00002'')', 'auction_bound');
  perform pg_temp.give(s, 'gold.flair.aurora', 'box');
  insert into private.store_club (month, cosmetic_id) values ('2031-01', 'gold.flair.aurora');
  perform pg_temp.expect_error('select public.look_list(''gold.flair.aurora'', 20, ''price'', null, ''req-00003'')', 'auction_bound');

  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 29, ''price'', null, ''req-00004'')', 'look_price');
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 121, ''price'', null, ''req-00005'')', 'look_price');
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', -5, ''price'', null, ''req-00006'')', 'look_price');
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', null, ''price'', null, ''req-00007'')', 'invalid_listing');
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 60, ''auction'', 5, ''req-00008'')', 'invalid_listing');

  r := public.look_list('outfit.navypin', 50, 'price', null, 'req-list-1');
  lot := r ->> 'listing';
  if pg_temp.own(r, 'outfit.navypin') <> 'listed' then raise exception 'listed look not locked: %', r -> 'own'; end if;
  if r -> 'state' -> 'cosmetics' ? 'outfit.navypin' then raise exception 'a listed look is still wearable'; end if;
  if not r -> 'state' -> 'listedLooks' ? 'outfit.navypin' then raise exception 'listed look not named'; end if;
  if (select avatar_look from public.profiles where profiles.id = s) <> 'round,afro,2,shirt|bd=gold.backdrop.aurora|fl=gold.flair.bull' then raise exception 'listed look still worn: %', (select avatar_look from public.profiles where profiles.id = s); end if;
  update public.profiles set avatar_look = 'round,afro,2,navypin' where profiles.id = s;
  if (select avatar_look from public.profiles where profiles.id = s) <> 'round,afro,2,shirt' then raise exception 'a listed look could be put on again'; end if;
  if (public.look_list('outfit.navypin', 50, 'price', null, 'req-list-1') ->> 'listing') <> lot then raise exception 'a repeated request made a new listing'; end if;
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 50, ''price'', null, ''req-list-2'')', 'look_listed');
  begin
    insert into public.look_listings (look_id, seller_id, method, price, ends_at) values ('outfit.navypin', s, 'price', 50, now() + interval '1 day');
    raise exception 'two live listings of one look';
  exception when unique_violation then null; end;
  perform pg_temp.expect_error(format('select public.look_buy(%L, 50, ''req-self-1'')', lot), 'seller_cannot_bid');

  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 1, ''req-buy-01'')', lot), 'price_changed');
  perform pg_temp.expect_error(format('select public.look_buy(%L, null, ''req-buy-02'')', lot), 'price_changed');
  perform pg_temp.expect_error(format('select public.look_cancel(%L, ''req-steal-1'')', lot), 'look_gone');
  perform pg_temp.expect_error(format('select public.look_bid(%L, 60, ''req-bid-00'')', lot), 'look_gone');
  total := pg_temp.all_gold();
  g := pg_temp.gold(b);
  r := public.look_buy(lot::uuid, 50, 'req-buy-03');
  if not exists (select 1 from public.push_outbox where user_id = s and category = 'auction' and title like 'Your % sold') then raise exception 'sold look not told'; end if;
  if g - pg_temp.gold(b) <> 50 then raise exception 'buyer paid %', g - pg_temp.gold(b); end if;
  if pg_temp.gold(s) <> 147 then raise exception 'seller has % instead of 147', pg_temp.gold(s); end if;
  if total - pg_temp.all_gold() <> 3 then raise exception 'the fee was not burned: %', total - pg_temp.all_gold(); end if;
  if pg_temp.owner('outfit.navypin') <> array[b] then raise exception 'the look is not with the buyer alone'; end if;
  if not r -> 'state' -> 'cosmetics' ? 'outfit.navypin' then raise exception 'buyer cannot wear it'; end if;
  perform public.look_buy(lot::uuid, 50, 'req-buy-03');
  if g - pg_temp.gold(b) <> 50 then raise exception 'the same request charged twice'; end if;
  perform pg_temp.expect_error(format('select public.look_buy(%L, 50, ''req-buy-04'')', lot), 'look_gone');
  perform pg_temp.as_user(c);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 50, ''req-buy-05'')', lot), 'look_gone');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 50, ''price'', null, ''req-gone-1'')', 'not_yours');
  perform pg_temp.expect_error(format('select public.look_cancel(%L, ''req-gone-2'')', lot), 'look_gone');
  if not private.store_state_for(s) -> 'soldLooks' ? 'outfit.navypin' then raise exception 'sold look not named'; end if;
  update public.profiles set avatar_look = 'round,afro,2,navypin' where profiles.id = s;
  if (select avatar_look from public.profiles where profiles.id = s) <> 'round,afro,2,shirt' then raise exception 'a sold look could be worn'; end if;

  perform pg_temp.as_user(b);
  if pg_temp.own(public.look_market(), 'outfit.navypin') <> 'free' then raise exception 'a bought look cannot be sold on'; end if;

  perform pg_temp.as_user(s);
  lot := public.look_list('hair.afro', 60, 'price', null, 'req-list-3') ->> 'listing';
  r := public.look_cancel(lot::uuid, 'req-cancel-1');
  if pg_temp.own(r, 'hair.afro') <> 'free' or not r -> 'state' -> 'cosmetics' ? 'hair.afro' then raise exception 'the look did not come back'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-06'')', lot), 'look_gone');

  perform pg_temp.as_user(s);
  lot := public.look_list('hair.afro', 60, 'price', null, 'req-list-4') ->> 'listing';
  update public.profiles set link_key = (select link_key from public.profiles where profiles.id = s) where profiles.id = k;
  perform pg_temp.as_user(k);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-07'')', lot), 'linked_account');
  update public.profiles set created_at = now() - interval '1 day' where profiles.id = n;
  perform pg_temp.as_user(n);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-08'')', lot), 'look_account_new');
  update public.profiles set created_at = now() - interval '40 days' where profiles.id = n;
  update public.gold_wallets set balance = 40 where user_id = n;
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-09'')', lot), 'not_enough_gold:20');
  update public.gold_wallets set balance = 100, held = 60 where user_id = n;
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-10'')', lot), 'not_enough_gold:20');
  update public.gold_wallets set held = 0, debt = 5 where user_id = n;
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-11'')', lot), 'in_debt');
  update public.gold_wallets set debt = 0 where user_id = n;
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id, gold) values ('look-t1', n, 'gold', 'look-t1', 90);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''req-buy-12'')', lot), 'look_gold_new');
  perform pg_temp.give(n, 'card.burgundy', 'store');
  perform pg_temp.expect_error('select public.look_list(''card.burgundy'', 20, ''price'', null, ''req-held-1'')', 'look_held');
  update public.store_transactions set granted_at = now() - interval '8 days' where user_id = n;
  perform public.look_list('card.burgundy', 20, 'price', null, 'req-held-2');
  perform public.look_buy(lot::uuid, 60, 'req-buy-13');
  if pg_temp.owner('hair.afro') <> array[n] then raise exception 'old purchase still held'; end if;

  perform pg_temp.as_user(b);
  perform pg_temp.give(b, 'gold.flair.bull', 'store');
  perform pg_temp.as_user(s);
  lot := public.look_list('gold.flair.bull', 40, 'auction', 6, 'req-auct-1') ->> 'listing';
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.look_bid(%L, 60, ''req-bid-01'')', lot), 'already_owned');
  delete from public.cosmetic_grants where user_id = b and cosmetic_id = 'gold.flair.bull';
  perform pg_temp.expect_error(format('select public.look_buy(%L, 40, ''req-bid-02'')', lot), 'look_gone');
  perform pg_temp.expect_error(format('select public.look_bid(%L, 39, ''req-bid-03'')', lot), 'auction_low');
  perform pg_temp.expect_error(format('select public.look_bid(%L, 121, ''req-bid-04'')', lot), 'look_price');
  g := pg_temp.gold(b);
  perform public.look_bid(lot::uuid, 40, 'req-bid-05');
  if pg_temp.held(b) <> 40 or pg_temp.gold(b) <> g then raise exception 'the bid was not set aside'; end if;
  perform pg_temp.expect_error(format('select public.look_bid(%L, 60, ''req-bid-06'')', lot), 'already_leading');
  update public.gold_wallets set balance = 40 where user_id = b;
  perform pg_temp.expect_error('select public.store_buy(''cosmetic'', ''card.burgundy'', ''req-spend-1'')', 'not_enough_gold');
  update public.gold_wallets set balance = g where user_id = b;
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.look_cancel(%L, ''req-cancel-2'')', lot), 'has_bids');
  perform pg_temp.expect_error(format('select public.look_bid(%L, 60, ''req-bid-07'')', lot), 'seller_cannot_bid');
  perform pg_temp.as_user(c);
  perform pg_temp.expect_error(format('select public.look_bid(%L, 41, ''req-bid-08'')', lot), 'auction_low');
  update public.look_listings set ends_at = now() + interval '30 seconds' where look_listings.id = lot::uuid;
  r := public.look_bid(lot::uuid, 45, 'req-bid-09');
  if pg_temp.held(b) <> 0 or pg_temp.held(c) <> 45 then raise exception 'outbid gold still held'; end if;
  if (select ends_at from public.look_listings where look_listings.id = lot::uuid) <> now() + interval '45 seconds' then raise exception 'late bid did not add time'; end if;
  if not (pg_temp.listing(r, lot) ->> 'leading')::boolean then raise exception 'leader not shown'; end if;
  perform private.look_tick();
  if (select status from public.look_listings where look_listings.id = lot::uuid) <> 'live' then raise exception 'finished early'; end if;
  update public.look_listings set ends_at = now() - interval '1 second' where look_listings.id = lot::uuid;
  perform pg_temp.as_user(d);
  perform pg_temp.expect_error(format('select public.look_bid(%L, 80, ''req-bid-10'')', lot), 'look_gone');
  g := pg_temp.gold(s);
  total := pg_temp.all_gold();
  perform private.look_tick();
  perform private.look_tick();
  if pg_temp.owner('gold.flair.bull') <> array[c] or pg_temp.gold(c) <> 955 or pg_temp.held(c) <> 0 or pg_temp.gold(s) - g <> 42 or total - pg_temp.all_gold() <> 3 then
    raise exception 'auction settled wrong: % % % %', pg_temp.owner('gold.flair.bull'), pg_temp.gold(c), pg_temp.held(c), pg_temp.gold(s) - g;
  end if;

  perform pg_temp.as_user(c);
  lot := public.look_list('gold.flair.bull', 40, 'auction', 1, 'req-auct-2') ->> 'listing';
  perform pg_temp.as_user(d);
  perform public.look_bid(lot::uuid, 40, 'req-bid-11');
  perform pg_temp.give(d, 'gold.flair.bull', 'store');
  update public.look_listings set ends_at = now() - interval '1 second' where look_listings.id = lot::uuid;
  perform private.look_tick();
  if (select status from public.look_listings where look_listings.id = lot::uuid) <> 'unsold' or pg_temp.held(d) <> 0 or pg_temp.gold(d) <> 1000 then raise exception 'winner who already has it was charged'; end if;
  if (select listed from public.cosmetic_grants where user_id = c and cosmetic_id = 'gold.flair.bull') is not null then raise exception 'unsold look stayed locked'; end if;

  delete from public.cosmetic_grants where user_id = d;
  perform pg_temp.as_user(c);
  lot := public.look_list('gold.flair.bull', 40, 'auction', 1, 'req-auct-3') ->> 'listing';
  perform pg_temp.as_user(d);
  perform public.look_bid(lot::uuid, 40, 'req-bid-12');
  perform public.delete_my_account();
  if (select leader_id is null and top_bid is null and status = 'live' from public.look_listings where look_listings.id = lot::uuid) is not true then raise exception 'a deleted bidder still leads'; end if;
  perform pg_temp.as_user(b);
  perform public.look_bid(lot::uuid, 40, 'req-bid-13');
  perform pg_temp.as_user(c);
  perform public.delete_my_account();
  if pg_temp.held(b) <> 0 then raise exception 'gold stuck after the seller left'; end if;

  foreach f in array array['public.look_listings', 'private.look_bids', 'private.look_sales', 'private.look_trade_sources'] loop
    if has_table_privilege('authenticated', f, 'select') or has_table_privilege('authenticated', f, 'insert') or has_table_privilege('authenticated', f, 'update') then raise exception '% is open', f; end if;
  end loop;
  if has_table_privilege('authenticated', 'public.cosmetic_grants', 'insert') or has_table_privilege('authenticated', 'public.cosmetic_grants', 'update') then raise exception 'grants are open'; end if;
  if has_function_privilege('anon', 'public.look_buy(uuid, integer, text)', 'execute') then raise exception 'signed out players can buy'; end if;
  if has_function_privilege('authenticated', 'private.look_sell(public.look_listings, uuid, integer)', 'execute') then raise exception 'inner sale is open'; end if;
end $$;

do $$
declare p uuid[]; s uuid := pg_temp.mk_player('Pia Pair', 100); b uuid := pg_temp.mk_player('Pal Pair', 5000); a uuid := pg_temp.mk_player('Ada Boss', 1000); r jsonb; lot text; i int; looks text[]; u uuid;
begin
  select array_agg(c.id order by c.id) into looks from (select c.id from private.store_cosmetics c where c.source = 'store' and c.kind = 'outfit' and c.rarity = 'rare' and not private.look_undrawn(c.id) order by c.id limit 6) c;
  for i in 1 .. 4 loop
    perform pg_temp.give(s, looks[i], 'store');
    perform pg_temp.as_user(s);
    lot := public.look_list(looks[i], 60, 'price', null, 'pair-list-' || i) ->> 'listing';
    perform pg_temp.as_user(b);
    if i < 4 then perform public.look_buy(lot::uuid, 60, 'pair-buys-' || i);
    else perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''pair-buys-4'')', lot), 'look_pair'); end if;
  end loop;

  insert into public.admins (user_id) values (a);
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 60, ''admin-buy-1'')', lot), 'look_admin');

  perform pg_temp.as_user(b);
  r := public.look_price('outfit.navypin');
  if (r ->> 'price')::int <> 60 or not (r ->> 'estimated')::boolean or r ->> 'low' is not null then raise exception 'price invented: %', r; end if;
  for i in 1 .. 4 loop
    insert into private.look_sales (look_id, seller_id, buyer_id, price) values ('outfit.navypin', s, b, 120);
  end loop;
  r := public.look_price('outfit.navypin');
  if (r ->> 'ceiling')::int <> 120 then raise exception 'one pair of players moved the price: %', r; end if;
  for i in 1 .. 3 loop
    insert into private.look_sales (look_id, seller_id, buyer_id, price) values ('outfit.navypin', pg_temp.mk_player('Many ' || chr(64 + i), 10), pg_temp.mk_player('More ' || chr(64 + i), 10), 40);
  end loop;
  r := public.look_price('outfit.navypin');
  if (r ->> 'price')::int <> 40 or (r ->> 'estimated')::boolean or (r ->> 'floor')::int <> 20 or (r ->> 'ceiling')::int <> 80 then raise exception 'market price wrong: %', r; end if;
  delete from private.look_sales where look_id = 'outfit.navypin';
  for i in 1 .. 5 loop
    insert into private.look_sales (look_id, seller_id, buyer_id, price) values ('outfit.navypin', pg_temp.mk_player('Ring ' || chr(64 + i), 10), pg_temp.mk_player('Rung ' || chr(64 + i), 10), 90000);
  end loop;
  r := public.look_price('outfit.navypin');
  if (r ->> 'price')::int <> 300 then raise exception 'price ran away: %', r; end if;
end $$;

do $$
declare s uuid := pg_temp.mk_player('Lim Limit', 100); looks text[]; i int;
begin
  select array_agg(c.id order by c.id) into looks from (select c.id from private.store_cosmetics c where c.source = 'store' and c.kind = 'outfit' order by c.id limit 21) c;
  perform pg_temp.as_user(s);
  for i in 1 .. 21 loop
    perform pg_temp.give(s, looks[i], 'store');
    update public.store_requests set created_at = now() - interval '2 minutes' where user_id = s;
    if i < 21 then perform public.look_list(looks[i], private.look_floor(looks[i]), 'price', null, 'limit-list-' || i);
    else perform pg_temp.expect_error(format('select public.look_list(%L, %s, ''price'', null, ''limit-list-21'')', looks[i], private.look_floor(looks[i])), 'auction_limit'); end if;
  end loop;
  update public.store_requests set created_at = now() where user_id = s;
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 60, ''price'', null, ''limit-rate-1'')', 'rate_limited');
end $$;

do $$
declare s uuid := pg_temp.mk_player('Mod Stopped', 100);
begin
  if to_regclass('private.sanctions') is null then return; end if;
  perform pg_temp.give(s, 'outfit.navypin', 'store');
  insert into private.sanctions (user_id, scope, until) values (s, 'listing', now() + interval '1 day');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error('select public.look_list(''outfit.navypin'', 60, ''price'', null, ''stopped-list-1'')', 'suspended');
end $$;
