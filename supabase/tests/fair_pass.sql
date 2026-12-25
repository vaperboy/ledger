create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

do $$
declare u uuid := gen_random_uuid(); sn int := private.current_season();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Xia Points', true, now() - interval '40 days');
  perform pg_temp.as_user(u);
  update public.player_market_rules set value = 140 where key = 'pass.xp_once';
  update public.player_market_rules set value = 0 where key = 'pass.xp_per_day';
  if private.pass_tier_ceiling(u, sn, 7000) <> 1 then raise exception 'phone points above the real-day ceiling were counted: %', private.pass_tier_ceiling(u, sn, 7000); end if;
  perform pg_temp.expect_error(format('select public.claim_pass_tier(%s, %L, %s, 7000)', sn, 'f', (select min(tier) from private.store_pass_rewards where season = private.pass_season_def(sn) and track = 'f' and tier > 1)), 'tier_not_reached');
  update public.player_market_rules set value = 120 where key = 'pass.xp_per_day';
  if private.pass_tier_ceiling(u, sn, 7000) < 2 then raise exception 'real days must open tiers'; end if;
  update public.player_market_rules set value = 0 where key = 'pass.xp_per_day';
  if private.pass_bonus_reached(u, sn, 100000) <> 0 then raise exception 'bonus steps above the ceiling'; end if;
end $$;
