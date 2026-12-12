do $$
declare cid uuid := (select (value #>> '{}')::uuid from public.world_flags where key = 'rehearsal_collector'); f text;
begin
  if exists (select 1 from public.bots b join public.profiles p on p.id = b.user_id where not b.startup and not b.collector and (p.deleted_at is null or b.active)) then raise exception 'an old fake player is still alive'; end if;
  if exists (select 1 from public.bots b join public.leaderboard_entries e on e.user_id = b.user_id where not b.startup and not b.collector) then raise exception 'an old fake player is still ranked'; end if;
  if exists (select 1 from public.bot_companies) or exists (select 1 from public.bot_ledger) then raise exception 'bot companies remain'; end if;
  if exists (select 1 from public.job_runs where name = 'bots') then raise exception 'the bot job remains'; end if;
  if not exists (select 1 from public.profiles where id = cid and deleted_at is null) then raise exception 'the auction collector was removed with the fake players'; end if;
  foreach f in array array['private.bot_tick()', 'private.bot_create(int)', 'private.bot_ensure(int)', 'private.bot_desk(bigint)', 'private.bot_trade(bigint)', 'private.bot_companies_run(public.profiles,bigint)'] loop
    if to_regprocedure(f) is not null then raise exception '% still exists', f; end if;
  end loop;
  if to_regprocedure('private.bot_awake(uuid)') is null or to_regprocedure('private.bot_post(uuid,text,text,numeric)') is null then raise exception 'a helper still used by auctions or company offers was dropped'; end if;
  perform private.cp_seed_world();
  if (select count(*) from private.computer_players) <> 46 then raise exception 'computer players cannot be seeded after the upgrade'; end if;
end $$;
