create or replace function private.is_linked(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from auth.users u where u.id = uid and not coalesce(u.is_anonymous, false));
$$;

create or replace function private.require_linked(uid uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_linked(uid) then raise exception 'link_account' using errcode = 'P0001'; end if;
end $$;

insert into private.store_flags (key, enabled) values ('ad_verification', false) on conflict (key) do nothing;

create table private.ad_views (
  transaction_id text primary key check (char_length(transaction_id) between 1 and 128),
  user_id uuid not null references public.profiles (id) on delete cascade,
  claim_id text not null check (char_length(claim_id) between 8 and 64),
  ad_unit text not null default '' check (char_length(ad_unit) <= 128),
  verified_at timestamptz not null default now()
);
create index ad_views_claim on private.ad_views (user_id, claim_id);

create or replace function public.record_ad_view(p_transaction text, p_user uuid, p_claim text, p_ad_unit text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare got int;
begin
  if p_transaction is null or char_length(p_transaction) not between 1 and 128 or p_claim is null or char_length(p_claim) not between 8 and 64
     or char_length(coalesce(p_ad_unit, '')) > 128 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  insert into private.ad_views (transaction_id, user_id, claim_id, ad_unit) values (p_transaction, p_user, p_claim, coalesce(p_ad_unit, ''))
    on conflict (transaction_id) do nothing;
  get diagnostics got = row_count;
  return jsonb_build_object('recorded', got > 0);
end $$;

create or replace function public.admin_set_ad_verification(p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin();
begin
  if p_on is null then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  update private.store_flags set enabled = p_on where key = 'ad_verification';
end $$;

create or replace function public.claim_ad_gold(p_claim text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev public.ad_claims; t jsonb; v_today int := private.era_day(); v_gold int; sup boolean;
begin
  perform private.require_free(uid, 'gold');
  perform private.require_linked(uid);
  if p_claim is null or char_length(p_claim) not between 8 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  perform private.wallet(uid);
  select * into prev from public.ad_claims where user_id = uid and claim_id = p_claim;
  if found then return jsonb_build_object('ok', true, 'gold', prev.gold, 'repeat', true, 'state', private.store_state_for(uid)); end if;
  if coalesce((select f.enabled from private.store_flags f where f.key = 'ad_verification'), false)
     and not exists (select 1 from private.ad_views v where v.user_id = uid and v.claim_id = p_claim) then
    return jsonb_build_object('ok', false, 'reason', 'unverified', 'state', private.store_state_for(uid));
  end if;
  t := private.ad_terms(uid);
  if (t ->> 'used')::int >= (t ->> 'perDay')::int then
    return jsonb_build_object('ok', false, 'reason', 'daily_limit', 'state', private.store_state_for(uid));
  end if;
  if t ->> 'nextAt' is not null then
    return jsonb_build_object('ok', false, 'reason', 'cooldown', 'wait', ceil((t ->> 'nextAt')::numeric - extract(epoch from now()))::int,
                              'state', private.store_state_for(uid));
  end if;
  sup := private.is_supporter(uid);
  v_gold := (t ->> 'gold')::int;
  insert into public.ad_claims (user_id, claim_id, day, gold) values (uid, p_claim, v_today, v_gold);
  update public.gold_wallets set ads_watched = ads_watched + 1 where user_id = uid;
  perform private.store_credit(uid, v_gold, 'ad', p_claim);
  if not sup and private.is_supporter(uid) then perform private.refresh_supporter(uid); end if;
  return jsonb_build_object('ok', true, 'gold', v_gold, 'state', private.store_state_for(uid));
end $$;

create or replace function private.level_pace(uid uuid) returns int language sql stable security definer set search_path = '' as $$
  select case when private.is_admin(uid) then 1000 else coalesce((
    select max(l) from (
      select greatest(1, ceil(extract(epoch from now() - p.created_at) / 86400))::int as days, coalesce(e.game_week, 0) as wk
        from public.profiles p left join public.leaderboard_entries e on e.user_id = p.id where p.id = uid) x
      cross join generate_series(1, 100) l
     where 25 * l * (l - 1) <= 3000 + 100 * x.days + 20 * x.wk), 1) end;
$$;

create or replace function public.claim_level_gold(p_level int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w public.gold_wallets; v_today int := private.era_day(); base int; target int; gold int := 0;
        c record; s int; cards jsonb := '[]'::jsonb; done text[] := '{}'; pace int;
begin
  if p_level is null or p_level < 1 or p_level > 1000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  w := private.wallet(uid);
  pace := private.level_pace(uid);
  base := case when w.level_day = v_today then w.level_day_base else w.level_gold_paid end;
  target := least(p_level, base + 30, pace);
  if target > w.level_gold_paid then
    gold := coalesce((select sum(r.gold) from private.store_level_rewards r where r.level > w.level_gold_paid and r.level <= target), 0);
    update public.gold_wallets set level_gold_paid = target, level_day = v_today, level_day_base = base where user_id = uid;
    perform private.store_credit(uid, gold, 'level', target::text);
  end if;
  for c in
    select lc.card_id, coalesce(i.rarity, 'common') as rarity from private.store_level_cards lc
      left join private.store_items i on i.id = lc.card_id
     where lc.level <= greatest(target, w.level_gold_paid)
       and not exists (select 1 from public.level_card_grants g where g.user_id = uid and g.card_id = lc.card_id)
     order by lc.level
  loop
    insert into public.level_card_grants (user_id, card_id) values (uid, c.card_id);
    s := private.pick_serial(uid, c.card_id, c.rarity);
    done := done || private.cabinet_add(uid, c.card_id, s, 'found', 'level');
    cards := cards || jsonb_build_array(jsonb_build_object('defID', c.card_id, 'serial', s));
  end loop;
  return jsonb_build_object('gold', gold, 'paidTo', greatest(target, w.level_gold_paid), 'paced', p_level > pace, 'cards', cards, 'completed', to_jsonb(done),
                            'state', private.store_state_for(uid));
end $$;

create or replace function private.cash_ceiling(uid uuid, p_currency text) returns numeric language sql stable security definer set search_path = '' as $$
  select case when p.is_bot then 1000000000000::numeric
              else greatest(private.board_const('start_nok'),
                            3 * greatest(coalesce(e.net_worth, 0), 0) * private.market_fx(private.country_currency(p.country_code)))
                   / private.market_fx(p_currency) end
    from public.profiles p left join public.leaderboard_entries e on e.user_id = p.id
   where p.id = uid;
$$;

create or replace function private.auction_cash_check(uid uuid, aid uuid, amount bigint, cash bigint) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare c record; usable numeric;
begin
  perform pg_advisory_xact_lock(hashtextextended('auction_hold:' || uid::text, 0));
  select * into c from private.auction_committed(uid, aid);
  if c.n >= 10 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  usable := least(cash, coalesce(private.cash_ceiling(uid, 'NOK'), 0));
  if cash is null or cash < 0 or amount + c.total > usable then raise exception 'auction_cash' using errcode = 'P0001'; end if;
end $$;

create or replace function private.bound_offer_cash() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.buyer_cash := least(new.buyer_cash,
    round(coalesce(private.cash_ceiling(new.buyer_id, (select l.currency from public.company_listings l where l.id = new.listing_id)), 0), 2));
  return new;
end $$;
create trigger company_offers_cash_bound before insert or update of buyer_cash on public.company_offers
  for each row execute function private.bound_offer_cash();

create or replace function public.place_live_order(p_listing uuid, p_side public.exchange_side, p_shares bigint, p_price numeric, p_currency text, p_cash numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.exchange_listings; cb numeric[]; ib text; nav numeric; px numeric; cc text; open_now boolean; market boolean := p_price is null;
        oid uuid; filled bigint := 0; left_over bigint; need numeric; reserved numeric; is_queued boolean; ccb text;
begin
  perform private.require_free(uid, 'trade');
  select * into l from public.exchange_listings where id = p_listing and delisted_at is null for update;
  if not found or private.is_blocked_between(uid, l.owner_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_currency <> l.currency then raise exception 'currency_mismatch' using errcode = 'P0001'; end if;
  if p_shares is null or p_shares <= 0 or (not market and p_price <= 0) then raise exception 'invalid_order' using errcode = 'P0001'; end if;
  if now() - (select created_at from public.profiles where id = uid) < private.weeks(4) then raise exception 'new_account' using errcode = 'P0001'; end if;
  cc := private.exchange_cc(l.id);
  open_now := private.exchange_is_open(cc);
  if market and not open_now then raise exception 'market_closed' using errcode = 'P0001'; end if;
  nav := private.exchange_nav(l);
  cb := private.exchange_close_bounds(l);
  px := case when market then (case when p_side = 'buy' then cb[2] else cb[1] end) else round(p_price, 4) end;
  if px < nav * private.rule_num('band.exchange_low') or px > nav * private.rule_num('band.exchange_high') then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if px < cb[1] or px > cb[2] then raise exception 'outside_day_limit' using errcode = 'P0001'; end if;
  if p_side = 'buy' and uid <> l.owner_id and p_shares > private.exchange_buyable(l, uid) then raise exception 'holder_cap' using errcode = 'P0001'; end if;
  if p_side = 'sell' and uid = l.owner_id then
    ib := private.exchange_insider_block(l);
    if ib is not null then raise exception using message = ib, errcode = 'P0001'; end if;
  end if;
  if p_side = 'sell' and p_shares > private.exchange_sellable(l, uid) then raise exception 'too_many' using errcode = 'P0001'; end if;
  if (select count(*) from public.exchange_orders where trader_id = uid and status = 'open') >= private.exchange_const('open_orders')::int then raise exception 'too_many_orders' using errcode = 'P0001'; end if;
  if p_side = 'buy' then
    select country_code into ccb from public.profiles where id = uid;
    need := round(p_shares * px * (1 + private.transfer_tax_rate(ccb)), 2);
    select coalesce(sum(o.remaining * o.price), 0) into reserved from public.exchange_orders o where o.trader_id = uid and o.status = 'open' and o.side = 'buy';
    if p_cash is null or need + reserved > least(p_cash, private.cash_ceiling(uid, l.currency)) then raise exception 'exchange_cash' using errcode = 'P0001'; end if;
  end if;
  is_queued := not open_now;
  insert into public.exchange_orders (listing_id, trader_id, side, shares, remaining, price, queued) values (l.id, uid, p_side, p_shares, p_shares, px, is_queued) returning id into oid;
  if not is_queued then
    filled := private.exchange_match(oid);
    if market then update public.exchange_orders set status = 'cancelled' where id = oid and status = 'open'; end if;
  end if;
  select remaining into left_over from public.exchange_orders where id = oid;
  return jsonb_build_object('orderID', oid, 'filled', filled, 'remaining', case when market then 0 else left_over end, 'queued', is_queued,
                            'opensAt', case when is_queued then private.exchange_next_open(cc) else null end);
end $$;

create table private.store_regions (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  storefront text not null check (char_length(storefront) between 2 and 8),
  seen_at timestamptz not null default now()
);

create or replace function private.paid_boxes_barred(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.country_code in ('BE', 'NL') from public.profiles p where p.id = uid), false)
      or exists (select 1 from private.store_regions r where r.user_id = uid and upper(r.storefront) in ('BEL', 'NLD', 'BE', 'NL'));
$$;

create or replace function private.box_gold(p_kind text) returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select k.price from private.store_box_kinds k where k.kind = p_kind), 0);
$$;

CREATE OR REPLACE FUNCTION public.grant_purchase(p_user uuid, p_original_transaction_id text, p_product_id text, p_tx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare pr private.store_gold_products; w public.gold_wallets; owner uuid; total int := 0; v_season int := private.current_season();
        v_perk text; tiers int := 0; got int; token text; storefront text; v_box_kind text; v_box_count int := 0;
begin
  perform private.check_transaction(p_original_transaction_id, p_product_id, p_tx);
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  token := nullif(lower(coalesce(p_tx ->> 'appAccountToken', '')), '');
  if token is not null and token <> p_user::text then raise exception 'wrong_account' using errcode = 'P0001'; end if;
  if nullif(p_tx ->> 'revocationDate', '') is not null then
    return private.revoke_transaction(p_original_transaction_id) || jsonb_build_object('granted', false, 'state', private.store_state_for(p_user));
  end if;
  if coalesce(p_tx ->> 'environment', '') <> 'Production' and not private.sandbox_allowed(p_user) then
    raise exception 'sandbox_purchase' using errcode = 'P0001';
  end if;
  select * into pr from private.store_gold_products where product_id = p_product_id;
  if not found then raise exception 'unknown_product' using errcode = 'P0001'; end if;
  storefront := upper(nullif(left(coalesce(p_tx ->> 'storefront', ''), 8), ''));
  if storefront is not null and char_length(storefront) >= 2 then
    insert into private.store_regions (user_id, storefront) values (p_user, storefront)
      on conflict (user_id) do update set storefront = excluded.storefront, seen_at = now();
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || p_user::text));

  if pr.kind = 'plan' then
    insert into public.store_plans (original_transaction_id, user_id, product_id, expires_at)
      values (p_original_transaction_id, p_user, p_product_id, to_timestamp(nullif(p_tx ->> 'expiresDate', '')::numeric / 1000))
      on conflict (original_transaction_id, user_id) do update
        set expires_at = greatest(public.store_plans.expires_at, excluded.expires_at), product_id = excluded.product_id, updated_at = now();
    if (select count(*) from public.store_plans where original_transaction_id = p_original_transaction_id) > 3 then
      raise exception 'too_many_accounts' using errcode = 'P0001';
    end if;
    return jsonb_build_object('granted', true, 'kind', 'plan', 'gold', 0, 'state', private.store_state_for(p_user));
  end if;

  select user_id into owner from public.store_transactions where original_transaction_id = p_original_transaction_id;
  if owner is not null then
    return jsonb_build_object('granted', false, 'reason', case when owner = p_user then 'already' else 'other_account' end, 'gold', 0,
                              'state', private.store_state_for(p_user));
  end if;
  w := private.wallet(p_user);
  if pr.kind = 'gold' then
    total := pr.gold + case when w.first_purchase_done then 0 else pr.gold / 2 end;
    update public.gold_wallets set first_purchase_done = true where user_id = p_user;
  elsif pr.kind = 'pass' then
    total := pr.gold;
    if pr.box_kind is not null and pr.box_count > 0 then
      if private.paid_boxes_barred(p_user) then
        total := total + pr.box_count * private.box_gold(pr.box_kind);
      else
        v_box_kind := pr.box_kind;
        v_box_count := pr.box_count;
        perform private.add_boxes(p_user, pr.box_kind, pr.box_count);
      end if;
    end if;
    tiers := case when p_product_id = 'com.ledger.season.levels' then private.store_setting('levelsTiers') else 0 end;
    insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, v_season, p_product_id, tiers)
      on conflict (user_id, season) do update set bonus_tiers = greatest(public.pass_owners.bonus_tiers, excluded.bonus_tiers);
  elsif pr.kind = 'perk' then
    v_perk := case when p_product_id = 'com.ledger.founder' then 'founder' else 'pro' end;
    if not exists (select 1 from public.store_perks k where k.user_id = p_user and k.perk = v_perk) then
      total := pr.gold;
      insert into public.store_perks (user_id, perk, original_transaction_id, gold) values (p_user, v_perk, p_original_transaction_id, total);
    end if;
    if v_perk = 'founder' and v_season = 1 then
      insert into public.pass_owners (user_id, season, source, bonus_tiers) values (p_user, 1, 'founder', private.store_setting('founderPassTiers'))
        on conflict do nothing;
      get diagnostics got = row_count;
      if got > 0 then tiers := private.store_setting('founderPassTiers'); end if;
    end if;
  end if;
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id, environment, gold, box_kind, box_count, season)
    values (p_original_transaction_id, p_user, p_product_id, left(coalesce(p_tx ->> 'transactionId', p_original_transaction_id), 64),
            left(coalesce(p_tx ->> 'environment', ''), 20), total, v_box_kind, v_box_count, v_season);
  perform private.store_credit(p_user, total, 'purchase', p_original_transaction_id);
  return jsonb_build_object('granted', true, 'kind', pr.kind, 'gold', total, 'boxKind', v_box_kind, 'boxes', v_box_count,
                            'passTiers', tiers, 'season', v_season, 'state', private.store_state_for(p_user));
end $function$;

create or replace function public.claim_pass_tier(p_season int, p_track text, p_tier int, p_season_xp int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v_season int := private.current_season(); rw private.store_pass_rewards; got int;
        done text[] := '{}'; item jsonb; s int; rar text; v_kind text; v_amount int;
begin
  perform private.require_free(uid, 'gold');
  if p_season is distinct from v_season then raise exception 'season_over' using errcode = 'P0001'; end if;
  if p_track is null or p_track not in ('f', 'p') or p_tier is null or p_tier < 1 or p_tier > 50
     or p_season_xp is null or p_season_xp < 0 or p_season_xp > 7000 then
    raise exception 'invalid_value' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select * into rw from private.store_pass_rewards where season = private.pass_season_def(v_season) and track = p_track and tier = p_tier;
  if not found then raise exception 'no_reward' using errcode = 'P0001'; end if;
  if p_track = 'p' and not private.has_premium(uid, v_season) then raise exception 'needs_premium' using errcode = 'P0001'; end if;
  if p_tier > private.pass_tier_ceiling(uid, v_season, p_season_xp) then raise exception 'tier_not_reached' using errcode = 'P0001'; end if;
  insert into public.pass_claims (user_id, season, track, tier, reward_id) values (uid, v_season, p_track, p_tier, rw.reward_id) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  v_kind := rw.kind;
  v_amount := rw.amount;
  if v_kind = 'box' and p_track = 'p' and private.paid_boxes_barred(uid) then
    v_kind := 'gold';
    v_amount := rw.amount * private.box_gold('cabinet');
  end if;
  if v_kind = 'gold' then
    perform private.store_credit(uid, v_amount, 'pass', v_season || p_track || p_tier);
  elsif v_kind = 'box' then
    perform private.add_boxes(uid, 'free', v_amount);
  elsif v_kind in ('profileCard', 'companyCard', 'artifact') then
    select rarity into rar from private.store_items where id = rw.reward_id;
    s := private.pick_serial(uid, rw.reward_id, coalesce(rar, 'common'));
    done := private.cabinet_add(uid, rw.reward_id, s, 'found', 'pass');
    item := jsonb_build_object('defID', rw.reward_id, 'serial', s);
  elsif v_kind <> 'xp' then
    insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, rw.reward_id, 'pass') on conflict do nothing;
  end if;
  return jsonb_build_object('reward', jsonb_build_object('id', rw.reward_id, 'kind', v_kind, 'amount', v_amount, 'item', item),
                            'completed', to_jsonb(done), 'state', private.store_state_for(uid));
end $$;

create or replace function public.claim_login_day() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w public.gold_wallets; v_today int := private.era_day(); n int; gold int; box int;
begin
  perform private.require_linked(uid);
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  perform private.settle_pass_seasons(uid);
  w := private.wallet(uid);
  if w.streak_day >= v_today then
    return jsonb_build_object('opened', false, 'count', w.streak_count, 'best', w.streak_best, 'gold', 0, 'boxes', 0, 'state', private.store_state_for(uid));
  end if;
  n := case when w.streak_day = 0 then 1 when v_today - w.streak_day <= 7 then w.streak_count + 1 else greatest(1, w.streak_count / 2) + 1 end;
  gold := least(3, 1 + n / 10);
  box := case when n % 7 = 0 then 1 else 0 end;
  update public.gold_wallets set streak_count = n, streak_best = greatest(streak_best, n), streak_day = v_today where user_id = uid;
  perform private.store_credit(uid, gold, 'login', v_today::text);
  if box > 0 then perform private.add_boxes(uid, 'free', box); end if;
  return jsonb_build_object('opened', true, 'count', n, 'best', greatest(w.streak_best, n), 'gold', gold, 'boxes', box, 'state', private.store_state_for(uid));
end $$;

create or replace function public.claim_race_gold(p_week int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); wk int := private.friend_week(); mine numeric; my_name text; racers int; place int; gold int; got int;
begin
  perform private.require_linked(uid);
  if p_week is null or p_week >= wk or p_week < wk - 4 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select growth into mine from public.friend_race_scores where user_id = uid and week = p_week;
  if mine is null then raise exception 'no_reward' using errcode = 'P0001'; end if;
  my_name := private.display_name(uid);
  with field as (
    select s.user_id, s.growth, private.display_name(s.user_id) as nm from public.friend_race_scores s
     where s.week = p_week and (s.user_id = uid or (s.user_id in (select private.friend_ids(uid)) and private.is_linked(s.user_id))))
  select count(*), 1 + count(*) filter (where user_id <> uid and (growth > mine or (growth = mine and nm < my_name)))
    into racers, place from field;
  gold := case when place < racers then (array[3, 2, 1])[place] else null end;
  if gold is null then raise exception 'no_reward' using errcode = 'P0001'; end if;
  insert into public.race_gold_claims (user_id, week, gold) values (uid, p_week, gold) on conflict do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'already_claimed' using errcode = 'P0001'; end if;
  perform private.store_credit(uid, gold, 'race', p_week::text);
  return jsonb_build_object('gold', gold, 'place', place, 'state', private.store_state_for(uid));
end $$;

create or replace function public.claim_mission_gold(mission_id text, period_key text, gold int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v_today int := private.era_day(); v_week int := private.era_day() / 7; prev public.mission_gold;
        day_used int; week_used int; pay int; v_drop text;
begin
  perform private.require_free(uid, 'gold');
  perform private.require_linked(uid);
  if mission_id is null or char_length(mission_id) not between 1 and 80 or period_key is null or char_length(period_key) not between 1 and 40
     or gold is null or gold < 0 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtext('store:' || uid::text));
  select * into prev from public.mission_gold m where m.user_id = uid and m.period_key = claim_mission_gold.period_key and m.mission_id = claim_mission_gold.mission_id;
  if found then return jsonb_build_object('ok', true, 'gold', prev.gold, 'repeat', true, 'state', private.store_state_for(uid)); end if;
  day_used := coalesce((select sum(m.gold) from public.mission_gold m where m.user_id = uid and m.day = v_today), 0);
  week_used := coalesce((select sum(m.gold) from public.mission_gold m where m.user_id = uid and m.week = v_week), 0);
  pay := greatest(0, least(gold, private.store_extra('missionGold'), private.store_extra('missionGoldPerDay') - day_used,
                           private.store_extra('missionGoldPerWeek') - week_used));
  insert into public.mission_gold (user_id, period_key, mission_id, day, week, gold)
    values (uid, claim_mission_gold.period_key, claim_mission_gold.mission_id, v_today, v_week, pay);
  perform private.store_credit(uid, pay, 'mission', left(claim_mission_gold.period_key || ':' || claim_mission_gold.mission_id, 80));
  if not exists (select 1 from public.mission_drops d where d.user_id = uid and d.day = v_today) and random() < 0.25 then
    select c.id into v_drop from private.store_cosmetics c
     where c.source = 'mission' and not exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = c.id)
     order by random() limit 1;
    if v_drop is not null then
      insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (uid, v_drop, 'mission') on conflict do nothing;
      insert into public.mission_drops (user_id, cosmetic_id, day) values (uid, v_drop, v_today) on conflict do nothing;
    end if;
  end if;
  return jsonb_build_object('ok', true, 'gold', pay, 'cosmetic', v_drop, 'state', private.store_state_for(uid));
end $$;

alter table public.push_outbox add column if not exists claimed_at timestamptz;
alter table public.push_outbox add column if not exists attempts int not null default 0;

create or replace function public.claim_push_batch(p_limit int default 100) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n int := least(greatest(coalesce(p_limit, 100), 1), 500); out jsonb;
begin
  with picked as (
    select o.id from public.push_outbox o
     where o.sent_at is null and o.attempts < 3 and o.created_at > now() - interval '1 day'
       and (o.claimed_at is null or o.claimed_at < now() - interval '5 minutes')
     order by o.id limit n for update skip locked),
  marked as (
    update public.push_outbox o set claimed_at = now(), attempts = o.attempts + 1
      from picked where o.id = picked.id
    returning o.id, o.user_id, o.category, o.title, o.body)
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'user_id', m.user_id, 'category', m.category, 'title', m.title, 'body', m.body) order by m.id), '[]'::jsonb)
    into out from marked m;
  return out;
end $$;

create or replace function public.finish_push(p_ids bigint[]) returns int
language plpgsql security definer set search_path = '' as $$
declare got int;
begin
  update public.push_outbox set sent_at = now() where id = any (coalesce(p_ids, '{}')) and sent_at is null;
  get diagnostics got = row_count;
  return got;
end $$;

create or replace function private.prune_push() returns int language plpgsql security definer set search_path = '' as $$
declare got int;
begin
  delete from public.push_outbox o
   where o.sent_at < now() - interval '7 days'
      or (o.sent_at is null and (o.created_at < now() - interval '1 day' or (o.attempts >= 3 and o.claimed_at < now() - interval '5 minutes')));
  get diagnostics got = row_count;
  return got;
end $$;

create or replace function private.push_endpoint() returns table (url text, token text) language plpgsql stable security definer set search_path = '' as $$
begin
  if to_regclass('vault.decrypted_secrets') is null then return; end if;
  return query execute
    'select (select s.decrypted_secret from vault.decrypted_secrets s where s.name = ''ledger_push_url''),
            (select s.decrypted_secret from vault.decrypted_secrets s where s.name = ''ledger_service_key'')';
end $$;

create or replace function private.run_push_job() returns text language plpgsql security definer set search_path = '' as $$
declare e record;
begin
  perform private.prune_push();
  if not exists (select 1 from public.push_outbox o
                  where o.sent_at is null and o.attempts < 3 and (o.claimed_at is null or o.claimed_at < now() - interval '5 minutes')) then
    return 'idle';
  end if;
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then return 'no_http'; end if;
  select * into e from private.push_endpoint();
  if e.url is null or e.token is null then return 'not_configured'; end if;
  execute 'select net.http_post(url := $1, body := ''{}''::jsonb, headers := $2)'
    using e.url, jsonb_build_object('Authorization', 'Bearer ' || e.token, 'Content-Type', 'application/json');
  return 'called';
exception when others then
  raise warning 'push job failed: %', sqlerrm;
  return 'failed';
end $$;

create or replace function private.job_runs_push() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.run_push_job();
  return new;
end $$;
create trigger job_runs_push after update of last_run on public.job_runs
  for each row when (new.name = 'push' and new.last_run is distinct from old.last_run) execute function private.job_runs_push();
insert into public.job_runs (name, every) values ('push', interval '1 minute') on conflict (name) do nothing;

revoke all on function private.is_linked(uuid), private.require_linked(uuid), private.level_pace(uuid), private.cash_ceiling(uuid, text),
  private.bound_offer_cash(), private.paid_boxes_barred(uuid), private.box_gold(text), private.prune_push(), private.push_endpoint(),
  private.run_push_job(), private.job_runs_push() from public, anon, authenticated;
revoke all on function public.record_ad_view(text, uuid, text, text), public.admin_set_ad_verification(boolean),
  public.claim_push_batch(int), public.finish_push(bigint[]) from public, anon, authenticated;
grant execute on function public.record_ad_view(text, uuid, text, text), public.claim_push_batch(int), public.finish_push(bigint[]) to service_role;
grant execute on function public.admin_set_ad_verification(boolean) to authenticated;
