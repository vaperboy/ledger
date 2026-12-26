create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text, gold int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, level, created_at) values (u, nm, true, 10, now() - interval '40 days');
  perform private.store_credit(u, gold, 'test', '');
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
declare s uuid := pg_temp.mk_player('Ora Owner', 500); b uuid := pg_temp.mk_player('Bea Buyer', 5000); c uuid := pg_temp.mk_player('Col Claimer', 0);
        r jsonb; lot text; i int; picked jsonb; k text; sold text; got int;
begin
  if (select count(*) from private.store_undrawn) < 100 then raise exception 'the list is short'; end if;
  if exists (select 1 from private.deal_pool() p where private.look_undrawn(p.id)) then raise exception 'a deal offers an outfit without a drawing'; end if;
  if not exists (select 1 from private.deal_pool() p where p.kind = 'outfit') then raise exception 'no drawn outfit is left in the deals'; end if;

  for k in select distinct kind from private.store_box_rows where prize = 'cosmetic' loop
    for i in 1..400 loop
      picked := private.box_pick(b, k, true);
      if picked #>> '{content,type}' = 'cosmetic' and private.look_undrawn(picked #>> '{content,id}') then raise exception 'box % gave %', k, picked; end if;
      if private.look_undrawn(picked ->> 'id') then raise exception 'box % gave %', k, picked; end if;
    end loop;
  end loop;

  perform pg_temp.as_user(b);
  perform pg_temp.expect_error('select public.store_buy(''cosmetic'', ''outfit.aviator'', ''req-undrawn-1'')', 'unknown_item');
  if pg_temp.gold(b) <> 5000 then raise exception 'gold left the buyer: %', pg_temp.gold(b); end if;

  insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (s, 'outfit.aviator', 'box');
  perform pg_temp.as_user(s);
  update public.profiles set avatar_look = 'round,afro,2,aviator' where profiles.id = s;
  if (select avatar_look from public.profiles where profiles.id = s) <> 'round,afro,2,aviator' then raise exception 'an owned outfit could not be put on'; end if;
  update public.profiles set avatar_look = 'round,afro,2,shirt' where profiles.id = s;
  r := public.look_list('outfit.aviator', 50, 'price', null, 'req-undrawn-2');
  lot := r ->> 'listing';
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.look_buy(%L, 50, ''req-undrawn-3'')', lot), 'unknown_item');
  if pg_temp.gold(b) <> 5000 or pg_temp.gold(s) <> 500 then raise exception 'gold moved on a refused sale'; end if;
  if (select user_id from public.cosmetic_grants where cosmetic_id = 'outfit.aviator') <> s then raise exception 'the owner lost the outfit'; end if;
  perform pg_temp.as_user(s);
  r := public.look_cancel(lot::uuid, 'req-undrawn-4');
  if not r -> 'state' -> 'cosmetics' ? 'outfit.aviator' then raise exception 'the owner cannot wear it again'; end if;

  r := public.look_list('outfit.aviator', 50, 'auction', 1, 'req-undrawn-5');
  lot := r ->> 'listing';
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.look_bid(%L, 60, ''req-undrawn-6'')', lot), 'unknown_item');
  if pg_temp.gold(b) <> 5000 or (select held from public.gold_wallets where user_id = b) <> 0 then raise exception 'gold held on a refused bid'; end if;

  if exists (select 1 from private.store_shelf(private.era_day()) sh where private.look_undrawn(sh.id)) then raise exception 'the shelf offers an outfit without a drawing'; end if;

  select track, tier into k, i from private.store_pass_rewards where season = private.pass_season_def(private.current_season()) and private.look_undrawn(reward_id) order by tier limit 1;
  if i is not null then
    perform pg_temp.as_user(c);
    perform pg_temp.expect_error(format('select public.claim_pass_tier(%s, %L, %s, 7000)', private.current_season(), k, i), 'no_reward');
    if exists (select 1 from public.pass_claims where user_id = c) then raise exception 'a refused claim was recorded'; end if;
  end if;

  insert into public.pass_season_xp (user_id, season, xp) values (c, private.current_season() - 1, 7000);
  perform private.settle_pass_seasons(c);
  if exists (select 1 from public.cosmetic_grants g where g.user_id = c and private.look_undrawn(g.cosmetic_id)) then raise exception 'a settled season granted an outfit without a drawing'; end if;
end $$;
