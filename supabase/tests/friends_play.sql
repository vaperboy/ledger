\set ON_ERROR_STOP on

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age interval default interval '40 days', anon boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at) values (u, nm, true, 'NO', now() - age);
  return u;
end $$;

create function pg_temp.pal(a uuid, b uuid) returns void language sql as $$
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
begin
  execute sql;
  raise exception 'accepted: %', sql;
exception when others then
  if sqlerrm <> code then raise; end if;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$
  select coalesce((select balance from public.gold_wallets where user_id = u), 0);
$$;

create function pg_temp.play(a uuid, b uuid, goal text, wk int, sa numeric, sb numeric) returns uuid language plpgsql as $$
declare cid uuid;
begin
  perform pg_temp.as_user(a);
  cid := (public.send_friend_challenge(b, goal) ->> 'id')::uuid;
  perform pg_temp.as_user(b);
  perform public.answer_friend_challenge(cid, true);
  update public.friend_challenges set week = wk where id = cid;
  if goal = 'growth' then
    if sa is not null then insert into public.friend_race_scores (user_id, week, growth) values (a, wk, sa) on conflict (user_id, week) do update set growth = excluded.growth; end if;
    if sb is not null then insert into public.friend_race_scores (user_id, week, growth) values (b, wk, sb) on conflict (user_id, week) do update set growth = excluded.growth; end if;
    update public.friend_race_scores set start_week = 0, end_week = 1 where week = wk and user_id in (a, b);
  else
    if sa is not null then insert into public.friend_goal_units (user_id, week, units) values (a, wk, sa) on conflict (user_id, week) do update set units = excluded.units; end if;
    if sb is not null then insert into public.friend_goal_units (user_id, week, units) values (b, wk, sb) on conflict (user_id, week) do update set units = excluded.units; end if;
  end if;
  return cid;
end $$;

do $$
declare a uuid := pg_temp.mk('Ann Invite'); b uuid := pg_temp.mk('Bo Invite'); t text; t2 text; r jsonb;
begin
  perform pg_temp.as_user(a);
  t := public.my_friend_invite() ->> 'token';
  if t !~ '^[0-9a-f]{20}$' or public.my_friend_invite() ->> 'token' <> t then raise exception 'invite token not stable: %', t; end if;
  perform pg_temp.as_user(b);
  r := public.friend_invite_profile(upper(t));
  if r ->> 'id' <> a::text or r ->> 'relation' <> 'none' or r -> 'companies' <> 'null'::jsonb then raise exception 'invite preview: %', r; end if;
  if exists (select 1 from public.friendships where requester_id in (a, b) or addressee_id in (a, b)) then raise exception 'preview added a friend'; end if;
  perform pg_temp.as_user(a);
  t2 := public.renew_friend_invite() ->> 'token';
  if t2 = t then raise exception 'renew kept the token'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.fails(format('select public.friend_invite_profile(%L)', t), 'not_found');
  insert into public.blocks (blocker_id, blocked_id) values (a, b);
  perform pg_temp.fails(format('select public.friend_invite_profile(%L)', t2), 'not_found');
  delete from public.blocks where blocker_id = a;
  perform pg_temp.as_user(a);
  if public.revoke_friend_invite() ->> 'token' is not null or public.my_friend_invite() ->> 'token' is not null then raise exception 'revoked link came back'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.fails(format('select public.friend_invite_profile(%L)', t2), 'not_found');
  if has_table_privilege('authenticated', 'public.friend_invites', 'select') or has_table_privilege('authenticated', 'public.friend_challenges', 'select')
     or has_function_privilege('anon', 'public.friend_invite_profile(text)', 'execute') then raise exception 'open to the outside'; end if;
  if (select count(*) from private.gate_rules where rpc in ('friend_invite_profile', 'renew_friend_invite', 'send_friend_challenge', 'claim_challenge_gold')) <> 4 then
    raise exception 'no rate limits';
  end if;
  update private.store_flags set enabled = true where key = 'gate_limits';
  for i in 1..5 loop perform private.online_gate_check(a, 'renew_friend_invite'); end loop;
  perform pg_temp.fails(format('select private.online_gate_check(%L, ''renew_friend_invite'')', a), 'rate_limited');
end $$;

do $$
declare a uuid := pg_temp.mk('Cy One'); b uuid := pg_temp.mk('Di Two'); s uuid := pg_temp.mk('Ed Stranger'); n uuid := pg_temp.mk('Fi New', interval '1 day');
        g uuid := pg_temp.mk('Gu Guest', interval '40 days', true); cid uuid; r jsonb;
begin
  perform pg_temp.pal(a, b); perform pg_temp.pal(a, n); perform pg_temp.pal(a, g);
  perform pg_temp.as_user(a);
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''growth'')', s), 'not_found');
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''growth'')', a), 'cannot_target_self');
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''gold'')', b), 'invalid_value');
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''growth'')', n), 'too_new');
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''growth'')', g), 'too_new');
  cid := (public.send_friend_challenge(b, 'growth') ->> 'id')::uuid;
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''sales'')', b), 'challenge_open');
  perform pg_temp.fails(format('select public.answer_friend_challenge(%L, true)', cid), 'not_found');
  perform pg_temp.as_user(b);
  perform pg_temp.fails(format('select public.send_friend_challenge(%L, ''sales'')', a), 'challenge_open');
  perform pg_temp.fails(format('select public.cancel_friend_challenge(%L)', cid), 'not_found');
  r := public.read_friend_challenges();
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'status' <> 'pending' or (r -> 0 ->> 'sentByMe')::boolean or r -> 0 -> 'theirs' <> 'null'::jsonb then raise exception 'pending read: %', r; end if;
  r := public.answer_friend_challenge(cid, false);
  if r ->> 'status' <> 'declined' or jsonb_array_length(public.read_friend_challenges()) <> 0 then raise exception 'declined stays: %', r; end if;
  perform pg_temp.as_user(a);
  cid := (public.send_friend_challenge(b, 'sales') ->> 'id')::uuid;
  update public.friend_challenges set created_at = now() - interval '4 days' where id = cid;
  perform pg_temp.as_user(b);
  perform pg_temp.fails(format('select public.answer_friend_challenge(%L, true)', cid), 'not_found');
  perform pg_temp.as_user(a);
  cid := (public.send_friend_challenge(b, 'sales') ->> 'id')::uuid;
  if (select status from public.friend_challenges where challenger_id = a and created_at < now() - interval '3 days') <> 'expired' then raise exception 'not expired'; end if;
  perform pg_temp.as_user(b);
  r := public.answer_friend_challenge(cid, true);
  if (r ->> 'week')::int not in (private.friend_week(), private.friend_week() + 1) then raise exception 'accept week: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Gia Win'); b uuid := pg_temp.mk('Hal Lose'); c uuid := pg_temp.mk('Ida Lose'); d uuid := pg_temp.mk('Jo Lose');
        wk int := private.friend_week() - 2; one uuid; two uuid; three uuid; r jsonb; x jsonb;
begin
  perform pg_temp.pal(a, b); perform pg_temp.pal(a, c); perform pg_temp.pal(a, d);
  one := pg_temp.play(a, b, 'growth', wk, 0.5, 0.2);
  two := pg_temp.play(a, c, 'sales', wk, 900, 100);
  three := pg_temp.play(a, d, 'sales', wk, 900, 100);
  perform pg_temp.as_user(a);
  r := public.read_friend_challenges();
  if jsonb_array_length(r) <> 3 then raise exception 'three results: %', r; end if;
  if (select count(*) from public.friend_challenges where winner_id = a and gold = 2) <> 2
     or (select count(*) from public.friend_challenges where winner_id = a and gold = 0) <> 1 then raise exception 'weekly cap not held: %', r; end if;
  insert into public.friend_goal_units (user_id, week, units) values (b, wk, 1000000) on conflict do nothing;
  update public.friend_race_scores set growth = 5 where user_id = b and week = wk;
  perform pg_temp.as_user(b);
  x := public.read_friend_challenges();
  if x -> 0 ->> 'result' <> 'lost' or (x -> 0 ->> 'gold')::int <> 0 or (x -> 0 ->> 'theirs')::numeric <> 0.125 then raise exception 'result moved after settling: %', x; end if;
  perform pg_temp.fails(format('select public.claim_challenge_gold(%L)', one), 'no_reward');
  perform pg_temp.as_user(a);
  select id into one from public.friend_challenges where winner_id = a and gold = 2 order by id limit 1;
  r := public.claim_challenge_gold(one);
  if (r ->> 'gold')::int <> 2 or pg_temp.gold(a) <> 2 then raise exception 'claim: %', r - 'state'; end if;
  perform pg_temp.fails(format('select public.claim_challenge_gold(%L)', one), 'already_claimed');
  if pg_temp.gold(a) <> 2 or (select count(*) from public.gold_ledger where user_id = a and kind = 'challenge' and ref = one::text) <> 1 then raise exception 'paid twice'; end if;
  select id into two from public.friend_challenges where winner_id = a and gold = 0;
  perform pg_temp.fails(format('select public.claim_challenge_gold(%L)', two), 'no_reward');
  insert into private.push_players (user_id, timezone, reminder_hour) values (a, 'Europe/London', 18) on conflict (user_id) do update set timezone = excluded.timezone;
  x := public.export_my_data();
  if x -> 'pushSettings' -> 0 ->> 'timezone' is distinct from 'Europe/London' or jsonb_typeof(x -> 'pushPlanned') <> 'array' or jsonb_typeof(x -> 'marketReport') <> 'array' then raise exception 'export misses push settings'; end if;
  if jsonb_array_length(x -> 'friendChallenges') <> 3 or x -> 'profile' is null then raise exception 'export misses challenges'; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Kim Solo'); b uuid := pg_temp.mk('Lee Away'); c uuid := pg_temp.mk('Mo Tie'); d uuid := pg_temp.mk('Ny Gone');
        wk int := private.friend_week() - 1; solo uuid; tie uuid; gone uuid; live uuid; r jsonb;
begin
  perform pg_temp.pal(a, b); perform pg_temp.pal(a, c); perform pg_temp.pal(a, d);
  solo := pg_temp.play(a, b, 'growth', wk - 1, 0.3, null);
  tie := pg_temp.play(a, c, 'growth', wk - 1, 0.3, 0.3);
  gone := pg_temp.play(a, d, 'growth', wk - 1, 0.3, 0.1);
  delete from public.friendships where addressee_id = d;
  perform pg_temp.as_user(a);
  perform public.read_friend_challenges();
  if (select winner_id from public.friend_challenges where id = solo) <> a or (select gold from public.friend_challenges where id = solo) <> 0 then raise exception 'a no show paid gold'; end if;
  if (select winner_id from public.friend_challenges where id = tie) is not null or (select status from public.friend_challenges where id = tie) <> 'done' then raise exception 'tie'; end if;
  if (select status from public.friend_challenges where id = gone) <> 'cancelled' then raise exception 'ended friendship settled'; end if;
  live := pg_temp.play(a, b, 'sales', private.friend_week(), 10, 20);
  perform pg_temp.as_user(a);
  r := (select e from jsonb_array_elements(public.read_friend_challenges()) e where e ->> 'id' = live::text);
  if r ->> 'status' <> 'accepted' or (r ->> 'yours')::int <> 10 or (r ->> 'theirs')::int <> 20 or (r ->> 'ended')::boolean then raise exception 'live read: %', r; end if;
  perform pg_temp.fails(format('select public.claim_challenge_gold(%L)', live), 'no_reward');
end $$;
