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
create function pg_temp.mk(nm text, anon boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  return u;
end $$;
do $$
declare g uuid; sn int := private.current_season(); t int;
begin
  g := pg_temp.mk('Gil Guest', true);
  update public.profiles set level = 40 where id = g;
  perform pg_temp.as_user(g);
  t := (select min(tier) from private.store_pass_rewards where season = private.pass_season_def(sn) and track = 'f');
  perform pg_temp.expect_error('select public.claim_level_gold(5)', 'link_account');
  perform pg_temp.expect_error(format('select public.claim_pass_tier(%s, %L, %s, 7000)', sn, 'f', t), 'link_account');
  perform pg_temp.expect_error(format('select public.claim_pass_bonus(%s, 100000)', sn), 'link_account');
  if coalesce((select balance from public.gold_wallets where user_id = g), 0) <> 0 then raise exception 'a guest holds no gold'; end if;
  update auth.users set is_anonymous = false where id = g;
  perform public.claim_level_gold(5);
  perform public.claim_pass_tier(sn, 'f', t, 7000);
end $$;
