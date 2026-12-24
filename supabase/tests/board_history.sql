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

create function pg_temp.mk_player(nm text, worth numeric, cc text default 'NO', vis text default 'public') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, privacy) values (u, nm, true, cc, vis::public.privacy_level);
  insert into public.leaderboard_entries (user_id, game_week, net_worth, trading_result) values (u, 10, worth, worth / 10);
  return u;
end $$;

do $$
declare a uuid := pg_temp.mk_player('Ada', 300000); b uuid := pg_temp.mk_player('Bo', 200000); c uuid := pg_temp.mk_player('Cy', 100000);
        d uuid := pg_temp.mk_player('Di', 400000, 'NO', 'private'); r jsonb;
begin
  perform pg_temp.as_user(a);
  insert into public.friendships (requester_id, addressee_id, status) values (a, c, 'accepted'), (a, d, 'accepted');
  r := public.read_friend_leaderboard();
  if jsonb_array_length(r) <> 1 or r #>> '{0,playerID}' <> c::text then raise exception 'friends board: %', r; end if;
  r := public.read_board_changes('global');
  if r -> 'netWorth' <> '{}'::jsonb then raise exception 'arrow without a week of history: %', r; end if;
  if (select count(*) from public.board_positions where kind = 'netWorth') <> 3 then raise exception 'snapshot'; end if;
  if private.board_snapshot() <> 0 then raise exception 'a second snapshot in one week'; end if;
  update public.board_positions set week = week - 7, taken_at = taken_at - interval '8 days';
  update public.leaderboard_entries set net_worth = 250000 where user_id = c;
  r := public.read_board_changes('global');
  if (r #>> array['netWorth', c::text])::int <> 1 or (r #>> array['netWorth', b::text])::int <> -1 or (r #>> array['netWorth', a::text])::int <> 0 then
    raise exception 'changes: %', r;
  end if;
  r := public.read_board_changes('friends');
  if (r #>> array['netWorth', c::text])::int <> 0 then raise exception 'friend changes: %', r; end if;
  perform pg_temp.expect_error($q$select public.read_board_changes('moon')$q$, 'invalid_scope');
  update public.profiles set country_code = 'UK' where id = c;
  r := public.read_friend_leaderboard();
  if (r #>> '{0,netWorth}')::numeric <> 250000 then raise exception 'a friend abroad is read as game money: %', r; end if;
end $$;

set local role authenticated;
do $$
begin
  begin
    perform 1 from public.board_positions;
    raise exception 'row security: players read stored positions';
  exception when insufficient_privilege then null;
  end;
end $$;
