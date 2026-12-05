create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);
do $run0086$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0086') then
    execute $mig0086$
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

$mig0086$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0086', 'online_trust');
    raise notice 'applied 0086';
  else
    raise notice 'already applied 0086';
  end if;
end $run0086$;

do $run0087$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0087') then
    execute $mig0087$
create or replace function private.store_extra(k text) returns int language sql immutable as $$
  select ('{"shelfSize": 6, "adsPerDay": 10, "adGold": 1, "supporterAdGold": 1, "adCooldown": 300, "supporterAdCooldown": 180,
            "supporterAds": 50, "betaGold": 500, "adminFloor": 1000000, "codeTriesPerHour": 10,
            "missionGold": 4, "missionGoldPerDay": 12, "missionGoldPerWeek": 40}'::jsonb ->> k)::int;
$$;

$mig0087$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0087', 'supporter_ads');
    raise notice 'applied 0087';
  else
    raise notice 'already applied 0087';
  end if;
end $run0087$;

do $run0088$
begin
  if not exists (select 1 from supabase_migrations.schema_migrations where version = '0088') then
    execute $mig0088$
-- store catalog begin (generated by supabase/tools/store_catalog.py; do not edit by hand)
truncate private.store_box_kinds, private.store_box_rows, private.store_box_bundles, private.store_items, private.store_collections,
  private.store_cosmetics, private.store_seasons, private.store_pass_rewards, private.store_level_rewards, private.store_level_cards, private.store_retired,
  private.store_gold_products, private.store_money_packs, private.store_services, private.store_rarity_prices,
  private.store_event_sets, private.store_event_boxes, private.store_event_items;
insert into private.store_box_kinds (kind, price, card_pack) values
  ('free', 0, false),
  ('cabinet', 25, false),
  ('grand', 75, false),
  ('elite', 200, false),
  ('cardBasic', 15, true),
  ('cardPremium', 50, true),
  ('cardElite', 150, true),
  ('eventBasic', 40, false),
  ('eventPremium', 110, false),
  ('eventElite', 260, false);

insert into private.store_box_rows (kind, pos, rarity, prize, amount, weight) values
  ('free', 1, 'common', 'gold', 1, 3000),
  ('free', 2, 'common', 'money', 1000, 50),
  ('free', 3, 'common', 'artifact', 0, 3450),
  ('free', 4, 'common', 'cosmetic', 0, 1500),
  ('free', 5, 'rare', 'gold', 2, 500),
  ('free', 6, 'rare', 'money', 5000, 30),
  ('free', 7, 'rare', 'artifact', 0, 800),
  ('free', 8, 'rare', 'cosmetic', 0, 370),
  ('free', 9, 'epic', 'artifact', 0, 150),
  ('free', 10, 'epic', 'cosmetic', 0, 100),
  ('free', 11, 'legendary', 'artifact', 0, 30),
  ('free', 12, 'legendary', 'cosmetic', 0, 20),
  ('cabinet', 1, 'common', 'gold', 5, 1400),
  ('cabinet', 2, 'common', 'artifact', 0, 2800),
  ('cabinet', 3, 'common', 'cosmetic', 0, 2800),
  ('cabinet', 4, 'rare', 'money', 1000, 200),
  ('cabinet', 5, 'rare', 'gold', 8, 400),
  ('cabinet', 6, 'rare', 'artifact', 0, 900),
  ('cabinet', 7, 'rare', 'cosmetic', 0, 800),
  ('cabinet', 8, 'epic', 'artifact', 0, 200),
  ('cabinet', 9, 'epic', 'cosmetic', 0, 350),
  ('cabinet', 10, 'legendary', 'artifact', 0, 20),
  ('cabinet', 11, 'legendary', 'cosmetic', 0, 130),
  ('grand', 1, 'common', 'gold', 6, 500),
  ('grand', 2, 'common', 'artifact', 0, 2500),
  ('grand', 3, 'common', 'cosmetic', 0, 1500),
  ('grand', 4, 'rare', 'money', 2000, 200),
  ('grand', 5, 'rare', 'gold', 12, 400),
  ('grand', 6, 'rare', 'artifact', 0, 1900),
  ('grand', 7, 'rare', 'cosmetic', 0, 1300),
  ('grand', 8, 'epic', 'artifact', 0, 700),
  ('grand', 9, 'epic', 'cosmetic', 0, 600),
  ('grand', 10, 'legendary', 'artifact', 0, 100),
  ('grand', 11, 'legendary', 'cosmetic', 0, 300),
  ('elite', 1, 'common', 'gold', 10, 300),
  ('elite', 2, 'common', 'cosmetic', 0, 700),
  ('elite', 3, 'rare', 'money', 5000, 200),
  ('elite', 4, 'rare', 'gold', 20, 400),
  ('elite', 5, 'rare', 'artifact', 0, 1400),
  ('elite', 6, 'rare', 'cosmetic', 0, 2000),
  ('elite', 7, 'epic', 'artifact', 0, 1200),
  ('elite', 8, 'epic', 'cosmetic', 0, 2300),
  ('elite', 9, 'legendary', 'artifact', 0, 300),
  ('elite', 10, 'legendary', 'cosmetic', 0, 1200),
  ('cardBasic', 1, 'common', 'profileCard', 0, 3650),
  ('cardBasic', 2, 'common', 'companyCard', 0, 3650),
  ('cardBasic', 3, 'rare', 'profileCard', 0, 1100),
  ('cardBasic', 4, 'rare', 'companyCard', 0, 1100),
  ('cardBasic', 5, 'epic', 'profileCard', 0, 200),
  ('cardBasic', 6, 'epic', 'companyCard', 0, 200),
  ('cardBasic', 7, 'legendary', 'profileCard', 0, 50),
  ('cardBasic', 8, 'legendary', 'companyCard', 0, 50),
  ('cardPremium', 1, 'common', 'profileCard', 0, 1800),
  ('cardPremium', 2, 'common', 'companyCard', 0, 1800),
  ('cardPremium', 3, 'rare', 'profileCard', 0, 1800),
  ('cardPremium', 4, 'rare', 'companyCard', 0, 1800),
  ('cardPremium', 5, 'epic', 'profileCard', 0, 1000),
  ('cardPremium', 6, 'epic', 'companyCard', 0, 1000),
  ('cardPremium', 7, 'legendary', 'profileCard', 0, 400),
  ('cardPremium', 8, 'legendary', 'companyCard', 0, 400),
  ('cardElite', 1, 'common', 'profileCard', 0, 500),
  ('cardElite', 2, 'common', 'companyCard', 0, 500),
  ('cardElite', 3, 'rare', 'profileCard', 0, 1700),
  ('cardElite', 4, 'rare', 'companyCard', 0, 1700),
  ('cardElite', 5, 'epic', 'profileCard', 0, 1600),
  ('cardElite', 6, 'epic', 'companyCard', 0, 1600),
  ('cardElite', 7, 'legendary', 'profileCard', 0, 1200),
  ('cardElite', 8, 'legendary', 'companyCard', 0, 1200),
  ('eventBasic', 1, 'common', 'gold', 5, 1400),
  ('eventBasic', 2, 'common', 'cosmetic', 0, 5600),
  ('eventBasic', 3, 'rare', 'money', 1000, 200),
  ('eventBasic', 4, 'rare', 'gold', 8, 400),
  ('eventBasic', 5, 'rare', 'cosmetic', 0, 1700),
  ('eventBasic', 6, 'epic', 'cosmetic', 0, 700),
  ('eventPremium', 1, 'common', 'gold', 6, 500),
  ('eventPremium', 2, 'common', 'cosmetic', 0, 4000),
  ('eventPremium', 3, 'rare', 'money', 2000, 200),
  ('eventPremium', 4, 'rare', 'gold', 12, 400),
  ('eventPremium', 5, 'rare', 'cosmetic', 0, 3200),
  ('eventPremium', 6, 'epic', 'cosmetic', 0, 1300),
  ('eventPremium', 7, 'legendary', 'cosmetic', 0, 400),
  ('eventElite', 1, 'common', 'gold', 10, 300),
  ('eventElite', 2, 'common', 'cosmetic', 0, 700),
  ('eventElite', 3, 'rare', 'money', 5000, 200),
  ('eventElite', 4, 'rare', 'gold', 20, 400),
  ('eventElite', 5, 'rare', 'cosmetic', 0, 3400),
  ('eventElite', 6, 'epic', 'cosmetic', 0, 3500),
  ('eventElite', 7, 'legendary', 'cosmetic', 0, 1500);

insert into private.store_box_bundles (id, kind, count, price) values
  ('cabinetx5', 'cabinet', 5, 110),
  ('cabinetx10', 'cabinet', 10, 200),
  ('grandx3', 'grand', 3, 200),
  ('elitex3', 'elite', 3, 540);

insert into private.store_rarity_prices (rarity, price) values
  ('common', 20),
  ('rare', 60),
  ('epic', 260),
  ('legendary', 600);

insert into private.store_items (id, kind, rarity, collection, theme, bound) values
  ('abacus', 'artifact', 'common', 'counting', 'classic', false),
  ('scales', 'artifact', 'rare', 'counting', 'classic', false),
  ('strongbox', 'artifact', 'epic', 'counting', 'classic', false),
  ('seal', 'artifact', 'legendary', 'counting', 'classic', false),
  ('rope', 'artifact', 'common', 'harbour', 'classic', false),
  ('lantern', 'artifact', 'rare', 'harbour', 'classic', false),
  ('chart', 'artifact', 'epic', 'harbour', 'classic', false),
  ('compass', 'artifact', 'legendary', 'harbour', 'classic', false),
  ('token', 'artifact', 'common', 'market', 'classic', false),
  ('banner', 'artifact', 'rare', 'market', 'classic', false),
  ('bell', 'artifact', 'epic', 'market', 'classic', false),
  ('weights', 'artifact', 'legendary', 'market', 'classic', false),
  ('stamp', 'artifact', 'common', 'archive', 'classic', false),
  ('map', 'artifact', 'rare', 'archive', 'classic', false),
  ('scroll', 'artifact', 'epic', 'archive', 'classic', false),
  ('charter', 'artifact', 'legendary', 'archive', 'classic', false),
  ('spring.egg', 'artifact', 'common', 'spring', 'spring', false),
  ('spring.blossom', 'artifact', 'rare', 'spring', 'spring', false),
  ('spring.hare', 'artifact', 'epic', 'spring', 'spring', false),
  ('spring.jewel', 'artifact', 'legendary', 'spring', 'spring', false),
  ('card.p.slate', 'profileCard', 'common', null, 'classic', false),
  ('card.p.olive', 'profileCard', 'common', null, 'classic', false),
  ('card.p.clay', 'profileCard', 'common', null, 'classic', false),
  ('card.p.ink', 'profileCard', 'common', null, 'classic', false),
  ('card.p.twilight', 'profileCard', 'rare', null, 'classic', false),
  ('card.p.harbour', 'profileCard', 'rare', null, 'classic', false),
  ('card.p.ember', 'profileCard', 'rare', null, 'founder', false),
  ('card.p.glass', 'profileCard', 'epic', null, 'classic', false),
  ('card.p.gilt', 'profileCard', 'epic', null, 'founder', false),
  ('card.p.aurora', 'profileCard', 'legendary', null, 'founder', false),
  ('card.p.flare', 'profileCard', 'legendary', null, 'classic', false),
  ('card.p.tide', 'profileCard', 'legendary', null, 'classic', false),
  ('card.c.navy', 'companyCard', 'common', null, 'classic', false),
  ('card.c.forest', 'companyCard', 'common', null, 'classic', false),
  ('card.c.burgundy', 'companyCard', 'common', null, 'founder', false),
  ('card.c.charcoal', 'companyCard', 'common', null, 'classic', false),
  ('card.c.brass', 'companyCard', 'rare', null, 'founder', false),
  ('card.c.teal', 'companyCard', 'rare', null, 'classic', false),
  ('card.c.copper', 'companyCard', 'rare', null, 'founder', false),
  ('card.c.silver', 'companyCard', 'epic', null, 'founder', false),
  ('card.c.violet', 'companyCard', 'epic', null, 'classic', false),
  ('card.c.standard', 'companyCard', 'legendary', null, 'classic', false),
  ('card.c.skyline', 'companyCard', 'legendary', null, 'classic', false),
  ('card.c.diamond', 'companyCard', 'legendary', null, 'classic', false),
  ('card.p.meadow', 'profileCard', 'common', null, 'spring', false),
  ('card.p.blossom', 'profileCard', 'rare', null, 'spring', false),
  ('card.p.pastel', 'profileCard', 'epic', null, 'spring', false),
  ('card.p.dawn', 'profileCard', 'legendary', null, 'spring', false),
  ('card.c.hare', 'companyCard', 'common', null, 'spring', false),
  ('card.c.regatta', 'companyCard', 'rare', null, 'spring', false),
  ('card.c.roadster', 'companyCard', 'epic', null, 'spring', false),
  ('card.c.yacht', 'companyCard', 'legendary', null, 'spring', false);

insert into private.store_level_cards (level, card_id) values
  (2, 'card.p.slate'),
  (4, 'card.c.navy'),
  (6, 'card.p.olive'),
  (9, 'card.c.forest'),
  (12, 'card.p.harbour'),
  (16, 'card.c.teal');

insert into private.store_collections (id, reward_id, theme) values
  ('counting', 'gold.coll.counting.backdrop', 'classic'),
  ('harbour', 'gold.coll.harbour', 'classic'),
  ('market', 'gold.coll.market', 'classic'),
  ('archive', 'gold.coll.archive', 'classic'),
  ('spring', 'gold.coll.spring', 'spring');

insert into private.store_cosmetics (id, kind, rarity, source, price, theme, bound, backdrop_use) values
  ('outfit.shirt', 'outfit', 'common', 'free', null, 'classic', false, null),
  ('outfit.polo', 'outfit', 'common', 'free', null, 'classic', false, null),
  ('outfit.hoodie', 'outfit', 'common', 'mission', null, 'classic', true, null),
  ('outfit.blazer', 'outfit', 'common', 'mission', null, 'classic', true, null),
  ('outfit.intern', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.clerk', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.sales', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.suit', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.courier', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.manager', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.whites', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.turtleneck', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.trench', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.vest', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.pinstripe', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.tux', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.camel', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.threepiece', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.bomber', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.velvet', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.mandarin', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.cashmere', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.opera', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.brocade', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.whitetux', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.goldthread', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.tailcoat', 'outfit', 'legendary', 'level', null, 'classic', true, null),
  ('outfit.rank.shopkeeper', 'outfit', 'common', 'rank', null, 'classic', true, null),
  ('outfit.rank.trader', 'outfit', 'common', 'rank', null, 'classic', true, null),
  ('outfit.rank.merchant', 'outfit', 'rare', 'rank', null, 'classic', true, null),
  ('outfit.rank.entrepreneur', 'outfit', 'rare', 'rank', null, 'classic', true, null),
  ('outfit.rank.executive', 'outfit', 'rare', 'rank', null, 'classic', true, null),
  ('outfit.rank.magnate', 'outfit', 'epic', 'rank', null, 'classic', true, null),
  ('outfit.rank.mogul', 'outfit', 'epic', 'rank', null, 'classic', true, null),
  ('outfit.rank.tycoon', 'outfit', 'legendary', 'rank', null, 'classic', true, null),
  ('outfit.goal.regulars', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.goal.coinvest', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.goal.laurelcoat', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.goal.trophyblazer', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.goal.bannercardigan', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.goal.diamondjacket', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.goal.crowncollar', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.goal.skylinesuit', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.goal.bellsleeve', 'outfit', 'common', 'level', null, 'classic', true, null),
  ('outfit.goal.sealedlapel', 'outfit', 'rare', 'level', null, 'classic', true, null),
  ('outfit.goal.crestblazer', 'outfit', 'epic', 'level', null, 'classic', true, null),
  ('outfit.charcoal', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.greyflannel', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.linensuit', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.navypin', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.camelcoat', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.redpower', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.boardroom', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.chalkstripe', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.denim', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.bomberjk', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.cableknit', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.trackjk', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.flannel', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.leather', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.smoking', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.kimono', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.evening', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.minkcoat', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.lame', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.diamondtux', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.captain', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.aviator', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.baker', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.safari', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.labcoat', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.pirate', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.racing', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.astronaut', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.parka', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.tweed', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.sunlinen', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.rainmac', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.skijacket', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.holiday', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('face.100', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.101', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.102', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.103', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.104', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.105', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.106', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.107', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.108', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.109', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.110', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.111', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.112', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.113', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.114', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.115', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.116', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.117', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.118', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.119', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.120', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.121', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.122', 'face', 'common', 'free', null, 'classic', false, null),
  ('face.123', 'face', 'common', 'free', null, 'classic', false, null),
  ('hair.short', 'hair', 'common', 'free', null, 'classic', false, null),
  ('hair.side', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.buzz', 'hair', 'common', 'free', null, 'classic', false, null),
  ('hair.long', 'hair', 'common', 'free', null, 'classic', false, null),
  ('hair.bun', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.curly', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.tail', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.bald', 'hair', 'common', 'mission', null, 'classic', true, null),
  ('hair.pompadour', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.bob', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.braids', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.waves', 'hair', 'common', 'store', 20, 'classic', true, null),
  ('hair.afro', 'hair', 'rare', 'store', 60, 'classic', true, null),
  ('hair.undercut', 'hair', 'rare', 'store', 60, 'classic', true, null),
  ('hair.topknot', 'hair', 'rare', 'store', 60, 'classic', true, null),
  ('hair.pixie', 'hair', 'epic', 'store', 260, 'classic', true, null),
  ('hair.slicked', 'hair', 'epic', 'store', 260, 'classic', true, null),
  ('hair.mohawk', 'hair', 'legendary', 'box', null, 'classic', false, null),
  ('skin.fair', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.light', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.olive', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.tan', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.brown', 'skin', 'common', 'free', null, 'classic', false, null),
  ('skin.deep', 'skin', 'common', 'free', null, 'classic', false, null),
  ('gold.backdrop.fog', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.slate', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.sandstone', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.pine', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.harbourdusk', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.brickloft', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.paperwhite', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.cafeterrace', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.greenhouse', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.plum', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.citynight', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.library', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.desert', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.rainwindow', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.snowpeaks', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.marketsquare', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.lighthouse', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.orchardrow', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.aurora', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.marbleatrium', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.skyline', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.rooftopdusk', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.vaultdoor', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.cherrygarden', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.goldhall', 'backdrop', 'legendary', 'box', null, 'classic', false, 'company'),
  ('gold.backdrop.nebula', 'backdrop', 'legendary', 'box', null, 'classic', false, 'profile'),
  ('gold.backdrop.opera', 'backdrop', 'legendary', 'box', null, 'classic', false, 'company'),
  ('gold.backdrop.crystalcave', 'backdrop', 'legendary', 'box', null, 'classic', false, 'profile'),
  ('gold.coll.harbour', 'backdrop', 'epic', 'collection', null, 'harbour', false, 'profile'),
  ('gold.coll.spring', 'backdrop', 'epic', 'collection', null, 'spring', false, 'profile'),
  ('gold.coll.counting.backdrop', 'backdrop', 'epic', 'collection', null, 'classic', false, 'company'),
  ('gold.flair.laurel', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.spark', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.pennant', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.ember', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.crown', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.laurelgold', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.comet', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.ink', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.signet', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.coinrain', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.sun', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.diamond', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.phoenix', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.dragon', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.aurora', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.galaxy', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.vault', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.hallofame', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.plus', 'richListFlair', 'rare', 'plan', null, 'classic', true, null),
  ('gold.flair.founder', 'richListFlair', 'legendary', 'plan', null, 'classic', true, null),
  ('gold.coll.archive', 'richListFlair', 'epic', 'collection', null, 'archive', false, null),
  ('gold.trade.pewter', 'tradePlate', 'common', 'store', 20, 'classic', true, null),
  ('gold.trade.rose', 'tradePlate', 'epic', 'store', 260, 'classic', true, null),
  ('gold.coll.market', 'tradePlate', 'epic', 'collection', null, 'market', false, null),
  ('gold.slot.1', 'saveSlot', 'common', 'store', 75, 'classic', true, null),
  ('gold.slot.2', 'saveSlot', 'common', 'store', 120, 'classic', true, null),
  ('gold.slot.3', 'saveSlot', 'common', 'store', 175, 'classic', true, null),
  ('outfit.oxford', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.chinos', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.fleecevest', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.windbreaker', 'outfit', 'common', 'store', 20, 'classic', true, null),
  ('outfit.herringbone', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.pilotjk', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.cord', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.peacoat', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.fieldcoat', 'outfit', 'rare', 'store', 60, 'classic', true, null),
  ('outfit.silkwrap', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.dinnerrose', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.cavalry', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.houndstooth', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.emeraldvelvet', 'outfit', 'epic', 'store', 260, 'classic', true, null),
  ('outfit.neonsuit', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.gildedmail', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.holotrench', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.smokecape', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('outfit.sunburst', 'outfit', 'legendary', 'box', null, 'classic', false, null),
  ('gold.backdrop.bookshelf', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.terrace', 'backdrop', 'common', 'store', 20, 'classic', true, 'profile'),
  ('gold.backdrop.concrete', 'backdrop', 'common', 'store', 20, 'classic', true, 'company'),
  ('gold.backdrop.yachtdeck', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.tradingfloor', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.vineyardhills', 'backdrop', 'rare', 'store', 60, 'classic', true, 'profile'),
  ('gold.backdrop.rooftopgarden', 'backdrop', 'rare', 'store', 60, 'classic', true, 'company'),
  ('gold.backdrop.operafoyer', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.glasslobby', 'backdrop', 'epic', 'store', 260, 'classic', true, 'company'),
  ('gold.backdrop.marinasunset', 'backdrop', 'epic', 'store', 260, 'classic', true, 'profile'),
  ('gold.backdrop.neonstreet', 'backdrop', 'legendary', 'box', null, 'classic', false, 'company'),
  ('gold.backdrop.observatory', 'backdrop', 'legendary', 'box', null, 'classic', false, 'profile'),
  ('gold.flair.quill', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.bull', 'richListFlair', 'rare', 'store', 60, 'classic', true, null),
  ('gold.flair.ticker', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.monocle', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.lightning', 'richListFlair', 'epic', 'store', 260, 'classic', true, null),
  ('gold.flair.neonhalo', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('gold.flair.smokering', 'richListFlair', 'legendary', 'box', null, 'classic', false, null),
  ('card.gold', 'bankCard', 'common', 'free', null, 'classic', false, null),
  ('card.charcoal', 'bankCard', 'common', 'level', null, 'classic', true, null),
  ('card.navy', 'bankCard', 'common', 'level', null, 'classic', true, null),
  ('card.forest', 'bankCard', 'common', 'store', 15, 'classic', true, null),
  ('card.burgundy', 'bankCard', 'common', 'store', 15, 'classic', true, null),
  ('card.silver', 'bankCard', 'rare', 'level', null, 'classic', true, null),
  ('card.copper', 'bankCard', 'rare', 'store', 35, 'classic', true, null),
  ('card.teal', 'bankCard', 'rare', 'box', null, 'classic', false, null),
  ('card.glass', 'bankCard', 'legendary', 'box', null, 'classic', false, null),
  ('screen.default', 'screenBackground', 'common', 'free', null, 'classic', false, null),
  ('screen.fog', 'screenBackground', 'common', 'store', 15, 'classic', true, null),
  ('screen.brickloft', 'screenBackground', 'common', 'level', null, 'classic', true, null),
  ('screen.citynight', 'screenBackground', 'rare', 'store', 35, 'classic', true, null),
  ('screen.library', 'screenBackground', 'rare', 'box', null, 'classic', false, null),
  ('screen.tradingfloor', 'screenBackground', 'epic', 'level', null, 'classic', true, null),
  ('face.0', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.1', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.2', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.3', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.4', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.5', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.6', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.7', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.8', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.9', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.10', 'face', 'common', 'retired', null, 'classic', true, null),
  ('face.11', 'face', 'rare', 'retired', null, 'classic', true, null),
  ('face.12', 'face', 'rare', 'retired', null, 'classic', true, null),
  ('face.13', 'face', 'rare', 'retired', null, 'classic', true, null),
  ('face.14', 'face', 'epic', 'retired', null, 'classic', true, null),
  ('face.15', 'face', 'epic', 'retired', null, 'classic', true, null),
  ('skin.porcelain', 'skin', 'common', 'retired', null, 'classic', true, null),
  ('skin.sand', 'skin', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.pewter', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.ribbon', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.chalk', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.woodsign', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.tape', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('gold.plate.copper', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.brassplaque', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.enamel', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.slate', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('gold.plate.neonbar', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.marbleslab', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.carbon', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.onyx', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.plate.leaf', 'namePlate', 'legendary', 'retired', null, 'classic', true, null),
  ('gold.plate.mosaic', 'namePlate', 'legendary', 'retired', null, 'classic', true, null),
  ('gold.coll.counting', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('plate.ledger', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.brass', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.walnut', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.marble', 'namePlate', 'common', 'retired', null, 'classic', true, null),
  ('plate.egg', 'namePlate', 'rare', 'retired', null, 'classic', true, null),
  ('plate.marble.s2', 'namePlate', 'epic', 'retired', null, 'classic', true, null),
  ('gold.theme.sage', 'theme', 'common', 'retired', null, 'classic', true, null),
  ('gold.theme.amber', 'theme', 'rare', 'retired', null, 'classic', true, null),
  ('gold.theme.indigo', 'theme', 'epic', 'retired', null, 'classic', true, null),
  ('gold.theme.crimson', 'theme', 'legendary', 'retired', null, 'classic', true, null),
  ('badge.s1.first', 'badge', 'common', 'retired', null, 'classic', true, null),
  ('badge.s1.cash', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('theme.dusk', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('badge.s1.complete', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('theme.moss', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('badge.s1.plus', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('theme.rose', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('theme.ocean', 'theme', 'common', 'retired', null, 'founder', true, null),
  ('badge.s1.crown', 'badge', 'common', 'retired', null, 'founder', true, null),
  ('badge.s2.sprout', 'badge', 'common', 'retired', null, 'spring', true, null),
  ('badge.s2.complete', 'badge', 'epic', 'retired', null, 'spring', true, null),
  ('theme.mint', 'theme', 'rare', 'retired', null, 'spring', true, null),
  ('badge.s2.plus', 'badge', 'rare', 'retired', null, 'spring', true, null),
  ('theme.lilac', 'theme', 'rare', 'retired', null, 'spring', true, null),
  ('badge.s2.crown', 'badge', 'legendary', 'retired', null, 'spring', true, null),
  ('backdrop.dawn', 'backdrop', 'common', 'retired', null, 'classic', true, 'profile'),
  ('backdrop.sand', 'backdrop', 'common', 'retired', null, 'classic', true, 'profile'),
  ('backdrop.harbour', 'backdrop', 'common', 'retired', null, 'classic', true, 'profile'),
  ('outfit.ev.neon.pixelbomber', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.arcadehall', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.neon.highscoresuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.chromesunsetjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.neon.cassettestar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.retrowavegrid', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.neon.lasergrid', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.neon.prismspark', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.lasertux', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.racingleathers', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.tunergarage', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.neon.exhaustflare', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.glowstickvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.neon.basswave', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.neon.djheadlinercoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.hololobby', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.neon.datastreamshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.neon.hologramskyline', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.harvest.applepickerssmock', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.orcharddusk', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.harvest.harvestkingcoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.ciderhousewaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.harvest.goldencider', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.cidercellar', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.harvest.pumpkinpatch', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.harvest.lanterngourd', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.pumpkinvelvetsuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.millersjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.goldenfields', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.harvest.sheafcrest', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.mapleflannel', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.harvest.fallingleaf', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.harvest.maplegroverobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.farmersmarket', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.harvest.stallholdersapron', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.harvest.harvestmoonsquare', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.heist.getawayjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.tunnelescape', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.heist.mastermindcoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.safecrackersvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.heist.dialtumbler', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.velvetvault', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.heist.diamondshowroom', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.heist.cutdiamond', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.diamondheisttux', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.plannersturtleneck', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.blueprintroom', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.heist.masterkey', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.nightshiftguardcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.heist.lasertripwire', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.heist.vaultkingssuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.casinofloor', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.heist.dealerswaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.heist.highrollerlounge', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('screen.velvetvault', 'screenBackground', 'epic', 'event', null, 'heist', false, null),
  ('outfit.ev.winter.snowflakeknit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.snowglobevillage', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.winter.frostcrowncape', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.icebluetailcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.winter.icecrystal', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.icepalacehall', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.winter.gingerbreadstreet', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.winter.candycane', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.gingerbreadchefscoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.sleighdriverscoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.northernpines', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.winter.silverbells', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.frostedvelvet', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.winter.snowqueenstar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.winter.wintermonarchrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.firesidelodge', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.winter.cosycardigan', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.winter.galaballroom', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.newyear.sparklersuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.harbourfireworks', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.newyear.grandfinalecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.champagnejacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.newyear.bubbles', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.champagnetower', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.newyear.clocktower', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.newyear.countdowndial', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.midnighttux', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.confettiblazer', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.partystreet', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.newyear.confettistorm', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.ballroomwaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.newyear.partypopper', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.newyear.yearoneregalia', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.rooftopcountdown', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.newyear.freshstartshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.newyear.goldennewdawn', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.alpine.retroskisuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.powderslope', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.alpine.championsskijacket', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.chaletknit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.alpine.edelweiss', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.chaletterrace', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.alpine.summitridge', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.alpine.summitflag', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.mountaineersparka', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.cablecarjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.cablecarvalley', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.alpine.gondolastar', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.sparobe', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.alpine.steamswirl', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.alpine.alpinespacoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.glaciercave', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.alpine.mountainguideshell', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.alpine.aurorapeaks', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('card.alpine', 'bankCard', 'epic', 'event', null, 'alpine', false, null),
  ('screen.aurorapeaks', 'screenBackground', 'epic', 'event', null, 'alpine', false, null),
  ('outfit.ev.lunar.lanternsilkjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.lanternstreet', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.lunar.dragondancerobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.jadebuttontunic', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.lunar.jadedisc', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.jadegarden', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.lunar.luckyredcourtyard', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.lunar.luckyenvelope', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.fortunebrocade', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.scalepatterncoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.pearlofthedragon', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.lunar.goldendragonsuit', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.teamastersrobe', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.lunar.teasteam', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.lunar.teahousenight', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.templegate', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.lunar.fortunesilkshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.lunar.dragonfestivalsky', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.hearts.roseredblazer', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.rosegardenarch', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.hearts.roseprincecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.letterwriterscardigan', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.hearts.sealedletter', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.writingdesk', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.hearts.chocolateshop', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.hearts.truffle', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.chocolatierscoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.cupidwingjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.cupidsarrow', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.hearts.cloudnine', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.candlelightvelvet', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.hearts.candleflame', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.hearts.sweetheartgalasuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.parisbalcony', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.hearts.locketwaistcoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.hearts.starlitbridge', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.space.flightjumpsuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.launchpad', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.space.commandersspacesuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.space.orbitbomber', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.space.ringedplanet', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.earthrise', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.space.moonbase', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.space.moonrock', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.space.lunarwalkersuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.space.roverengineerscoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.redplanetdunes', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.space.satellite', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.space.nebulasilkshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.space.shootingstar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.space.galaxycaptaincoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.missioncontrol', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.space.flightdirectorvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.space.deepspacewindow', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.carnival.masqueradejacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.maskedballroom', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.carnival.grandmasqueradecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.paradeshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.carnival.paradedrum', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.paradeavenue', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.carnival.featherplaza', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.carnival.peacockplume', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.plumedshowmansuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.sambasequinjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.beachparade', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.carnival.maracas', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.ringmastercoat', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.carnival.bigtopstar', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.carnival.carnivalkingrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.canalcarnival', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.carnival.harlequinvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.carnival.goldenmaskhall', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.jungle.explorersshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.rivercamp', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('outfit.ev.jungle.expeditionleadercoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.templescoutjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.jungle.carvedglyph', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.losttemple', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('backdrop.ev.jungle.parrotcanopy', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('flair.ev.jungle.macawfeather', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.tropicalprintsuit', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.vinegreenutilityvest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.ropebridge', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.jungle.firefly', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.idolhunterjacket', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.jungle.goldenidol', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.jungle.jadejaguarrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.hiddenwaterfall', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.jungle.rainforestlinen', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.jungle.emeraldvalley', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.garden.tulipblazer', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.tuliprows', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.garden.gardenprincecoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.topiarygardenervest', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.garden.topiaryswan', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.mazegarden', 'backdrop', 'legendary', 'event', null, 'classic', false, 'profile'),
  ('backdrop.ev.garden.palmhouse', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.garden.orchid', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.botanistscoat', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.fountainbluesuit', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.fountaincourt', 'backdrop', 'epic', 'event', null, 'classic', false, 'company'),
  ('flair.ev.garden.waterlily', 'richListFlair', 'legendary', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.orangerylinen', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('flair.ev.garden.orangeblossom', 'richListFlair', 'epic', 'event', null, 'classic', false, null),
  ('outfit.ev.garden.royalgardenersrobe', 'outfit', 'legendary', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.palacerosegarden', 'backdrop', 'epic', 'event', null, 'classic', false, 'profile'),
  ('outfit.ev.garden.gardenpartyshirt', 'outfit', 'epic', 'event', null, 'classic', false, null),
  ('backdrop.ev.garden.goldengategardens', 'backdrop', 'legendary', 'event', null, 'classic', false, 'company'),
  ('av.briefcase', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.coffee', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.leaf', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.bolt', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.star', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.sun', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.moon', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.drop', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.hare', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.bird', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.flame', 'avatar', 'rare', 'avatar', null, 'classic', true, null),
  ('av.sparkle', 'avatar', 'rare', 'avatar', null, 'classic', true, null),
  ('av.infinity', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.plus.ink', 'avatar', 'common', 'avatar', null, 'classic', true, null),
  ('av.pro.gilded', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.founder.quill', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.founder.vault', 'avatar', 'epic', 'avatar', null, 'classic', true, null),
  ('av.founder.seal', 'avatar', 'legendary', 'avatar', null, 'classic', true, null),
  ('av.key', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.paw', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.tortoise', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.summit', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.sailboat', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.workshop', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.jet', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.toast', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.diamond', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.goldstar', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('av.sleight', 'avatar', 'common', 'retired', null, 'classic', true, null),
  ('outfit.s1.pennant', 'outfit', 'common', 'season', null, 'classic', true, null),
  ('backdrop.ledger', 'backdrop', 'common', 'season', null, 'founder', false, 'profile'),
  ('outfit.s1.cash', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('outfit.s1.brass', 'outfit', 'common', 'season', null, 'founder', true, null),
  ('outfit.s1.dusk', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('outfit.s1.finisher', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('outfit.s1.moss', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('outfit.s1.walnut', 'outfit', 'common', 'season', null, 'founder', true, null),
  ('advisor.patience', 'advisorLine', 'common', 'season', null, 'founder', false, null),
  ('outfit.s1.plus', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('trade.engraved', 'tradePlate', 'common', 'season', null, 'founder', false, null),
  ('outfit.s1.rose', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('flair.crest', 'richListFlair', 'common', 'season', null, 'founder', false, null),
  ('advisor.horizon', 'advisorLine', 'common', 'season', null, 'founder', false, null),
  ('slot.extra', 'saveSlot', 'common', 'season', null, 'founder', false, null),
  ('backdrop.marble', 'backdrop', 'common', 'season', null, 'founder', false, 'profile'),
  ('outfit.s1.ocean', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('trade.gilded', 'tradePlate', 'common', 'season', null, 'founder', false, null),
  ('outfit.s1.crown', 'outfit', 'legendary', 'season', null, 'founder', true, null),
  ('outfit.s1.ledgergreen', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('backdrop.s1.countinghouse', 'backdrop', 'rare', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.foundry', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('flair.s1.brassseal', 'richListFlair', 'rare', 'season', null, 'founder', false, null),
  ('outfit.s1.midnight', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('backdrop.s1.ledgervault', 'backdrop', 'rare', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.brassbtn', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('flair.s1.founderstar', 'richListFlair', 'epic', 'season', null, 'founder', false, null),
  ('outfit.s1.inkgold', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('backdrop.s1.foundershall', 'backdrop', 'epic', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.chairman', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('flair.s1.inkcrest', 'richListFlair', 'legendary', 'season', null, 'founder', false, null),
  ('outfit.s1.regalia', 'outfit', 'legendary', 'season', null, 'founder', true, null),
  ('outfit.s1.clerkvest', 'outfit', 'common', 'season', null, 'founder', true, null),
  ('outfit.s1.dayone', 'outfit', 'rare', 'season', null, 'founder', true, null),
  ('backdrop.s1.quietoffice', 'backdrop', 'common', 'season', null, 'founder', false, 'company'),
  ('outfit.s1.laurelcoat', 'outfit', 'epic', 'season', null, 'founder', true, null),
  ('card.gilt', 'bankCard', 'epic', 'season', null, 'founder', true, null),
  ('screen.dawn', 'screenBackground', 'common', 'season', null, 'founder', true, null),
  ('screen.sand', 'screenBackground', 'common', 'season', null, 'founder', true, null),
  ('screen.harbour', 'screenBackground', 'rare', 'season', null, 'founder', true, null),
  ('outfit.s2.sprout', 'outfit', 'common', 'season', null, 'spring', false, null),
  ('advisor.s2.spring', 'advisorLine', 'common', 'season', null, 'spring', false, null),
  ('backdrop.orchard', 'backdrop', 'rare', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.fairday', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s2.mint', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('outfit.s2.egg', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('advisor.s2.market', 'advisorLine', 'common', 'season', null, 'spring', false, null),
  ('backdrop.pastel', 'backdrop', 'rare', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.plus', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('trade.market', 'tradePlate', 'rare', 'season', null, 'spring', false, null),
  ('outfit.s2.lilac', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('flair.egg', 'richListFlair', 'epic', 'season', null, 'spring', false, null),
  ('advisor.s2.patience', 'advisorLine', 'common', 'season', null, 'spring', false, null),
  ('backdrop.dawn.s2', 'backdrop', 'epic', 'season', null, 'spring', false, 'profile'),
  ('backdrop.marble.s2', 'backdrop', 'epic', 'season', null, 'spring', false, 'company'),
  ('trade.gilded.s2', 'tradePlate', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s2.crown', 'outfit', 'legendary', 'season', null, 'spring', false, null),
  ('outfit.s2.daffodil', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('backdrop.s2.tulipfield', 'backdrop', 'rare', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.tulip', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('flair.s2.daisychain', 'richListFlair', 'rare', 'season', null, 'spring', false, null),
  ('outfit.s2.blossombrocade', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('backdrop.s2.greenhouse', 'backdrop', 'rare', 'season', null, 'spring', false, 'company'),
  ('outfit.s2.harestitch', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('flair.s2.petals', 'richListFlair', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s2.marketlinen', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('backdrop.s2.blossomlane', 'backdrop', 'epic', 'season', null, 'spring', false, 'company'),
  ('outfit.s2.orchardgala', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('flair.s2.goldegg', 'richListFlair', 'legendary', 'season', null, 'spring', false, null),
  ('outfit.s2.mantle', 'outfit', 'legendary', 'season', null, 'spring', false, null),
  ('outfit.s2.greenhousesmock', 'outfit', 'common', 'season', null, 'spring', false, null),
  ('outfit.s2.meadowknit', 'outfit', 'rare', 'season', null, 'spring', false, null),
  ('backdrop.s2.meadow', 'backdrop', 'common', 'season', null, 'spring', false, 'profile'),
  ('outfit.s2.springfinish', 'outfit', 'epic', 'season', null, 'spring', false, null),
  ('card.aurora', 'bankCard', 'epic', 'season', null, 'spring', false, null),
  ('outfit.s3.deckpolo', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('backdrop.s3.promenade', 'backdrop', 'common', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.terraceshirt', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('backdrop.s3.marinamorning', 'backdrop', 'rare', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.finisher', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.azurelinen', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.sailorstripe', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('backdrop.s3.azurebay', 'backdrop', 'rare', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.coralblazer', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('flair.s3.seashell', 'richListFlair', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.harbourwind', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('outfit.s3.sunsetsilk', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.regatta', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.cabanabeach', 'backdrop', 'common', 'season', null, 'riviera', false, 'profile'),
  ('flair.s3.sunglint', 'richListFlair', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.marinaevening', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('flair.s3.anchor', 'richListFlair', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.yachtsunset', 'backdrop', 'epic', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.terracotta', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.casinoterrace', 'backdrop', 'rare', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.yachtclub', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.casinotux', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('flair.s3.champagne', 'richListFlair', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.crown', 'outfit', 'legendary', 'season', null, 'riviera', false, null),
  ('outfit.s3.seersucker', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.lemongrove', 'backdrop', 'rare', 'season', null, 'riviera', false, 'profile'),
  ('outfit.s3.cabana', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('flair.s3.goldwave', 'richListFlair', 'rare', 'season', null, 'riviera', false, null),
  ('outfit.s3.cannes', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('backdrop.s3.hillvilla', 'backdrop', 'rare', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.dunekaftan', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('flair.s3.beam', 'richListFlair', 'epic', 'season', null, 'riviera', false, null),
  ('outfit.s3.sapphire', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('backdrop.s3.hotelpool', 'backdrop', 'epic', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.whitetux', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('flair.s3.neonpalm', 'richListFlair', 'legendary', 'season', null, 'riviera', false, null),
  ('outfit.s3.sunsetrobe', 'outfit', 'legendary', 'season', null, 'riviera', false, null),
  ('outfit.s3.boattee', 'outfit', 'common', 'season', null, 'riviera', false, null),
  ('outfit.s3.resortshirt', 'outfit', 'rare', 'season', null, 'riviera', false, null),
  ('backdrop.s3.palmboulevard', 'backdrop', 'common', 'season', null, 'riviera', false, 'company'),
  ('outfit.s3.seasoncoat', 'outfit', 'epic', 'season', null, 'riviera', false, null),
  ('screen.yachtsunset', 'screenBackground', 'legendary', 'season', null, 'riviera', false, null);

insert into private.store_event_sets (pos, id, title, art) values
  (0, 'neon', 'Neon Nights', 'box.event.neon'),
  (1, 'harvest', 'Harvest Market', 'box.event.harvest'),
  (2, 'heist', 'Grand Heist', 'box.event.heist'),
  (3, 'winter', 'Winter Gala', 'box.event.winter'),
  (4, 'newyear', 'New Year Countdown', 'box.event.newyear'),
  (5, 'alpine', 'Alpine Lodge', 'box.event.alpine'),
  (6, 'lunar', 'Lunar Dragon', 'box.event.lunar'),
  (7, 'hearts', 'Hearts and Roses', 'box.event.hearts'),
  (8, 'space', 'Space Race', 'box.event.space'),
  (9, 'carnival', 'Carnival', 'box.event.carnival'),
  (10, 'jungle', 'Jungle Expedition', 'box.event.jungle'),
  (11, 'garden', 'Royal Garden', 'box.event.garden');

insert into private.store_event_boxes (id, set_id, tier, kind) values
  ('ev.neon.basic', 'neon', 'basic', 'eventBasic'),
  ('ev.neon.premium', 'neon', 'premium', 'eventPremium'),
  ('ev.neon.elite', 'neon', 'elite', 'eventElite'),
  ('ev.harvest.basic', 'harvest', 'basic', 'eventBasic'),
  ('ev.harvest.premium', 'harvest', 'premium', 'eventPremium'),
  ('ev.harvest.elite', 'harvest', 'elite', 'eventElite'),
  ('ev.heist.basic', 'heist', 'basic', 'eventBasic'),
  ('ev.heist.premium', 'heist', 'premium', 'eventPremium'),
  ('ev.heist.elite', 'heist', 'elite', 'eventElite'),
  ('ev.winter.basic', 'winter', 'basic', 'eventBasic'),
  ('ev.winter.premium', 'winter', 'premium', 'eventPremium'),
  ('ev.winter.elite', 'winter', 'elite', 'eventElite'),
  ('ev.newyear.basic', 'newyear', 'basic', 'eventBasic'),
  ('ev.newyear.premium', 'newyear', 'premium', 'eventPremium'),
  ('ev.newyear.elite', 'newyear', 'elite', 'eventElite'),
  ('ev.alpine.basic', 'alpine', 'basic', 'eventBasic'),
  ('ev.alpine.premium', 'alpine', 'premium', 'eventPremium'),
  ('ev.alpine.elite', 'alpine', 'elite', 'eventElite'),
  ('ev.lunar.basic', 'lunar', 'basic', 'eventBasic'),
  ('ev.lunar.premium', 'lunar', 'premium', 'eventPremium'),
  ('ev.lunar.elite', 'lunar', 'elite', 'eventElite'),
  ('ev.hearts.basic', 'hearts', 'basic', 'eventBasic'),
  ('ev.hearts.premium', 'hearts', 'premium', 'eventPremium'),
  ('ev.hearts.elite', 'hearts', 'elite', 'eventElite'),
  ('ev.space.basic', 'space', 'basic', 'eventBasic'),
  ('ev.space.premium', 'space', 'premium', 'eventPremium'),
  ('ev.space.elite', 'space', 'elite', 'eventElite'),
  ('ev.carnival.basic', 'carnival', 'basic', 'eventBasic'),
  ('ev.carnival.premium', 'carnival', 'premium', 'eventPremium'),
  ('ev.carnival.elite', 'carnival', 'elite', 'eventElite'),
  ('ev.jungle.basic', 'jungle', 'basic', 'eventBasic'),
  ('ev.jungle.premium', 'jungle', 'premium', 'eventPremium'),
  ('ev.jungle.elite', 'jungle', 'elite', 'eventElite'),
  ('ev.garden.basic', 'garden', 'basic', 'eventBasic'),
  ('ev.garden.premium', 'garden', 'premium', 'eventPremium'),
  ('ev.garden.elite', 'garden', 'elite', 'eventElite');

insert into private.store_event_items (box_id, item_id, rarity) values
  ('ev.neon.basic', 'outfit.ev.neon.pixelbomber', 'epic'),
  ('ev.neon.basic', 'outfit.ev.neon.chromesunsetjacket', 'epic'),
  ('ev.neon.basic', 'backdrop.ev.neon.lasergrid', 'epic'),
  ('ev.neon.basic', 'outfit.ev.neon.racingleathers', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.pixelbomber', 'epic'),
  ('ev.neon.premium', 'backdrop.ev.neon.arcadehall', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.chromesunsetjacket', 'epic'),
  ('ev.neon.premium', 'flair.ev.neon.cassettestar', 'epic'),
  ('ev.neon.premium', 'backdrop.ev.neon.lasergrid', 'epic'),
  ('ev.neon.premium', 'flair.ev.neon.prismspark', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.racingleathers', 'epic'),
  ('ev.neon.premium', 'backdrop.ev.neon.tunergarage', 'epic'),
  ('ev.neon.premium', 'outfit.ev.neon.highscoresuit', 'legendary'),
  ('ev.neon.premium', 'backdrop.ev.neon.retrowavegrid', 'legendary'),
  ('ev.neon.premium', 'outfit.ev.neon.lasertux', 'legendary'),
  ('ev.neon.elite', 'outfit.ev.neon.pixelbomber', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.arcadehall', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.chromesunsetjacket', 'epic'),
  ('ev.neon.elite', 'flair.ev.neon.cassettestar', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.lasergrid', 'epic'),
  ('ev.neon.elite', 'flair.ev.neon.prismspark', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.racingleathers', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.tunergarage', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.glowstickvest', 'epic'),
  ('ev.neon.elite', 'flair.ev.neon.basswave', 'epic'),
  ('ev.neon.elite', 'backdrop.ev.neon.hololobby', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.datastreamshirt', 'epic'),
  ('ev.neon.elite', 'outfit.ev.neon.highscoresuit', 'legendary'),
  ('ev.neon.elite', 'backdrop.ev.neon.retrowavegrid', 'legendary'),
  ('ev.neon.elite', 'outfit.ev.neon.lasertux', 'legendary'),
  ('ev.neon.elite', 'flair.ev.neon.exhaustflare', 'legendary'),
  ('ev.neon.elite', 'outfit.ev.neon.djheadlinercoat', 'legendary'),
  ('ev.neon.elite', 'backdrop.ev.neon.hologramskyline', 'legendary'),
  ('ev.harvest.basic', 'outfit.ev.harvest.applepickerssmock', 'epic'),
  ('ev.harvest.basic', 'outfit.ev.harvest.ciderhousewaistcoat', 'epic'),
  ('ev.harvest.basic', 'backdrop.ev.harvest.pumpkinpatch', 'epic'),
  ('ev.harvest.basic', 'outfit.ev.harvest.millersjacket', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.applepickerssmock', 'epic'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.orcharddusk', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.ciderhousewaistcoat', 'epic'),
  ('ev.harvest.premium', 'flair.ev.harvest.goldencider', 'epic'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.pumpkinpatch', 'epic'),
  ('ev.harvest.premium', 'flair.ev.harvest.lanterngourd', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.millersjacket', 'epic'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.goldenfields', 'epic'),
  ('ev.harvest.premium', 'outfit.ev.harvest.harvestkingcoat', 'legendary'),
  ('ev.harvest.premium', 'backdrop.ev.harvest.cidercellar', 'legendary'),
  ('ev.harvest.premium', 'outfit.ev.harvest.pumpkinvelvetsuit', 'legendary'),
  ('ev.harvest.elite', 'outfit.ev.harvest.applepickerssmock', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.orcharddusk', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.ciderhousewaistcoat', 'epic'),
  ('ev.harvest.elite', 'flair.ev.harvest.goldencider', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.pumpkinpatch', 'epic'),
  ('ev.harvest.elite', 'flair.ev.harvest.lanterngourd', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.millersjacket', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.goldenfields', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.mapleflannel', 'epic'),
  ('ev.harvest.elite', 'flair.ev.harvest.fallingleaf', 'epic'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.farmersmarket', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.stallholdersapron', 'epic'),
  ('ev.harvest.elite', 'outfit.ev.harvest.harvestkingcoat', 'legendary'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.cidercellar', 'legendary'),
  ('ev.harvest.elite', 'outfit.ev.harvest.pumpkinvelvetsuit', 'legendary'),
  ('ev.harvest.elite', 'flair.ev.harvest.sheafcrest', 'legendary'),
  ('ev.harvest.elite', 'outfit.ev.harvest.maplegroverobe', 'legendary'),
  ('ev.harvest.elite', 'backdrop.ev.harvest.harvestmoonsquare', 'legendary'),
  ('ev.heist.basic', 'outfit.ev.heist.getawayjacket', 'epic'),
  ('ev.heist.basic', 'outfit.ev.heist.safecrackersvest', 'epic'),
  ('ev.heist.basic', 'backdrop.ev.heist.diamondshowroom', 'epic'),
  ('ev.heist.basic', 'outfit.ev.heist.plannersturtleneck', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.getawayjacket', 'epic'),
  ('ev.heist.premium', 'backdrop.ev.heist.tunnelescape', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.safecrackersvest', 'epic'),
  ('ev.heist.premium', 'flair.ev.heist.dialtumbler', 'epic'),
  ('ev.heist.premium', 'backdrop.ev.heist.diamondshowroom', 'epic'),
  ('ev.heist.premium', 'flair.ev.heist.cutdiamond', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.plannersturtleneck', 'epic'),
  ('ev.heist.premium', 'backdrop.ev.heist.blueprintroom', 'epic'),
  ('ev.heist.premium', 'outfit.ev.heist.mastermindcoat', 'legendary'),
  ('ev.heist.premium', 'backdrop.ev.heist.velvetvault', 'legendary'),
  ('ev.heist.premium', 'outfit.ev.heist.diamondheisttux', 'legendary'),
  ('ev.heist.premium', 'screen.velvetvault', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.getawayjacket', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.tunnelescape', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.safecrackersvest', 'epic'),
  ('ev.heist.elite', 'flair.ev.heist.dialtumbler', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.diamondshowroom', 'epic'),
  ('ev.heist.elite', 'flair.ev.heist.cutdiamond', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.plannersturtleneck', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.blueprintroom', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.nightshiftguardcoat', 'epic'),
  ('ev.heist.elite', 'flair.ev.heist.lasertripwire', 'epic'),
  ('ev.heist.elite', 'backdrop.ev.heist.casinofloor', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.dealerswaistcoat', 'epic'),
  ('ev.heist.elite', 'outfit.ev.heist.mastermindcoat', 'legendary'),
  ('ev.heist.elite', 'backdrop.ev.heist.velvetvault', 'legendary'),
  ('ev.heist.elite', 'outfit.ev.heist.diamondheisttux', 'legendary'),
  ('ev.heist.elite', 'flair.ev.heist.masterkey', 'legendary'),
  ('ev.heist.elite', 'outfit.ev.heist.vaultkingssuit', 'legendary'),
  ('ev.heist.elite', 'backdrop.ev.heist.highrollerlounge', 'legendary'),
  ('ev.heist.elite', 'screen.velvetvault', 'epic'),
  ('ev.winter.basic', 'outfit.ev.winter.snowflakeknit', 'epic'),
  ('ev.winter.basic', 'outfit.ev.winter.icebluetailcoat', 'epic'),
  ('ev.winter.basic', 'backdrop.ev.winter.gingerbreadstreet', 'epic'),
  ('ev.winter.basic', 'outfit.ev.winter.sleighdriverscoat', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.snowflakeknit', 'epic'),
  ('ev.winter.premium', 'backdrop.ev.winter.snowglobevillage', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.icebluetailcoat', 'epic'),
  ('ev.winter.premium', 'flair.ev.winter.icecrystal', 'epic'),
  ('ev.winter.premium', 'backdrop.ev.winter.gingerbreadstreet', 'epic'),
  ('ev.winter.premium', 'flair.ev.winter.candycane', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.sleighdriverscoat', 'epic'),
  ('ev.winter.premium', 'backdrop.ev.winter.northernpines', 'epic'),
  ('ev.winter.premium', 'outfit.ev.winter.frostcrowncape', 'legendary'),
  ('ev.winter.premium', 'backdrop.ev.winter.icepalacehall', 'legendary'),
  ('ev.winter.premium', 'outfit.ev.winter.gingerbreadchefscoat', 'legendary'),
  ('ev.winter.elite', 'outfit.ev.winter.snowflakeknit', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.snowglobevillage', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.icebluetailcoat', 'epic'),
  ('ev.winter.elite', 'flair.ev.winter.icecrystal', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.gingerbreadstreet', 'epic'),
  ('ev.winter.elite', 'flair.ev.winter.candycane', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.sleighdriverscoat', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.northernpines', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.frostedvelvet', 'epic'),
  ('ev.winter.elite', 'flair.ev.winter.snowqueenstar', 'epic'),
  ('ev.winter.elite', 'backdrop.ev.winter.firesidelodge', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.cosycardigan', 'epic'),
  ('ev.winter.elite', 'outfit.ev.winter.frostcrowncape', 'legendary'),
  ('ev.winter.elite', 'backdrop.ev.winter.icepalacehall', 'legendary'),
  ('ev.winter.elite', 'outfit.ev.winter.gingerbreadchefscoat', 'legendary'),
  ('ev.winter.elite', 'flair.ev.winter.silverbells', 'legendary'),
  ('ev.winter.elite', 'outfit.ev.winter.wintermonarchrobe', 'legendary'),
  ('ev.winter.elite', 'backdrop.ev.winter.galaballroom', 'legendary'),
  ('ev.newyear.basic', 'outfit.ev.newyear.sparklersuit', 'epic'),
  ('ev.newyear.basic', 'outfit.ev.newyear.champagnejacket', 'epic'),
  ('ev.newyear.basic', 'backdrop.ev.newyear.clocktower', 'epic'),
  ('ev.newyear.basic', 'outfit.ev.newyear.confettiblazer', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.sparklersuit', 'epic'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.harbourfireworks', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.champagnejacket', 'epic'),
  ('ev.newyear.premium', 'flair.ev.newyear.bubbles', 'epic'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.clocktower', 'epic'),
  ('ev.newyear.premium', 'flair.ev.newyear.countdowndial', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.confettiblazer', 'epic'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.partystreet', 'epic'),
  ('ev.newyear.premium', 'outfit.ev.newyear.grandfinalecoat', 'legendary'),
  ('ev.newyear.premium', 'backdrop.ev.newyear.champagnetower', 'legendary'),
  ('ev.newyear.premium', 'outfit.ev.newyear.midnighttux', 'legendary'),
  ('ev.newyear.elite', 'outfit.ev.newyear.sparklersuit', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.harbourfireworks', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.champagnejacket', 'epic'),
  ('ev.newyear.elite', 'flair.ev.newyear.bubbles', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.clocktower', 'epic'),
  ('ev.newyear.elite', 'flair.ev.newyear.countdowndial', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.confettiblazer', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.partystreet', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.ballroomwaistcoat', 'epic'),
  ('ev.newyear.elite', 'flair.ev.newyear.partypopper', 'epic'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.rooftopcountdown', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.freshstartshirt', 'epic'),
  ('ev.newyear.elite', 'outfit.ev.newyear.grandfinalecoat', 'legendary'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.champagnetower', 'legendary'),
  ('ev.newyear.elite', 'outfit.ev.newyear.midnighttux', 'legendary'),
  ('ev.newyear.elite', 'flair.ev.newyear.confettistorm', 'legendary'),
  ('ev.newyear.elite', 'outfit.ev.newyear.yearoneregalia', 'legendary'),
  ('ev.newyear.elite', 'backdrop.ev.newyear.goldennewdawn', 'legendary'),
  ('ev.alpine.basic', 'outfit.ev.alpine.retroskisuit', 'epic'),
  ('ev.alpine.basic', 'outfit.ev.alpine.chaletknit', 'epic'),
  ('ev.alpine.basic', 'backdrop.ev.alpine.summitridge', 'epic'),
  ('ev.alpine.basic', 'outfit.ev.alpine.cablecarjacket', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.retroskisuit', 'epic'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.powderslope', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.chaletknit', 'epic'),
  ('ev.alpine.premium', 'flair.ev.alpine.edelweiss', 'epic'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.summitridge', 'epic'),
  ('ev.alpine.premium', 'flair.ev.alpine.summitflag', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.cablecarjacket', 'epic'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.cablecarvalley', 'epic'),
  ('ev.alpine.premium', 'outfit.ev.alpine.championsskijacket', 'legendary'),
  ('ev.alpine.premium', 'backdrop.ev.alpine.chaletterrace', 'legendary'),
  ('ev.alpine.premium', 'outfit.ev.alpine.mountaineersparka', 'legendary'),
  ('ev.alpine.premium', 'card.alpine', 'epic'),
  ('ev.alpine.premium', 'screen.aurorapeaks', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.retroskisuit', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.powderslope', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.chaletknit', 'epic'),
  ('ev.alpine.elite', 'flair.ev.alpine.edelweiss', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.summitridge', 'epic'),
  ('ev.alpine.elite', 'flair.ev.alpine.summitflag', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.cablecarjacket', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.cablecarvalley', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.sparobe', 'epic'),
  ('ev.alpine.elite', 'flair.ev.alpine.steamswirl', 'epic'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.glaciercave', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.mountainguideshell', 'epic'),
  ('ev.alpine.elite', 'outfit.ev.alpine.championsskijacket', 'legendary'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.chaletterrace', 'legendary'),
  ('ev.alpine.elite', 'outfit.ev.alpine.mountaineersparka', 'legendary'),
  ('ev.alpine.elite', 'flair.ev.alpine.gondolastar', 'legendary'),
  ('ev.alpine.elite', 'outfit.ev.alpine.alpinespacoat', 'legendary'),
  ('ev.alpine.elite', 'backdrop.ev.alpine.aurorapeaks', 'legendary'),
  ('ev.alpine.elite', 'card.alpine', 'epic'),
  ('ev.alpine.elite', 'screen.aurorapeaks', 'epic'),
  ('ev.lunar.basic', 'outfit.ev.lunar.lanternsilkjacket', 'epic'),
  ('ev.lunar.basic', 'outfit.ev.lunar.jadebuttontunic', 'epic'),
  ('ev.lunar.basic', 'backdrop.ev.lunar.luckyredcourtyard', 'epic'),
  ('ev.lunar.basic', 'outfit.ev.lunar.scalepatterncoat', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.lanternsilkjacket', 'epic'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.lanternstreet', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.jadebuttontunic', 'epic'),
  ('ev.lunar.premium', 'flair.ev.lunar.jadedisc', 'epic'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.luckyredcourtyard', 'epic'),
  ('ev.lunar.premium', 'flair.ev.lunar.luckyenvelope', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.scalepatterncoat', 'epic'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.pearlofthedragon', 'epic'),
  ('ev.lunar.premium', 'outfit.ev.lunar.dragondancerobe', 'legendary'),
  ('ev.lunar.premium', 'backdrop.ev.lunar.jadegarden', 'legendary'),
  ('ev.lunar.premium', 'outfit.ev.lunar.fortunebrocade', 'legendary'),
  ('ev.lunar.elite', 'outfit.ev.lunar.lanternsilkjacket', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.lanternstreet', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.jadebuttontunic', 'epic'),
  ('ev.lunar.elite', 'flair.ev.lunar.jadedisc', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.luckyredcourtyard', 'epic'),
  ('ev.lunar.elite', 'flair.ev.lunar.luckyenvelope', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.scalepatterncoat', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.pearlofthedragon', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.teamastersrobe', 'epic'),
  ('ev.lunar.elite', 'flair.ev.lunar.teasteam', 'epic'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.templegate', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.fortunesilkshirt', 'epic'),
  ('ev.lunar.elite', 'outfit.ev.lunar.dragondancerobe', 'legendary'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.jadegarden', 'legendary'),
  ('ev.lunar.elite', 'outfit.ev.lunar.fortunebrocade', 'legendary'),
  ('ev.lunar.elite', 'flair.ev.lunar.goldendragonsuit', 'legendary'),
  ('ev.lunar.elite', 'outfit.ev.lunar.teahousenight', 'legendary'),
  ('ev.lunar.elite', 'backdrop.ev.lunar.dragonfestivalsky', 'legendary'),
  ('ev.hearts.basic', 'outfit.ev.hearts.roseredblazer', 'epic'),
  ('ev.hearts.basic', 'outfit.ev.hearts.letterwriterscardigan', 'epic'),
  ('ev.hearts.basic', 'backdrop.ev.hearts.chocolateshop', 'epic'),
  ('ev.hearts.basic', 'outfit.ev.hearts.cupidwingjacket', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.roseredblazer', 'epic'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.rosegardenarch', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.letterwriterscardigan', 'epic'),
  ('ev.hearts.premium', 'flair.ev.hearts.sealedletter', 'epic'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.chocolateshop', 'epic'),
  ('ev.hearts.premium', 'flair.ev.hearts.truffle', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.cupidwingjacket', 'epic'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.cupidsarrow', 'epic'),
  ('ev.hearts.premium', 'outfit.ev.hearts.roseprincecoat', 'legendary'),
  ('ev.hearts.premium', 'backdrop.ev.hearts.writingdesk', 'legendary'),
  ('ev.hearts.premium', 'outfit.ev.hearts.chocolatierscoat', 'legendary'),
  ('ev.hearts.elite', 'outfit.ev.hearts.roseredblazer', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.rosegardenarch', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.letterwriterscardigan', 'epic'),
  ('ev.hearts.elite', 'flair.ev.hearts.sealedletter', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.chocolateshop', 'epic'),
  ('ev.hearts.elite', 'flair.ev.hearts.truffle', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.cupidwingjacket', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.cupidsarrow', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.candlelightvelvet', 'epic'),
  ('ev.hearts.elite', 'flair.ev.hearts.candleflame', 'epic'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.parisbalcony', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.locketwaistcoat', 'epic'),
  ('ev.hearts.elite', 'outfit.ev.hearts.roseprincecoat', 'legendary'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.writingdesk', 'legendary'),
  ('ev.hearts.elite', 'outfit.ev.hearts.chocolatierscoat', 'legendary'),
  ('ev.hearts.elite', 'flair.ev.hearts.cloudnine', 'legendary'),
  ('ev.hearts.elite', 'outfit.ev.hearts.sweetheartgalasuit', 'legendary'),
  ('ev.hearts.elite', 'backdrop.ev.hearts.starlitbridge', 'legendary'),
  ('ev.space.basic', 'outfit.ev.space.flightjumpsuit', 'epic'),
  ('ev.space.basic', 'outfit.ev.space.orbitbomber', 'epic'),
  ('ev.space.basic', 'backdrop.ev.space.moonbase', 'epic'),
  ('ev.space.basic', 'outfit.ev.space.roverengineerscoat', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.flightjumpsuit', 'epic'),
  ('ev.space.premium', 'backdrop.ev.space.launchpad', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.orbitbomber', 'epic'),
  ('ev.space.premium', 'flair.ev.space.ringedplanet', 'epic'),
  ('ev.space.premium', 'backdrop.ev.space.moonbase', 'epic'),
  ('ev.space.premium', 'flair.ev.space.moonrock', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.roverengineerscoat', 'epic'),
  ('ev.space.premium', 'backdrop.ev.space.redplanetdunes', 'epic'),
  ('ev.space.premium', 'outfit.ev.space.commandersspacesuit', 'legendary'),
  ('ev.space.premium', 'backdrop.ev.space.earthrise', 'legendary'),
  ('ev.space.premium', 'outfit.ev.space.lunarwalkersuit', 'legendary'),
  ('ev.space.elite', 'outfit.ev.space.flightjumpsuit', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.launchpad', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.orbitbomber', 'epic'),
  ('ev.space.elite', 'flair.ev.space.ringedplanet', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.moonbase', 'epic'),
  ('ev.space.elite', 'flair.ev.space.moonrock', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.roverengineerscoat', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.redplanetdunes', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.nebulasilkshirt', 'epic'),
  ('ev.space.elite', 'flair.ev.space.shootingstar', 'epic'),
  ('ev.space.elite', 'backdrop.ev.space.missioncontrol', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.flightdirectorvest', 'epic'),
  ('ev.space.elite', 'outfit.ev.space.commandersspacesuit', 'legendary'),
  ('ev.space.elite', 'backdrop.ev.space.earthrise', 'legendary'),
  ('ev.space.elite', 'outfit.ev.space.lunarwalkersuit', 'legendary'),
  ('ev.space.elite', 'flair.ev.space.satellite', 'legendary'),
  ('ev.space.elite', 'outfit.ev.space.galaxycaptaincoat', 'legendary'),
  ('ev.space.elite', 'backdrop.ev.space.deepspacewindow', 'legendary'),
  ('ev.carnival.basic', 'outfit.ev.carnival.masqueradejacket', 'epic'),
  ('ev.carnival.basic', 'outfit.ev.carnival.paradeshirt', 'epic'),
  ('ev.carnival.basic', 'backdrop.ev.carnival.featherplaza', 'epic'),
  ('ev.carnival.basic', 'outfit.ev.carnival.sambasequinjacket', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.masqueradejacket', 'epic'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.maskedballroom', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.paradeshirt', 'epic'),
  ('ev.carnival.premium', 'flair.ev.carnival.paradedrum', 'epic'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.featherplaza', 'epic'),
  ('ev.carnival.premium', 'flair.ev.carnival.peacockplume', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.sambasequinjacket', 'epic'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.beachparade', 'epic'),
  ('ev.carnival.premium', 'outfit.ev.carnival.grandmasqueradecoat', 'legendary'),
  ('ev.carnival.premium', 'backdrop.ev.carnival.paradeavenue', 'legendary'),
  ('ev.carnival.premium', 'outfit.ev.carnival.plumedshowmansuit', 'legendary'),
  ('ev.carnival.elite', 'outfit.ev.carnival.masqueradejacket', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.maskedballroom', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.paradeshirt', 'epic'),
  ('ev.carnival.elite', 'flair.ev.carnival.paradedrum', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.featherplaza', 'epic'),
  ('ev.carnival.elite', 'flair.ev.carnival.peacockplume', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.sambasequinjacket', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.beachparade', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.ringmastercoat', 'epic'),
  ('ev.carnival.elite', 'flair.ev.carnival.bigtopstar', 'epic'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.canalcarnival', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.harlequinvest', 'epic'),
  ('ev.carnival.elite', 'outfit.ev.carnival.grandmasqueradecoat', 'legendary'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.paradeavenue', 'legendary'),
  ('ev.carnival.elite', 'outfit.ev.carnival.plumedshowmansuit', 'legendary'),
  ('ev.carnival.elite', 'flair.ev.carnival.maracas', 'legendary'),
  ('ev.carnival.elite', 'outfit.ev.carnival.carnivalkingrobe', 'legendary'),
  ('ev.carnival.elite', 'backdrop.ev.carnival.goldenmaskhall', 'legendary'),
  ('ev.jungle.basic', 'outfit.ev.jungle.explorersshirt', 'epic'),
  ('ev.jungle.basic', 'outfit.ev.jungle.templescoutjacket', 'epic'),
  ('ev.jungle.basic', 'backdrop.ev.jungle.parrotcanopy', 'epic'),
  ('ev.jungle.basic', 'outfit.ev.jungle.vinegreenutilityvest', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.explorersshirt', 'epic'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.rivercamp', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.templescoutjacket', 'epic'),
  ('ev.jungle.premium', 'flair.ev.jungle.carvedglyph', 'epic'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.parrotcanopy', 'epic'),
  ('ev.jungle.premium', 'flair.ev.jungle.macawfeather', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.vinegreenutilityvest', 'epic'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.ropebridge', 'epic'),
  ('ev.jungle.premium', 'outfit.ev.jungle.expeditionleadercoat', 'legendary'),
  ('ev.jungle.premium', 'backdrop.ev.jungle.losttemple', 'legendary'),
  ('ev.jungle.premium', 'outfit.ev.jungle.tropicalprintsuit', 'legendary'),
  ('ev.jungle.elite', 'outfit.ev.jungle.explorersshirt', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.rivercamp', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.templescoutjacket', 'epic'),
  ('ev.jungle.elite', 'flair.ev.jungle.carvedglyph', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.parrotcanopy', 'epic'),
  ('ev.jungle.elite', 'flair.ev.jungle.macawfeather', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.vinegreenutilityvest', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.ropebridge', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.idolhunterjacket', 'epic'),
  ('ev.jungle.elite', 'flair.ev.jungle.goldenidol', 'epic'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.hiddenwaterfall', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.rainforestlinen', 'epic'),
  ('ev.jungle.elite', 'outfit.ev.jungle.expeditionleadercoat', 'legendary'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.losttemple', 'legendary'),
  ('ev.jungle.elite', 'outfit.ev.jungle.tropicalprintsuit', 'legendary'),
  ('ev.jungle.elite', 'flair.ev.jungle.firefly', 'legendary'),
  ('ev.jungle.elite', 'outfit.ev.jungle.jadejaguarrobe', 'legendary'),
  ('ev.jungle.elite', 'backdrop.ev.jungle.emeraldvalley', 'legendary'),
  ('ev.garden.basic', 'outfit.ev.garden.tulipblazer', 'epic'),
  ('ev.garden.basic', 'outfit.ev.garden.topiarygardenervest', 'epic'),
  ('ev.garden.basic', 'backdrop.ev.garden.palmhouse', 'epic'),
  ('ev.garden.basic', 'outfit.ev.garden.fountainbluesuit', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.tulipblazer', 'epic'),
  ('ev.garden.premium', 'backdrop.ev.garden.tuliprows', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.topiarygardenervest', 'epic'),
  ('ev.garden.premium', 'flair.ev.garden.topiaryswan', 'epic'),
  ('ev.garden.premium', 'backdrop.ev.garden.palmhouse', 'epic'),
  ('ev.garden.premium', 'flair.ev.garden.orchid', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.fountainbluesuit', 'epic'),
  ('ev.garden.premium', 'backdrop.ev.garden.fountaincourt', 'epic'),
  ('ev.garden.premium', 'outfit.ev.garden.gardenprincecoat', 'legendary'),
  ('ev.garden.premium', 'backdrop.ev.garden.mazegarden', 'legendary'),
  ('ev.garden.premium', 'outfit.ev.garden.botanistscoat', 'legendary'),
  ('ev.garden.elite', 'outfit.ev.garden.tulipblazer', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.tuliprows', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.topiarygardenervest', 'epic'),
  ('ev.garden.elite', 'flair.ev.garden.topiaryswan', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.palmhouse', 'epic'),
  ('ev.garden.elite', 'flair.ev.garden.orchid', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.fountainbluesuit', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.fountaincourt', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.orangerylinen', 'epic'),
  ('ev.garden.elite', 'flair.ev.garden.orangeblossom', 'epic'),
  ('ev.garden.elite', 'backdrop.ev.garden.palacerosegarden', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.gardenpartyshirt', 'epic'),
  ('ev.garden.elite', 'outfit.ev.garden.gardenprincecoat', 'legendary'),
  ('ev.garden.elite', 'backdrop.ev.garden.mazegarden', 'legendary'),
  ('ev.garden.elite', 'outfit.ev.garden.botanistscoat', 'legendary'),
  ('ev.garden.elite', 'flair.ev.garden.waterlily', 'legendary'),
  ('ev.garden.elite', 'outfit.ev.garden.royalgardenersrobe', 'legendary'),
  ('ev.garden.elite', 'backdrop.ev.garden.goldengategardens', 'legendary');

insert into private.store_seasons (season, theme, founder, starts) values
  (1, 'founder', true, '2026-09-28'),
  (2, 'spring', false, '2027-03-29'),
  (3, 'riviera', false, '2027-09-27');

insert into private.store_pass_rewards (season, track, tier, reward_id, kind, amount) values
  (1, 'f', 1, 'outfit.s1.pennant', 'outfit', 0),
  (1, 'f', 3, 'backdrop.ledger', 'backdrop', 0),
  (1, 'f', 6, 'card.p.slate', 'profileCard', 0),
  (1, 'f', 10, 'box.f10', 'box', 1),
  (1, 'p', 11, 'outfit.s1.cash', 'outfit', 0),
  (1, 'f', 13, 'outfit.s1.brass', 'outfit', 0),
  (1, 'f', 16, 'box.f16', 'box', 1),
  (1, 'p', 17, 'outfit.s1.dusk', 'outfit', 0),
  (1, 'f', 20, 'card.p.ember', 'profileCard', 0),
  (1, 'f', 26, 'box.f26', 'box', 1),
  (1, 'f', 30, 'outfit.s1.finisher', 'outfit', 0),
  (1, 'p', 1, 'outfit.s1.moss', 'outfit', 0),
  (1, 'p', 2, 'outfit.s1.walnut', 'outfit', 0),
  (1, 'p', 3, 'advisor.patience', 'advisorLine', 0),
  (1, 'p', 4, 'box.p4', 'box', 1),
  (1, 'p', 6, 'outfit.s1.plus', 'outfit', 0),
  (1, 'p', 7, 'gold.p7', 'gold', 4),
  (1, 'p', 8, 'card.c.brass', 'companyCard', 0),
  (1, 'p', 9, 'trade.engraved', 'tradePlate', 0),
  (1, 'p', 10, 'box.p10', 'box', 2),
  (1, 'p', 12, 'outfit.s1.rose', 'outfit', 0),
  (1, 'p', 13, 'gold.p13', 'gold', 6),
  (1, 'p', 14, 'card.p.gilt', 'profileCard', 0),
  (1, 'p', 15, 'flair.crest', 'richListFlair', 0),
  (1, 'p', 16, 'box.p16', 'box', 2),
  (1, 'p', 18, 'advisor.horizon', 'advisorLine', 0),
  (1, 'p', 19, 'gold.p19', 'gold', 8),
  (1, 'p', 20, 'slot.extra', 'saveSlot', 0),
  (1, 'p', 22, 'card.c.silver', 'companyCard', 0),
  (1, 'p', 24, 'backdrop.marble', 'backdrop', 0),
  (1, 'p', 25, 'box.p25', 'box', 2),
  (1, 'p', 26, 'card.p.aurora', 'profileCard', 0),
  (1, 'p', 27, 'outfit.s1.ocean', 'outfit', 0),
  (1, 'p', 28, 'trade.gilded', 'tradePlate', 0),
  (1, 'p', 29, 'gold.p29', 'gold', 10),
  (1, 'p', 30, 'outfit.s1.crown', 'outfit', 0),
  (1, 'p', 31, 'outfit.s1.ledgergreen', 'outfit', 0),
  (1, 'p', 32, 'box.s1.p32', 'box', 2),
  (1, 'p', 33, 'backdrop.s1.countinghouse', 'backdrop', 0),
  (1, 'p', 34, 'outfit.s1.foundry', 'outfit', 0),
  (1, 'p', 35, 'flair.s1.brassseal', 'richListFlair', 0),
  (1, 'p', 36, 'gold.s1.p36', 'gold', 12),
  (1, 'p', 37, 'outfit.s1.midnight', 'outfit', 0),
  (1, 'p', 38, 'box.s1.p38', 'box', 2),
  (1, 'p', 39, 'backdrop.s1.ledgervault', 'backdrop', 0),
  (1, 'p', 40, 'gold.s1.p40', 'gold', 14),
  (1, 'p', 41, 'outfit.s1.brassbtn', 'outfit', 0),
  (1, 'p', 42, 'flair.s1.founderstar', 'richListFlair', 0),
  (1, 'p', 43, 'box.s1.p43', 'box', 3),
  (1, 'p', 44, 'outfit.s1.inkgold', 'outfit', 0),
  (1, 'p', 45, 'backdrop.s1.foundershall', 'backdrop', 0),
  (1, 'p', 46, 'gold.s1.p46', 'gold', 16),
  (1, 'p', 47, 'outfit.s1.chairman', 'outfit', 0),
  (1, 'p', 48, 'flair.s1.inkcrest', 'richListFlair', 0),
  (1, 'p', 49, 'xp.s1.p49', 'xp', 200),
  (1, 'p', 50, 'outfit.s1.regalia', 'outfit', 0),
  (1, 'f', 33, 'outfit.s1.clerkvest', 'outfit', 0),
  (1, 'f', 36, 'box.s1.f36', 'box', 1),
  (1, 'f', 40, 'outfit.s1.dayone', 'outfit', 0),
  (1, 'f', 43, 'gold.s1.f43', 'gold', 12),
  (1, 'f', 46, 'backdrop.s1.quietoffice', 'backdrop', 0),
  (1, 'f', 50, 'outfit.s1.laurelcoat', 'outfit', 0),
  (1, 'p', 23, 'card.gilt', 'bankCard', 0),
  (1, 'p', 5, 'screen.dawn', 'screenBackground', 0),
  (1, 'f', 23, 'screen.sand', 'screenBackground', 0),
  (1, 'p', 21, 'screen.harbour', 'screenBackground', 0),
  (2, 'f', 1, 'outfit.s2.sprout', 'outfit', 0),
  (2, 'f', 2, 'xp.s2.f2', 'xp', 60),
  (2, 'f', 7, 'spring.egg', 'artifact', 0),
  (2, 'f', 10, 'box.s2.f10', 'box', 1),
  (2, 'p', 23, 'advisor.s2.spring', 'advisorLine', 0),
  (2, 'f', 16, 'box.s2.f16', 'box', 1),
  (2, 'p', 18, 'spring.blossom', 'artifact', 0),
  (2, 'f', 20, 'card.p.blossom', 'profileCard', 0),
  (2, 'f', 23, 'backdrop.orchard', 'backdrop', 0),
  (2, 'f', 26, 'box.s2.f26', 'box', 1),
  (2, 'f', 30, 'outfit.s2.fairday', 'outfit', 0),
  (2, 'p', 1, 'outfit.s2.mint', 'outfit', 0),
  (2, 'p', 2, 'outfit.s2.egg', 'outfit', 0),
  (2, 'p', 3, 'advisor.s2.market', 'advisorLine', 0),
  (2, 'p', 4, 'box.s2.p4', 'box', 2),
  (2, 'p', 5, 'backdrop.pastel', 'backdrop', 0),
  (2, 'p', 6, 'outfit.s2.plus', 'outfit', 0),
  (2, 'p', 7, 'gold.s2.p7', 'gold', 24),
  (2, 'p', 8, 'card.c.roadster', 'companyCard', 0),
  (2, 'p', 9, 'trade.market', 'tradePlate', 0),
  (2, 'p', 10, 'box.s2.p10', 'box', 2),
  (2, 'p', 11, 'spring.hare', 'artifact', 0),
  (2, 'p', 12, 'outfit.s2.lilac', 'outfit', 0),
  (2, 'p', 13, 'xp.s2.p13', 'xp', 200),
  (2, 'p', 14, 'card.p.pastel', 'profileCard', 0),
  (2, 'p', 15, 'flair.egg', 'richListFlair', 0),
  (2, 'p', 16, 'box.s2.p16', 'box', 2),
  (2, 'p', 17, 'advisor.s2.patience', 'advisorLine', 0),
  (2, 'p', 19, 'gold.s2.p19', 'gold', 36),
  (2, 'p', 20, 'spring.jewel', 'artifact', 0),
  (2, 'p', 21, 'backdrop.dawn.s2', 'backdrop', 0),
  (2, 'p', 22, 'card.c.yacht', 'companyCard', 0),
  (2, 'p', 24, 'backdrop.marble.s2', 'backdrop', 0),
  (2, 'p', 25, 'box.s2.p25', 'box', 3),
  (2, 'p', 26, 'card.p.dawn', 'profileCard', 0),
  (2, 'p', 27, 'xp.s2.p27', 'xp', 250),
  (2, 'p', 28, 'trade.gilded.s2', 'tradePlate', 0),
  (2, 'p', 29, 'gold.s2.p29', 'gold', 50),
  (2, 'p', 30, 'outfit.s2.crown', 'outfit', 0),
  (2, 'p', 31, 'outfit.s2.daffodil', 'outfit', 0),
  (2, 'p', 32, 'box.s2.p32', 'box', 2),
  (2, 'p', 33, 'backdrop.s2.tulipfield', 'backdrop', 0),
  (2, 'p', 34, 'outfit.s2.tulip', 'outfit', 0),
  (2, 'p', 35, 'flair.s2.daisychain', 'richListFlair', 0),
  (2, 'p', 36, 'gold.s2.p36', 'gold', 40),
  (2, 'p', 37, 'outfit.s2.blossombrocade', 'outfit', 0),
  (2, 'p', 38, 'box.s2.p38', 'box', 2),
  (2, 'p', 39, 'backdrop.s2.greenhouse', 'backdrop', 0),
  (2, 'p', 40, 'gold.s2.p40', 'gold', 45),
  (2, 'p', 41, 'outfit.s2.harestitch', 'outfit', 0),
  (2, 'p', 42, 'flair.s2.petals', 'richListFlair', 0),
  (2, 'p', 43, 'box.s2.p43', 'box', 3),
  (2, 'p', 44, 'outfit.s2.marketlinen', 'outfit', 0),
  (2, 'p', 45, 'backdrop.s2.blossomlane', 'backdrop', 0),
  (2, 'p', 46, 'gold.s2.p46', 'gold', 55),
  (2, 'p', 47, 'outfit.s2.orchardgala', 'outfit', 0),
  (2, 'p', 48, 'flair.s2.goldegg', 'richListFlair', 0),
  (2, 'p', 49, 'xp.s2.p49', 'xp', 250),
  (2, 'p', 50, 'outfit.s2.mantle', 'outfit', 0),
  (2, 'f', 33, 'outfit.s2.greenhousesmock', 'outfit', 0),
  (2, 'f', 36, 'box.s2.f36', 'box', 1),
  (2, 'f', 40, 'outfit.s2.meadowknit', 'outfit', 0),
  (2, 'f', 43, 'gold.s2.f43', 'gold', 40),
  (2, 'f', 46, 'backdrop.s2.meadow', 'backdrop', 0),
  (2, 'f', 50, 'outfit.s2.springfinish', 'outfit', 0),
  (2, 'f', 12, 'card.aurora', 'bankCard', 0),
  (3, 'f', 1, 'outfit.s3.deckpolo', 'outfit', 0),
  (3, 'f', 3, 'backdrop.s3.promenade', 'backdrop', 0),
  (3, 'f', 6, 'xp.s3.f6', 'xp', 250),
  (3, 'f', 10, 'box.s3.f10', 'box', 1),
  (3, 'f', 13, 'outfit.s3.terraceshirt', 'outfit', 0),
  (3, 'f', 16, 'box.s3.f16', 'box', 1),
  (3, 'f', 20, 'gold.s3.f20', 'gold', 12),
  (3, 'f', 23, 'backdrop.s3.marinamorning', 'backdrop', 0),
  (3, 'f', 26, 'box.s3.f26', 'box', 1),
  (3, 'f', 30, 'outfit.s3.finisher', 'outfit', 0),
  (3, 'p', 1, 'outfit.s3.azurelinen', 'outfit', 0),
  (3, 'p', 2, 'outfit.s3.sailorstripe', 'outfit', 0),
  (3, 'p', 3, 'xp.s3.p3', 'xp', 250),
  (3, 'p', 4, 'box.s3.p4', 'box', 2),
  (3, 'p', 5, 'backdrop.s3.azurebay', 'backdrop', 0),
  (3, 'p', 6, 'outfit.s3.coralblazer', 'outfit', 0),
  (3, 'p', 7, 'gold.s3.p7', 'gold', 12),
  (3, 'p', 8, 'flair.s3.seashell', 'richListFlair', 0),
  (3, 'p', 9, 'outfit.s3.harbourwind', 'outfit', 0),
  (3, 'p', 10, 'box.s3.p10', 'box', 2),
  (3, 'p', 11, 'outfit.s3.sunsetsilk', 'outfit', 0),
  (3, 'p', 12, 'outfit.s3.regatta', 'outfit', 0),
  (3, 'p', 13, 'gold.s3.p13', 'gold', 18),
  (3, 'p', 14, 'backdrop.s3.cabanabeach', 'backdrop', 0),
  (3, 'p', 15, 'flair.s3.sunglint', 'richListFlair', 0),
  (3, 'p', 16, 'box.s3.p16', 'box', 2),
  (3, 'p', 17, 'outfit.s3.marinaevening', 'outfit', 0),
  (3, 'p', 18, 'xp.s3.p18', 'xp', 250),
  (3, 'p', 19, 'gold.s3.p19', 'gold', 18),
  (3, 'p', 20, 'flair.s3.anchor', 'richListFlair', 0),
  (3, 'p', 21, 'backdrop.s3.yachtsunset', 'backdrop', 0),
  (3, 'p', 22, 'outfit.s3.terracotta', 'outfit', 0),
  (3, 'p', 23, 'gold.s3.p23', 'gold', 24),
  (3, 'p', 24, 'backdrop.s3.casinoterrace', 'backdrop', 0),
  (3, 'p', 25, 'box.s3.p25', 'box', 2),
  (3, 'p', 26, 'outfit.s3.yachtclub', 'outfit', 0),
  (3, 'p', 27, 'outfit.s3.casinotux', 'outfit', 0),
  (3, 'p', 28, 'flair.s3.champagne', 'richListFlair', 0),
  (3, 'p', 29, 'gold.s3.p29', 'gold', 24),
  (3, 'p', 30, 'outfit.s3.crown', 'outfit', 0),
  (3, 'p', 31, 'outfit.s3.seersucker', 'outfit', 0),
  (3, 'p', 32, 'box.s3.p32', 'box', 2),
  (3, 'p', 33, 'backdrop.s3.lemongrove', 'backdrop', 0),
  (3, 'p', 34, 'outfit.s3.cabana', 'outfit', 0),
  (3, 'p', 35, 'flair.s3.goldwave', 'richListFlair', 0),
  (3, 'p', 36, 'gold.s3.p36', 'gold', 12),
  (3, 'p', 37, 'outfit.s3.cannes', 'outfit', 0),
  (3, 'p', 38, 'box.s3.p38', 'box', 2),
  (3, 'p', 39, 'backdrop.s3.hillvilla', 'backdrop', 0),
  (3, 'p', 40, 'gold.s3.p40', 'gold', 18),
  (3, 'p', 41, 'outfit.s3.dunekaftan', 'outfit', 0),
  (3, 'p', 42, 'flair.s3.beam', 'richListFlair', 0),
  (3, 'p', 43, 'box.s3.p43', 'box', 3),
  (3, 'p', 44, 'outfit.s3.sapphire', 'outfit', 0),
  (3, 'p', 45, 'backdrop.s3.hotelpool', 'backdrop', 0),
  (3, 'p', 46, 'gold.s3.p46', 'gold', 24),
  (3, 'p', 47, 'outfit.s3.whitetux', 'outfit', 0),
  (3, 'p', 48, 'flair.s3.neonpalm', 'richListFlair', 0),
  (3, 'p', 50, 'outfit.s3.sunsetrobe', 'outfit', 0),
  (3, 'f', 33, 'outfit.s3.boattee', 'outfit', 0),
  (3, 'f', 36, 'box.s3.f36', 'box', 1),
  (3, 'f', 40, 'outfit.s3.resortshirt', 'outfit', 0),
  (3, 'f', 43, 'gold.s3.f43', 'gold', 12),
  (3, 'f', 46, 'backdrop.s3.palmboulevard', 'backdrop', 0),
  (3, 'f', 50, 'outfit.s3.seasoncoat', 'outfit', 0),
  (3, 'p', 49, 'screen.yachtsunset', 'screenBackground', 0);

insert into private.store_level_rewards (level, gold) values
  (2, 1),
  (3, 1),
  (4, 1),
  (5, 1),
  (6, 1),
  (7, 1),
  (8, 1),
  (9, 1),
  (10, 2),
  (11, 2),
  (12, 2),
  (13, 2),
  (14, 2),
  (15, 2),
  (16, 2),
  (17, 2),
  (18, 2),
  (19, 2),
  (20, 4),
  (21, 2),
  (22, 2),
  (23, 2),
  (24, 2),
  (25, 2),
  (26, 2),
  (27, 2),
  (28, 2),
  (29, 2),
  (30, 4),
  (31, 3),
  (32, 3),
  (33, 3),
  (34, 3),
  (35, 3),
  (36, 3),
  (37, 3),
  (38, 3),
  (39, 3),
  (40, 6),
  (41, 3),
  (42, 3),
  (43, 3),
  (44, 3),
  (45, 3),
  (46, 3),
  (47, 3),
  (48, 3),
  (49, 3),
  (50, 6),
  (51, 3),
  (52, 3),
  (53, 3),
  (54, 3),
  (55, 3),
  (56, 3),
  (57, 3),
  (58, 3),
  (59, 3),
  (60, 6),
  (61, 4),
  (62, 4),
  (63, 4),
  (64, 4),
  (65, 4),
  (66, 4),
  (67, 4),
  (68, 4),
  (69, 4),
  (70, 8),
  (71, 4),
  (72, 4),
  (73, 4),
  (74, 4),
  (75, 4),
  (76, 4),
  (77, 4),
  (78, 4),
  (79, 4),
  (80, 8),
  (81, 4),
  (82, 4),
  (83, 4),
  (84, 4),
  (85, 4),
  (86, 4),
  (87, 4),
  (88, 4),
  (89, 4),
  (90, 8),
  (91, 4),
  (92, 4),
  (93, 4),
  (94, 4),
  (95, 4),
  (96, 4),
  (97, 4),
  (98, 4),
  (99, 4),
  (100, 100);

insert into private.store_retired (id, gold) values
  ('gold.theme.sage', 15),
  ('gold.theme.amber', 35),
  ('gold.theme.indigo', 80),
  ('av.key', 15),
  ('av.paw', 15),
  ('av.tortoise', 15),
  ('av.summit', 15),
  ('av.sailboat', 35),
  ('av.workshop', 35),
  ('av.jet', 35),
  ('av.toast', 35),
  ('av.diamond', 80),
  ('av.goldstar', 80),
  ('av.sleight', 80),
  ('gold.plate.pewter', 15),
  ('gold.plate.ribbon', 15),
  ('gold.plate.chalk', 15),
  ('gold.plate.woodsign', 15),
  ('gold.plate.tape', 15),
  ('gold.plate.copper', 35),
  ('gold.plate.brassplaque', 35),
  ('gold.plate.enamel', 35),
  ('gold.plate.slate', 35),
  ('gold.plate.neonbar', 80),
  ('gold.plate.marbleslab', 80),
  ('gold.plate.carbon', 80),
  ('gold.plate.onyx', 80),
  ('face.8', 20),
  ('face.9', 20),
  ('face.10', 20),
  ('face.11', 60),
  ('face.12', 60),
  ('face.13', 60),
  ('face.14', 260),
  ('face.15', 260);

insert into private.store_gold_products (product_id, kind, gold, box_kind, box_count) values
  ('com.ledger.gold.pouch', 'gold', 20, null, 0),
  ('com.ledger.gold.purse', 'gold', 55, null, 0),
  ('com.ledger.gold.chest', 'gold', 120, null, 0),
  ('com.ledger.gold.vault', 'gold', 260, null, 0),
  ('com.ledger.gold.hoard', 'gold', 700, null, 0),
  ('com.ledger.season.bundle', 'pass', 10, 'cabinet', 1),
  ('com.ledger.season.levels', 'pass', 10, 'cabinet', 1),
  ('com.ledger.pro', 'perk', 250, null, 0),
  ('com.ledger.pro.yearly', 'perk', 250, null, 0),
  ('com.ledger.founder', 'perk', 600, null, 0),
  ('com.ledger.plus.monthly', 'plan', 0, null, 0),
  ('com.ledger.plus.yearly', 'plan', 0, null, 0);

insert into private.store_money_packs (id, gold, bonus_percent, free) values
  ('handful', 10, 0, false),
  ('bundle', 50, 5, false),
  ('case', 125, 10, false),
  ('safe', 250, 15, false),
  ('mountain', 530, 20, false),
  ('free', 2, 0, true);

insert into private.store_services (id, price) values
  ('companyNameSkip', 15),
  ('usernameChange', 20);

create or replace function private.store_setting(k text) returns int language sql immutable as $$
  select ('{"eventEpochDay": 739922, "eventRotationDays": 14, "founderLastSeason": 1, "founderPassTiers": 10, "freeMoneyPerDay": 2, "levelsTiers": 10, "moneyPackWeeklyGold": 1060, "seasonDays": 182}'::jsonb ->> k)::int;
$$;
-- store catalog end

$mig0088$;
    insert into supabase_migrations.schema_migrations (version, name) values ('0088', 'skin_catalogue');
    raise notice 'applied 0088';
  else
    raise notice 'already applied 0088';
  end if;
end $run0088$;
