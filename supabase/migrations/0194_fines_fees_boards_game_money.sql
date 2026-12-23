create or replace function public.read_leaderboards(p_scope text default 'global', p_limit int default 300) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); n int := least(greatest(coalesce(p_limit, 300), 10), 500); my_country text; my_cities text[];
begin
  if p_scope not in ('global', 'city', 'country') then raise exception 'invalid_scope' using errcode = 'P0001'; end if;
  select country_code into my_country from public.profiles where id = uid;
  select coalesce(array_agg(distinct lower(c.city)), '{}') into my_cities from public.companies_public c where c.owner_id = uid and c.city <> '';
  return coalesce((
    with visible as (
      select e.user_id, p.display_name, e.game_week, e.net_worth, e.trading_result
        from public.leaderboard_entries e join public.profiles p on p.id = e.user_id
       where p.deleted_at is null and p.adult_confirmed and p.privacy = 'public' and e.user_id <> uid
         and (not p.is_bot or exists (select 1 from public.bots b where b.user_id = p.id and b.active))
         and not private.is_blocked_between(uid, e.user_id)
         and e.net_worth <= private.board_const('review_nok')
         and (p_scope = 'global'
              or (p_scope = 'country' and p.country_code = my_country)
              or (p_scope = 'city' and exists (select 1 from public.companies_public c where c.owner_id = e.user_id and lower(c.city) = any (my_cities))))),
    a as (select * from visible order by net_worth desc, display_name limit n),
    b as (select * from visible order by trading_result desc, display_name limit n)
    select jsonb_agg(jsonb_build_object('playerID', x.user_id, 'name', x.display_name, 'week', x.game_week,
                                        'netWorth', x.net_worth, 'tradingResult', x.trading_result))
      from (select * from a union select * from b) x), '[]'::jsonb);
end $$;

create or replace function public.record_conviction(p_player uuid, p_kind public.conviction_kind, p_summary text, p_fine numeric default 0, p_currency text default null,
  p_trade_ban_days int default null, p_office_ban_days int default null, p_vote_ban_days int default null, p_gold_ban_days int default null, p_report uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare cid uuid; cc text; owed numeric; paid numeric; note jsonb;
begin
  if not exists (select 1 from public.profiles where id = p_player) then raise exception 'not_found' using errcode = 'P0001'; end if;
  insert into public.convictions (player_id, kind, summary, fine, currency, trade_ban_until, office_ban_until, vote_ban_until, gold_ban_until, report_id)
    values (p_player, p_kind, p_summary, coalesce(p_fine, 0), p_currency,
            case when coalesce(p_trade_ban_days, 0) > 0 then now() + make_interval(days => p_trade_ban_days) end,
            case when coalesce(p_office_ban_days, 0) > 0 then now() + make_interval(days => p_office_ban_days) end,
            case when coalesce(p_vote_ban_days, 0) > 0 then now() + make_interval(days => p_vote_ban_days) end,
            case when coalesce(p_gold_ban_days, 0) > 0 then now() + make_interval(days => p_gold_ban_days) end, p_report) returning id into cid;
  if coalesce(p_fine, 0) > 0 then
    note := jsonb_build_object('convictionID', cid);
    if private.is_computer(p_player) or exists (select 1 from public.profiles p where p.id = p_player and p.is_bot) then
      perform private.settle(p_player, -p_fine, p_currency, 'conviction_fine', cid::text, 'Fine: ' || p_summary, note);
    else
      note := note || jsonb_build_object('inGameMoney', true);
      perform pg_advisory_xact_lock(hashtextextended('wallet:' || p_player::text, 0));
      owed := round(private.fx_convert(p_fine, p_currency, 'NOK'), 2);
      paid := least(owed, greatest(0, private.money_balance(p_player)));
      if paid > 0 then
        perform private.settle(p_player, -paid, private.wallet_currency(p_player), 'conviction_fine', cid::text, 'Fine: ' || p_summary, note);
      end if;
      if owed > paid then
        perform private.settle_raw(p_player, -round((owed - paid) / private.market_fx(p_currency), 2), p_currency, 'conviction_fine', cid::text, 'Fine: ' || p_summary, note);
      end if;
    end if;
    select country_code into cc from public.profiles where id = p_player;
    perform private.treasury_post(cc, p_fine, 'conviction_fine', cid::text);
  end if;
  if p_report is not null then update public.reports set status = 'reviewed' where id = p_report; end if;
  if coalesce(p_trade_ban_days, 0) > 0 then update public.exchange_orders set status = 'cancelled' where trader_id = p_player and status = 'open'; end if;
  return cid;
end $$;

create or replace function public.quash_conviction(p_conviction uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c public.convictions; cc text;
begin
  select * into c from public.convictions where id = p_conviction and quashed_at is null for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  update public.convictions set quashed_at = now() where id = c.id;
  if c.fine > 0 then
    if exists (select 1 from public.settlements s where s.recipient_id = c.player_id and s.kind = 'conviction_fine' and s.ref = c.id::text and s.meta ? 'inGameMoney') then
      perform private.settle_local(c.player_id, c.fine, c.currency, 'conviction_refund', c.id::text, 'Fine returned: conviction quashed', jsonb_build_object('convictionID', c.id));
    else
      perform private.settle(c.player_id, c.fine, c.currency, 'conviction_refund', c.id::text, 'Fine returned: conviction quashed', jsonb_build_object('convictionID', c.id));
    end if;
    select country_code into cc from public.profiles where id = c.player_id;
    perform private.treasury_post(cc, -c.fine, 'conviction_refund', c.id::text);
  end if;
end $$;

do $$
declare def text := pg_get_functiondef('public.hire_accountant_office(uuid, text, text)'::regprocedure); pairs text[]; i int;
begin
  pairs := array[
    'private.settle(uid, -o.hire_fee,', 'private.settle_local(uid, -o.hire_fee,',
    'private.settle(o.owner_id, o.hire_fee,', 'private.settle_local(o.owner_id, o.hire_fee,'];
  for i in 1..cardinality(pairs) / 2 loop
    if position(pairs[2 * i - 1] in def) = 0 then raise exception 'hire_accountant_office has changed: %', pairs[2 * i - 1]; end if;
    def := replace(def, pairs[2 * i - 1], pairs[2 * i]);
  end loop;
  execute def;
end $$;
