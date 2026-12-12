create temp table retired_bots on commit drop as
  select b.user_id from public.bots b where not b.startup and not b.collector
  union select p.id from public.profiles p where p.is_bot and not exists (select 1 from public.bots x where x.user_id = p.id);

update public.supply_contracts set ended_at = now(), end_reason = 'stopped'
 where ended_at is null and (supplier_id in (select user_id from retired_bots) or buyer_id in (select user_id from retired_bots));
update public.supply_listings set stopped = true where not stopped and owner_id in (select user_id from retired_bots);
update public.exchange_orders set status = 'cancelled' where status = 'open' and trader_id in (select user_id from retired_bots);
update public.exchange_listings set delisted_at = now() where delisted_at is null and owner_id in (select user_id from retired_bots);
update public.player_market_listings set status = 'withdrawn', closed_at = now() where status = 'live' and seller_id in (select user_id from retired_bots);
delete from public.leaderboard_entries where user_id in (select user_id from retired_bots);
delete from public.companies_public where owner_id in (select user_id from retired_bots);
delete from public.desk_requests where seller_id in (select user_id from retired_bots) or buyer_id in (select user_id from retired_bots);
delete from public.bot_ledger;
delete from public.bot_companies;
update public.bots set active = false where user_id in (select user_id from retired_bots);
update public.profiles set deleted_at = now() where id in (select user_id from retired_bots) and deleted_at is null;
delete from public.job_runs where name = 'bots';

create or replace function private.supply_fill() returns int language sql security definer set search_path = '' as $$ select 0; $$;

create or replace function public.admin_bots() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  return jsonb_build_object('paused', true, 'count', 0, 'automatic', 0, 'active', 0, 'companies', '[]'::jsonb);
end $$;

create or replace function public.admin_bots_pause(p_paused boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  if p_paused is null then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_bots_count(p_count int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin();
begin
  if p_count is not null and p_count not between 0 and 40 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function private.run_due_jobs() returns integer language plpgsql security definer set search_path = '' as $$
declare j public.job_runs; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_claims text := current_setting('request.jwt.claims', true);
begin
  for j in select * from public.job_runs where last_run is null or last_run + every <= now() order by name for update skip locked loop
    update public.job_runs set last_run = now() where name = j.name;
    begin
      if j.name = 'auctions' then perform private.settle_due_auctions();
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

drop function private.bot_tick();
drop function private.bot_tick_run();
drop function private.bot_companies_run(public.profiles, bigint);
drop function private.bot_company_open(uuid);
drop function private.bot_company_tick(public.bot_companies, bigint);
drop function private.bot_company_close(public.bot_companies);
drop function private.bot_retire();
drop function private.bot_ensure(int);
drop function private.bot_create(int);
drop function private.bot_events(public.bots, public.profiles, bigint);
drop function private.bot_quote(public.exchange_listings, bigint);
drop function private.bot_actions(public.profiles, bigint);
drop function private.bot_actions_json(uuid, uuid, text);
drop function private.bot_desk(bigint);
drop function private.bot_answer_request(public.desk_requests);
drop function private.bot_supplier_answer(public.desk_requests);
drop function private.bot_supply_offer(public.bot_companies, text, uuid);
drop function private.bot_sync_supply(uuid);
drop function private.bot_trade(bigint);
drop function private.bot_company_offers(bigint);
drop function private.bot_offer_rate(numeric);
drop function private.bot_net(uuid);
drop function private.bot_cities(text);
drop function private.bot_market_room(text, text, text);
drop function private.bot_market_bots(text, text, text);
drop function private.bot_urgency(uuid, text);
drop function private.bot_weekly_need(uuid, text);
drop function private.bot_week_sales(uuid);
drop function private.bot_week_costs(uuid);
drop function private.bot_contracted(uuid, text);
drop function private.bot_target();
drop function private.bot_target_auto();
drop function private.bot_pick(text[], int);
