\ir fixtures/saves.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

update private.store_seasons set starts = private.utc_today() - 2 where season = 1;

do $$
declare u uuid := gen_random_uuid(); n int := private.current_season(); ok int := 0; t int; paced int;
        days int := greatest(1, (private.utc_today() - private.season_start(private.current_season())) + 1);
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Fresh Player', true, now() - interval '40 days');
  perform pg_temp.as_user(u);
  perform public.my_gold();
  perform public.share_progress(1000, null, null, null, null);
  paced := least(50, (days * 200 + ceil(days / 7.0)::int * 120 + ceil(days / 30.0)::int * 240) / 180);
  for t in 1..50 loop
    begin
      perform public.claim_pass_tier(n, 'f', t, 7000);
      ok := ok + 1;
    exception when others then null;
    end;
  end loop;
  if ok > paced then raise exception 'pass tiers beyond the season pace: % > %', ok, paced; end if;
  if days <> 3 or paced <> 5 then raise exception 'season clock not set: day % pace %', days, paced; end if;
  if ok = 0 then raise exception 'paced tiers refused'; end if;
end $$;

do $$
declare u uuid := gen_random_uuid(); ok int := 0; t int;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, 'Honest Player', true, now() - interval '40 days');
  perform pg_temp.as_user(u);
  perform public.my_gold();
  perform public.share_progress(5, null, null, null, null);
  for t in 1..50 loop
    begin
      perform public.claim_pass_tier(private.current_season(), 'f', t, 7000);
      ok := ok + 1;
    exception when others then null;
    end;
  end loop;
  if ok > private.level_xp_ceiling(5) / 140 then raise exception 'level ceiling ignored: %', ok; end if;
end $$;

do $$
declare u uuid := gen_random_uuid(); v uuid := gen_random_uuid(); n int; r jsonb;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated'), (v, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed) values (u, 'Saver One', true), (v, 'Saver Two', true);
  perform pg_temp.as_user(u);
  r := public.save_game(0, pg_temp.pack(1, 'kept'), null);
  set local role authenticated;
  begin
    insert into public.save_blobs (user_id, slot, payload) values (u, 1, 'direct');
    reset role; raise exception 'direct save insert allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.save_blobs set payload = 'forged' where user_id = u;
    reset role; raise exception 'direct save update allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.save_blobs where user_id = u;
    reset role; raise exception 'direct save delete allowed';
  exception when insufficient_privilege then null;
  end;
  select count(*) into n from public.save_blobs where user_id = u;
  if n <> 1 then reset role; raise exception 'own save unreadable: %', n; end if;
  perform set_config('request.jwt.claim.sub', v::text, true);
  select count(*) into n from public.save_blobs where user_id = u;
  reset role;
  if n <> 0 then raise exception 'other player save readable'; end if;
  perform pg_temp.as_user(u);
  r := public.save_game(0, pg_temp.pack(2, 'next'), 1);
  if (select payload from public.save_blobs where user_id = u and slot = 0) <> pg_temp.pack(2, 'next') then raise exception 'save_game no longer writes'; end if;
end $$;

do $$
declare n int;
begin
  select count(*) into n
    from pg_constraint c join pg_class k on k.oid = c.conrelid join pg_namespace s on s.oid = k.relnamespace
   where c.contype = 'f' and s.nspname in ('public', 'private')
     and not exists (select 1 from pg_index i where i.indrelid = c.conrelid
                       and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] @> c.conkey
                       and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] <@ c.conkey);
  if n <> 0 then raise exception '% foreign keys without an index', n; end if;
end $$;
