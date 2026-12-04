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

update private.store_seasons set starts = private.utc_today() - private.store_setting('seasonDays') - 3 where season = 1;

do $$
declare u uuid := pg_temp.mk('Late Claimer'); p uuid := pg_temp.mk('Pass Owner'); idle uuid := pg_temp.mk('Never Played');
        free_due int; prem_due int; gold_due int; gold0 int; gold1 int; bal1 int; notes int; r jsonb;
begin
  if private.current_season() <> 2 then raise exception 'season clock not set: %', private.current_season(); end if;
  insert into public.pass_season_xp (user_id, season, xp) values (u, 1, 10 * 140), (p, 1, 10 * 140), (u, 2, 5 * 140);
  insert into public.pass_owners (user_id, season, source) values (p, 1, 'test');
  select count(*) into free_due from private.store_pass_rewards where season = private.pass_season_def(1) and track = 'f' and tier <= 10;
  select count(*) into prem_due from private.store_pass_rewards where season = private.pass_season_def(1) and track = 'p' and tier <= 10;
  select coalesce(sum(amount), 0) into gold_due from private.store_pass_rewards where season = private.pass_season_def(1) and track = 'f' and tier between 2 and 10 and kind = 'gold';
  if free_due < 2 then raise exception 'season 1 holds too few free rewards to test: %', free_due; end if;
  insert into public.pass_claims (user_id, season, track, tier, reward_id)
    select u, 1, track, tier, reward_id from private.store_pass_rewards where season = private.pass_season_def(1) and track = 'f' and tier = 1;

  perform pg_temp.as_user(u);
  gold0 := coalesce((select balance from public.gold_wallets where user_id = u), 0);
  r := public.claim_login_day();
  bal1 := (select balance from public.gold_wallets where user_id = u);
  gold1 := bal1 - (r ->> 'gold')::int;
  if (select count(*) from public.pass_claims where user_id = u and season = 1) <> free_due then
    raise exception 'free rewards of the ended season not all granted: % of %', (select count(*) from public.pass_claims where user_id = u and season = 1), free_due;
  end if;
  if exists (select 1 from public.pass_claims where user_id = u and season = 1 and track = 'p') then raise exception 'premium granted without the pass'; end if;
  if exists (select 1 from public.pass_claims where user_id = u and season = 2) then raise exception 'the running season was settled'; end if;
  if gold1 - gold0 < gold_due then raise exception 'settled gold missing: % < %', gold1 - gold0, gold_due; end if;
  select count(*) into notes from public.grant_notices where user_id = u;
  if notes <> (select count(*) from private.store_pass_rewards where season = private.pass_season_def(1) and track = 'f' and tier between 2 and 10 and kind <> 'xp') then
    raise exception 'settled rewards not shown to the player: % notices', notes;
  end if;
  if (select rewards from private.pass_settlements where user_id = u and season = 1) <> free_due - 1 then raise exception 'settlement count wrong'; end if;

  r := public.claim_login_day();
  if (select count(*) from public.pass_claims where user_id = u and season = 1) <> free_due then raise exception 'settled twice'; end if;
  if (select count(*) from public.grant_notices where user_id = u) <> notes then raise exception 'notices doubled'; end if;
  if (r ->> 'opened')::boolean or (select balance from public.gold_wallets where user_id = u) <> bal1 then raise exception 'gold paid twice'; end if;

  perform pg_temp.as_user(p);
  perform public.claim_login_day();
  if (select count(*) from public.pass_claims where user_id = p and season = 1) <> free_due + prem_due then
    raise exception 'a pass owner gets both tracks: % of %', (select count(*) from public.pass_claims where user_id = p and season = 1), free_due + prem_due;
  end if;

  perform pg_temp.as_user(idle);
  perform public.claim_login_day();
  if exists (select 1 from public.pass_claims where user_id = idle) or exists (select 1 from private.pass_settlements where user_id = idle) then
    raise exception 'a player who never earned pass XP was granted rewards';
  end if;
end $$;
