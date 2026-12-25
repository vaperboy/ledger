alter table public.leaderboard_entries add column if not exists company_earned numeric(20, 2);

create or replace function private.board_week_profit() returns trigger language plpgsql security definer set search_path = '' as $$
declare acct public.player_accounts; bought numeric; gain numeric;
begin
  select * into acct from public.player_accounts where owner_id = new.user_id;
  if not found then return new; end if;
  if tg_op = 'UPDATE' and acct.game_week = old.weeks_played and new.company_earned is not distinct from old.company_earned and not private.is_computer(new.user_id) then
    new.weeks_played := old.weeks_played;
    new.week_profit := old.week_profit;
    return new;
  end if;
  bought := coalesce((select sum(case when c.kind = 'prize' then c.amount else private.claim_value(c) end) from public.money_claims c where c.user_id = new.user_id), 0);
  gain := new.trading_result - bought - coalesce(acct.loan_total, 0);
  new.weeks_played := acct.game_week;
  new.week_profit := round(least(coalesce(new.company_earned, gain), gain) / greatest(1, acct.game_week), 2);
  return new;
end $$;

create or replace trigger board_week_profit before insert or update of trading_result, company_earned on public.leaderboard_entries
  for each row execute function private.board_week_profit();

create or replace function public.publish_company_earned(p_earned numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.require_free(uid, 'trade');
  if p_earned is null or p_earned <> p_earned or p_earned not between -1000000000000 and 1000000000000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  update public.leaderboard_entries set company_earned = round(p_earned, 2), updated_at = updated_at where user_id = uid;
  return jsonb_build_object('accepted', found);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest)
  select 'publish_company_earned', g.per_minute, g.per_day, g.needs_apple, g.needs_attest from private.gate_rules g where g.rpc = 'publish_leaderboard'
on conflict (rpc) do nothing;

revoke execute on function public.publish_company_earned(numeric) from public, anon, authenticated;
grant execute on function public.publish_company_earned(numeric) to authenticated;
