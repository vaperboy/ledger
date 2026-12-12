insert into public.job_runs (name, every) values ('computer_players', interval '1 day') on conflict (name) do nothing;

create or replace function private.run_due_jobs() returns integer language plpgsql security definer set search_path = '' as $$
declare j public.job_runs; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_claims text := current_setting('request.jwt.claims', true);
begin
  for j in select * from public.job_runs where last_run is null or last_run + every <= now() order by name for update skip locked loop
    update public.job_runs set last_run = now() where name = j.name;
    begin
      if j.name = 'auctions' then perform private.settle_due_auctions();
      elsif j.name = 'bots' then perform private.bot_tick();
      elsif j.name = 'orders' then perform private.expire_orders();
      elsif j.name = 'supply' then perform private.run_supply_week(date_trunc('week', now())::date - 7);
      elsif j.name = 'startups' then perform private.run_startup_expiry();
      elsif j.name = 'ventures' then perform private.run_venture_housekeeping();
      elsif j.name = 'news' then perform private.run_news_cleanup();
      elsif j.name = 'elections' then perform private.run_election_cycle();
      elsif j.name = 'market' then perform private.market_tick();
      elsif j.name = 'exchange' then perform private.exchange_tick();
      elsif j.name = 'computer_players' then perform private.cp_run_all();
      end if;
      n := n + 1;
    exception when others then
      raise warning 'job % failed: %', j.name, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claims', coalesce(was_claims, ''), true);
  return n;
end $$;
