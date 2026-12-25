alter table public.race_stakes drop constraint race_stakes_host_id_fkey;
alter table public.race_pots drop constraint race_pots_host_id_fkey;

create function private.race_stake_settle(p_week int, p_host uuid) returns uuid language plpgsql security definer set search_path = '' as $$
declare pot int; winner uuid; leaders int; r record;
begin
  perform pg_advisory_xact_lock(hashtextextended('race_stake:' || p_week::text, 0));
  if exists (select 1 from public.race_pots where week = p_week and host_id = p_host) then return null; end if;
  select coalesce(sum(gold), 0) into pot from public.race_stakes where week = p_week and host_id = p_host;
  if pot = 0 then return null; end if;
  with field as (
    select s.user_id, private.race_average(f.growth, f.start_week, f.end_week) as growth
      from public.race_stakes s
      join public.profiles p on p.id = s.user_id and p.deleted_at is null
      join public.friend_race_scores f on f.user_id = s.user_id and f.week = s.week
     where s.week = p_week and s.host_id = p_host)
  select count(*), (array_agg(user_id))[1] into leaders, winner from field where growth = (select max(growth) from field);
  if leaders <> 1 or (select count(*) from public.race_stakes where week = p_week and host_id = p_host) < 2 then
    winner := null;
    for r in select s.user_id, s.gold from public.race_stakes s where s.week = p_week and s.host_id = p_host loop
      perform private.store_credit(r.user_id, r.gold, 'race_stake_back', p_week::text);
    end loop;
  else
    perform private.store_credit(winner, pot, 'race_pot', p_week::text);
  end if;
  insert into public.race_pots (week, host_id, winner_id, gold) values (p_week, p_host, winner, pot);
  return winner;
end $$;

create function private.race_stake_tick() returns int language plpgsql security definer set search_path = '' as $$
declare open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7; r record; n int := 0;
begin
  for r in select distinct s.week, s.host_id from public.race_stakes s
            where s.week < open_week and not exists (select 1 from public.race_pots p where p.week = s.week and p.host_id = s.host_id) loop
    perform private.race_stake_settle(r.week, r.host_id);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function private.race_stake_settle(int, uuid), private.race_stake_tick() from public, anon, authenticated;

create or replace function public.claim_race_stake(p_week int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); open_week int := ((((now() at time zone 'utc')::date - 1) - date '0001-01-01') + 1) / 7;
        host uuid; winner uuid; back int;
begin
  if p_week is null or p_week >= open_week then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  select host_id, gold into host, back from public.race_stakes where week = p_week and user_id = uid;
  if host is null then raise exception 'no_reward' using errcode = 'P0001'; end if;
  if exists (select 1 from public.race_pots where week = p_week and host_id = host) then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  winner := private.race_stake_settle(p_week, host);
  return jsonb_build_object('gold', case when winner = uid then (select p.gold from public.race_pots p where p.week = p_week and p.host_id = host)
                                         when winner is null then back else 0 end,
                            'winner', winner, 'state', private.store_state_for(uid));
end $$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-race-stakes', '17 * * * *', 'select private.race_stake_tick()');
  end if;
end $$;
