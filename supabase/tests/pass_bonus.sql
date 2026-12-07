create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '400 days');
  return u;
end $$;

create function pg_temp.refused(p_season int, p_xp int) returns text language plpgsql as $$
begin
  perform public.claim_pass_bonus(p_season, p_xp);
  return null;
exception when others then
  return sqlerrm;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.boxes(u uuid) returns int language sql as $$ select coalesce((select count from public.gold_box_stock where user_id = u and kind = 'free'), 0) $$;

update private.store_seasons set starts = private.utc_today() - 100 where season = 1;

do $$
declare short uuid := pg_temp.mk('Short Of Top'); fr uuid := pg_temp.mk('Free Finisher'); pr uuid := pg_temp.mk('Premium Finisher');
        early uuid := pg_temp.mk('Too Early'); bought uuid := pg_temp.mk('Bought Tiers');
        step int := private.store_setting('passBonusXP'); fg int := private.store_setting('passBonusFreeGold'); fb int := private.store_setting('passBonusFreeBoxes');
        pg int := private.store_setting('passBonusPremiumGold'); pb int := private.store_setting('passBonusPremiumBoxes');
        every int := private.store_setting('passBonusBoxEvery'); n int := private.current_season(); r jsonb; g0 int; b0 int; why text;
begin
  if n <> 1 then raise exception 'season clock not set: %', n; end if;
  if step <= 0 or fg <= 0 or fb <= 0 or pg < fg or pb < fb or every <> 3 then raise exception 'bonus settings missing or premium not better: % % % % % %', step, fg, fb, pg, pb, every; end if;

  perform pg_temp.as_user(short);
  why := pg_temp.refused(n, 7000 - 1);
  if why is distinct from 'already_claimed' then raise exception 'bonus paid before the last tier: %', why; end if;
  if pg_temp.refused(n + 1, 9000) is distinct from 'season_over' then raise exception 'another season accepted'; end if;
  if pg_temp.refused(n, 100001) is distinct from 'invalid_value' then raise exception 'oversized xp accepted'; end if;

  perform pg_temp.as_user(fr);
  g0 := pg_temp.gold(fr); b0 := pg_temp.boxes(fr);
  r := public.claim_pass_bonus(n, 7000 + 4 * step + 100);
  if (r ->> 'steps')::int <> 4 or (r ->> 'claimed')::int <> 4 then raise exception 'free steps wrong: %', r; end if;
  if (r ->> 'gold')::int <> 3 * fg or (r ->> 'boxes')::int <> fb then raise exception 'free prize wrong: %', r; end if;
  if pg_temp.gold(fr) - g0 <> 3 * fg or pg_temp.boxes(fr) - b0 <> fb then raise exception 'free prize not paid'; end if;
  if (r -> 'state' ->> 'passBonusClaimed')::int <> 4 then raise exception 'state does not report bonus claims: %', r -> 'state' ->> 'passBonusClaimed'; end if;
  if pg_temp.refused(n, 7000 + 4 * step + 100) is distinct from 'already_claimed' then raise exception 'bonus paid twice'; end if;
  if pg_temp.refused(n, 0) is distinct from 'already_claimed' then raise exception 'a lower report reopened steps'; end if;
  r := public.claim_pass_bonus(n, 7000 + 6 * step);
  if (r ->> 'steps')::int <> 2 or (r ->> 'gold')::int <> fg or (r ->> 'boxes')::int <> fb then raise exception 'later steps wrong: %', r; end if;
  if (select count(*) from public.pass_bonus_claims where user_id = fr) <> 6 then raise exception 'claims not recorded'; end if;

  insert into public.pass_owners (user_id, season, source) values (pr, n, 'test');
  perform pg_temp.as_user(pr);
  r := public.claim_pass_bonus(n, 7000 + 3 * step);
  if (r ->> 'gold')::int <> 2 * pg or (r ->> 'boxes')::int <> pb or not (r ->> 'premium')::boolean then raise exception 'premium prize wrong: %', r; end if;

  insert into public.pass_owners (user_id, season, source, bonus_tiers) values (bought, n, 'test', 50);
  perform pg_temp.as_user(bought);
  r := public.claim_pass_bonus(n, 2 * step);
  if (r ->> 'steps')::int <> 2 then raise exception 'bought tiers do not open the bonus track: %', r; end if;

  update private.store_seasons set starts = private.utc_today() where season = 1;
  perform pg_temp.as_user(early);
  if pg_temp.refused(n, 50000) is distinct from 'already_claimed' then raise exception 'pacing did not hold back a first-day report'; end if;
  if exists (select 1 from public.pass_bonus_claims where user_id = early) then raise exception 'early claim recorded'; end if;
end $$;
