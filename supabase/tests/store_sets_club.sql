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

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;

create function pg_temp.expect_error(q text, code text) returns void language plpgsql as $$
begin
  execute q;
  raise exception 'expected % but the call worked: %', code, q;
exception when others then
  if sqlerrm not like code || '%' then raise; end if;
end $$;

do $$
declare p uuid := pg_temp.mk_player('Sia Sets'); q uuid := pg_temp.mk_player('Cal Club'); s jsonb; x jsonb; g0 int; first text; piece text;
begin
  perform private.store_credit(p, 5000, 'test', '');
  perform pg_temp.as_user(p);
  s := private.store_state_for(p);
  select e into x from jsonb_array_elements(s -> 'itemSets') e where e ->> 'id' = 'set.night';
  if x is null or jsonb_array_length(x -> 'items') <> 5 then raise exception 'the night set is not offered whole: %', s -> 'itemSets'; end if;
  if (x ->> 'price')::int <> private.discounted((x ->> 'singles')::int, 25) or (x ->> 'price')::int >= (x ->> 'singles')::int then raise exception 'set discount wrong: %', x; end if;
  first := x -> 'items' ->> 0;
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (p, first, 'store');
  s := private.store_state_for(p);
  select e into x from jsonb_array_elements(s -> 'itemSets') e where e ->> 'id' = 'set.night';
  if jsonb_array_length(x -> 'items') <> 4 then raise exception 'an owned piece is still priced: %', x; end if;
  g0 := pg_temp.gold(p);
  perform public.store_buy('itemset', 'set.night', 'set-request-1');
  if g0 - pg_temp.gold(p) <> (x ->> 'price')::int then raise exception 'set charged % instead of %', g0 - pg_temp.gold(p), x ->> 'price'; end if;
  if (select count(*) from public.cosmetic_grants g join private.store_matching_sets m on m.item_id = g.cosmetic_id and m.set_id = 'set.night' where g.user_id = p) <> 5 then raise exception 'set pieces not granted'; end if;
  perform pg_temp.expect_error('select public.store_buy(''itemset'', ''set.night'', ''set-request-2'')', 'already_owned');
  perform pg_temp.expect_error('select public.store_buy(''itemset'', ''set.none'', ''set-request-3'')', 'unknown_item');

  insert into private.store_club (month, cosmetic_id) values (to_char(private.utc_today(), 'YYYY-MM'), 'gold.flair.club.202612') on conflict (month) do update set cosmetic_id = excluded.cosmetic_id;
  piece := 'gold.flair.club.202612';
  perform pg_temp.as_user(q);
  perform private.store_state_for(q);
  if private.owns_cosmetic(q, piece) then raise exception 'club piece given without Ledger Plus'; end if;
  insert into public.store_plans (original_transaction_id, user_id, product_id, expires_at) values ('club-1', q, 'com.ledger.plus.monthly', now() + interval '20 days');
  perform private.store_state_for(q);
  if not private.owns_cosmetic(q, piece) then raise exception 'club piece not given to a Ledger Plus member'; end if;
  update public.store_plans set expires_at = now() - interval '40 days' where user_id = q;
  perform private.store_state_for(q);
  if not private.owns_cosmetic(q, piece) then raise exception 'club piece was taken back'; end if;

  if exists (select 1 from private.market_catalog() m where m.title like 'Hyperion%') then raise exception 'old car brand still listed'; end if;
end $$;
