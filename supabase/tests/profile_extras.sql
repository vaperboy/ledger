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

create function pg_temp.mk_player(nm text, cc text default 'NO', vis text default 'public') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, privacy) values (u, nm, true, cc, vis::public.privacy_level);
  return u;
end $$;

do $$
declare a uuid := pg_temp.mk_player('Ada'); b uuid := pg_temp.mk_player('Bo'); c uuid := pg_temp.mk_player('Cy'); r jsonb;
begin
  perform pg_temp.as_user(b);
  perform public.share_company_looks('[{"id":"own.1","logo":"logo-3","hue":"ocean","mark":"star","trade":"cafe"}]');
  perform public.share_company_looks('[{"id":"own.2","logo":"logo-4","hue":"ocean","mark":"star","trade":"cafe"}]');
  if (select count(*) from public.company_looks where owner_id = b) <> 1 then raise exception 'looks were not replaced'; end if;
  perform pg_temp.expect_error($q$select public.share_company_looks('{"id":"own.1"}')$q$, 'invalid_value');
  perform public.share_company_looks('[{"id":"own.2","logo":"logo-4","hue":"ocean","mark":"star","trade":"cafe","sign":"neon","lettering":"hand"},{"id":"own.3","sign":"marble"}]');
  if (select sign || '/' || lettering from public.company_looks where owner_id = b and company_key = 'own.2') <> 'neon/hand' then raise exception 'sign was not kept'; end if;
  if (select sign || lettering from public.company_looks where owner_id = b and company_key = 'own.3') <> '' then raise exception 'unknown sign was kept'; end if;
  perform public.share_company_looks('[{"id":"own.2","logo":"logo-4","hue":"ocean","mark":"star","trade":"cafe","sign":"neon","lettering":"hand"}]');
  insert into public.leaderboard_entries (user_id, game_week, net_worth, trading_result) values (b, 10, 500000, 1000);

  perform pg_temp.as_user(a);
  r := public.player_profile_extras(b);
  if (r ->> 'netWorth')::numeric <> 500000 or r -> 'looks' <> '[]'::jsonb then raise exception 'public stranger: %', r; end if;
  update public.profiles set country_code = 'UK' where id = b;
  if (public.player_profile_extras(b) ->> 'netWorth')::numeric <> 500000 then raise exception 'net worth abroad is game money: %', public.player_profile_extras(b); end if;
  update public.profiles set privacy = 'friends' where id = b;
  if public.player_profile_extras(b) ->> 'netWorth' is not null then raise exception 'friends only leaked net worth'; end if;
  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  r := public.player_profile_extras(b);
  if (r ->> 'netWorth')::numeric <> 500000 or r #>> '{looks,0,logo}' <> 'logo-4' or r #>> '{looks,0,sign}' <> 'neon' or r #>> '{looks,0,lettering}' <> 'hand' then raise exception 'friend: %', r; end if;
  update public.profiles set privacy = 'private' where id = b;
  r := public.player_profile_extras(b);
  if r ->> 'netWorth' is not null or r -> 'looks' <> '[]'::jsonb then raise exception 'private leaked: %', r; end if;
  insert into public.blocks (blocker_id, blocked_id) values (b, c);
  perform pg_temp.as_user(c);
  perform pg_temp.expect_error(format('select public.player_profile_extras(%L)', b), 'not_found');
end $$;

set local role authenticated;
do $$
begin
  begin
    perform 1 from public.company_looks;
    raise exception 'row security: players read the looks table';
  exception when insufficient_privilege then null;
  end;
end $$;
