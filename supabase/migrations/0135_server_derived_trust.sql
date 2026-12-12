alter table public.profiles add column country_changed_at timestamptz;

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('country.cooldown_days', 28, 0, 365),
  ('value.nw_multiple', 3, 1, 100),
  ('venture.max_per_chair', 3, 1, 50),
  ('venture.call_cap_share', 0.25, 0, 1),
  ('startup.vote_share', 0.5, 0.01, 1)
on conflict (key) do nothing;

create function private.wallet_in(uid uuid, cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(0, floor(private.fx_convert(private.money_balance(uid), private.wallet_currency(uid), cur) * 100) / 100);
$$;

create function private.wallet_can_pay(uid uuid, amount numeric, cur text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_computer(uid) or coalesce((select p.is_bot from public.profiles p where p.id = uid), false) or private.wallet_in(uid, cur) >= amount;
$$;

create function private.server_nw_in(uid uuid, cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(0, floor(private.server_net_worth_nok(uid) / private.market_fx(cur) * 100) / 100);
$$;

create table public.startup_milestone_votes (
  startup_id uuid not null references public.startups (id) on delete cascade,
  stage int not null,
  investor_id uuid not null references public.profiles (id) on delete cascade,
  approve boolean not null,
  created_at timestamptz not null default now(),
  primary key (startup_id, stage, investor_id)
);
alter table public.startup_milestone_votes enable row level security;
revoke all on public.startup_milestone_votes from anon, authenticated;
create index startup_milestone_votes_investor on public.startup_milestone_votes (investor_id);

create or replace function private.cash_ceiling(uid uuid, p_currency text) returns numeric language sql stable security definer set search_path = '' as $$
  select case when p.is_bot or private.is_computer(p.id) then 1000000000000::numeric else private.wallet_in(p.id, p_currency) end from public.profiles p where p.id = uid;
$$;

create or replace function public.report_company_cash(p_cash numeric) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.company_offers o set buyer_cash = private.wallet_in(uid, l.currency), cash_at = now()
    from public.company_listings l where l.id = o.listing_id and o.buyer_id = uid and o.status = 'pending';
end $$;

create or replace function public.make_company_offer(p_listing uuid, p_price numeric, p_cash numeric)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'company_offer', 30);
  perform private.company_expire();
  select * into l from public.company_listings where id = p_listing and status = 'open' for update;
  if not found then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if l.owner_id = uid then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, l.owner_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, l.owner_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if p_price is null or p_price <= 0 or p_price < l.value * private.rule_num('band.startup_low') - 0.005 or p_price > l.value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  if p_cash is null or p_cash < 0 or p_cash > 1000000000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if exists (select 1 from public.company_offers where listing_id = l.id and buyer_id = uid and status = 'pending') then raise exception 'already_offered' using errcode = 'P0001'; end if;
  if (select count(*) from public.company_offers where listing_id = l.id and status = 'pending') >= 6 then raise exception 'offers_full' using errcode = 'P0001'; end if;
  if (select count(*) from public.company_offers where buyer_id = uid and status = 'pending') >= 10 then raise exception 'too_many_offers' using errcode = 'P0001'; end if;
  insert into public.company_offers (listing_id, buyer_id, price, buyer_cash) values (l.id, uid, round(p_price, 2), private.wallet_in(uid, l.currency)) returning id into made;
  return jsonb_build_object('id', made);
end $$;

create or replace function public.answer_company_offer(p_offer uuid, p_accept boolean)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; tax numeric; bcc text; buyer_name text; seller_name text;
  buyer_bot boolean; ledger boolean := to_regclass('public.bot_ledger') is not null; bc record; need numeric; stake boolean;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  if not p_accept then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'declined', 'repeated', false);
  end if;
  perform private.require_free(uid, 'trade');
  if l.status <> 'open' then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, o.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, o.buyer_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if o.price < l.value * private.rule_num('band.startup_low') - 0.005 or o.price > l.value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select country_code, is_bot into bcc, buyer_bot from public.profiles where id = o.buyer_id;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  if buyer_bot and ledger then
    select c.id, c.currency into bc from public.bot_companies c
     where c.owner_id = o.buyer_id and c.status = 'open' and c.cash * private.market_fx(c.currency) >= (o.price + tax) * private.market_fx(l.currency)
     order by c.cash * private.market_fx(c.currency) desc limit 1 for update of c;
    if not found then
      update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
      return jsonb_build_object('status', 'buyer_short', 'repeated', false);
    end if;
  elsif not private.wallet_can_pay(o.buyer_id, o.price + tax, l.currency) then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'buyer_short', 'repeated', false);
  end if;
  buyer_name := private.display_name(o.buyer_id);
  seller_name := private.display_name(uid);
  update public.company_offers set status = 'accepted', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
  update public.company_offers set status = 'declined', answered_at = now() where listing_id = l.id and status = 'pending';
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  stake := l.share < 1;
  perform private.settle(uid, o.price, l.currency, case when stake then 'company_stake_sale' else 'company_sale' end, o.id::text,
    case when stake then 'Sold ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name else 'Sold ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('listingKey', l.company_key, 'price', o.price, 'buyer', buyer_name, 'name', l.company_name, 'share', l.share));
  if buyer_bot and ledger then
    need := round((o.price + tax) * private.market_fx(l.currency) / private.market_fx(bc.currency), 2);
    perform private.bot_post(bc.id, 'equity', 'cash', need);
  elsif stake then
    perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_stake_purchase', o.id::text,
      'Bought ' || round(l.share * 100) || '% of ' || l.company_name || ' from ' || seller_name,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'share', l.share));
  else
    perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_purchase', o.id::text, 'Bought ' || l.company_name || ' from ' || seller_name,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'snapshot', l.snapshot));
  end if;
  perform private.treasury_post(bcc, tax, 'company_transfer_tax', l.id::text);
  update public.company_offers set buyer_cash = greatest(0, buyer_cash - o.price - tax) where buyer_id = o.buyer_id and status = 'pending';
  return jsonb_build_object('status', 'accepted', 'price', o.price, 'repeated', false);
end $$;

create or replace function public.place_live_order(p_listing uuid, p_side exchange_side, p_shares bigint, p_price numeric, p_currency text, p_cash numeric)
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
    if need + reserved > private.wallet_in(uid, l.currency) then raise exception 'exchange_cash' using errcode = 'P0001'; end if;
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

create or replace function private.auction_cash_check(uid uuid, aid uuid, amount bigint, cash bigint)
 returns void language plpgsql security definer set search_path = '' as $$
declare c record; usable numeric;
begin
  perform pg_advisory_xact_lock(hashtextextended('auction_hold:' || uid::text, 0));
  select * into c from private.auction_committed(uid, aid);
  if c.n >= 10 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  usable := private.wallet_in(uid, 'NOK');
  if amount + c.total > usable then raise exception 'auction_cash' using errcode = 'P0001'; end if;
end $$;

create or replace function private.auction_finish(aid uuid)
 returns void language plpgsql security definer set search_path = '' as $$
declare a public.auctions; lead public.auction_bids; v_fee bigint; nm text; done text[] := '{}'; meta jsonb;
begin
  select * into a from public.auctions where id = aid for update;
  if not found or a.status <> 'live' then return; end if;
  if not a.cabinet then
    update public.auctions set status = 'cancelled', closed_at = now() where id = a.id;
    update public.artifact_pieces set in_auction = null where in_auction = a.id;
    return;
  end if;
  lead := private.auction_lead(a.id);
  nm := private.auction_item_name(a.def_id);
  meta := jsonb_build_object('auctionID', a.id, 'defID', a.def_id, 'serial', a.serial);
  if lead.id is not null and (a.reserve is null or lead.amount >= a.reserve) and not private.linked(a.seller_id, lead.bidder_id) and private.wallet_can_pay(lead.bidder_id, lead.amount, a.currency) then
    v_fee := private.auction_fee(lead.amount);
    update public.auctions set status = 'sold', sold_for = lead.amount, winner_id = lead.bidder_id, fee = v_fee, closed_at = now(), ends_at = least(ends_at, now())
     where id = a.id;
    perform private.auction_pay(lead.bidder_id, -lead.amount, 'auction_win', a.id::text || ':win', 'Won at auction: ' || nm, meta);
    perform private.auction_pay(a.seller_id, lead.amount - v_fee, 'auction_sale', a.id::text || ':sale', 'Sold at auction: ' || nm,
      meta || jsonb_build_object('fee', v_fee));
    if not private.auction_is_bot(lead.bidder_id) then
      done := private.cabinet_add(lead.bidder_id, a.def_id, a.serial, 'acquired', 'auction');
      insert into public.auction_notices (user_id, auction_id, role, status, price, fee, currency, completed)
        values (lead.bidder_id, a.id, 'winner', 'sold', lead.amount, v_fee, a.currency, coalesce(done, '{}'));
    end if;
    if not private.auction_is_bot(a.seller_id) then
      insert into public.auction_notices (user_id, auction_id, role, status, price, fee, currency)
        values (a.seller_id, a.id, 'seller', 'sold', lead.amount, v_fee, a.currency);
    end if;
  else
    update public.auctions set status = 'unsold', closed_at = now() where id = a.id;
    if not private.auction_is_bot(a.seller_id) then
      perform private.cabinet_add(a.seller_id, a.def_id, a.serial, a.origin, a.source);
      insert into public.auction_notices (user_id, auction_id, role, status, price, currency)
        values (a.seller_id, a.id, 'seller', 'unsold', coalesce(lead.amount, a.start_price), a.currency);
    end if;
    if lead.id is not null and not private.auction_is_bot(lead.bidder_id) then
      insert into public.auction_notices (user_id, auction_id, role, status, price, currency) values (lead.bidder_id, a.id, 'bidder', 'unsold', lead.amount, a.currency);
    end if;
  end if;
end $$;

create or replace function private.level_pace(uid uuid) returns integer language sql stable security definer set search_path = '' as $$
  select case when private.is_admin(uid) then 1000 else private.server_level(uid) end;
$$;

create function private.jv_scale(chair uuid, due numeric, cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select case when due <= 0 then 1 else least(1, private.wallet_in(chair, cur) / due) end;
$$;

create or replace function private.jv_apply(v ventures, it venture_items)
 returns void language plpgsql security definer set search_path = '' as $$
declare k text := it.kind::text; amt numeric; part numeric; paid numeric := 0; r record; pid uuid; val numeric; tot numeric := private.jv_total_shares(v.id); scale numeric;
begin
  if k in ('dividend', 'capital') then
    if tot <= 0 or private.jv_payout_recent(v.id, k, it.id) then return; end if;
    amt := least(coalesce((it.params ->> 'amount')::numeric, 0), private.jv_payout_cap(v));
    if amt <= 0 then return; end if;
  end if;
  if k = 'dividend' then
    scale := private.jv_scale(v.chair_id, amt * (tot - (select shares from public.venture_partners where venture_id = v.id and member_id = v.chair_id)) / tot, v.currency);
    for r in select member_id, shares from public.venture_partners where venture_id = v.id and member_id <> v.chair_id loop
      part := floor(amt * r.shares / tot * scale * 100) / 100;
      continue when part <= 0;
      perform private.settle(r.member_id, part, v.currency, 'venture_dividend', v.id::text, 'Dividend: ' || v.name, jsonb_build_object('ventureID', v.id));
      paid := paid + part;
    end loop;
    if paid > 0 then
      perform private.settle(v.chair_id, -paid, v.currency, 'venture_company_payout', v.id::text, 'Dividend paid to partners', jsonb_build_object('ventureID', v.id, 'companyKey', v.company_key));
    end if;
  elsif k = 'capital' then
    for r in select p.member_id, p.shares, coalesce(b.is_bot, false) as bot from public.venture_partners p left join public.profiles b on b.id = p.member_id
              where p.venture_id = v.id and p.member_id <> v.chair_id loop
      part := round(amt * r.shares / tot, 2);
      continue when part <= 0 or r.bot;
      continue when part > private.wallet_in(r.member_id, v.currency) * private.pm_num('venture.call_cap_share');
      perform private.settle(r.member_id, -part, v.currency, 'venture_capital_call', v.id::text, 'Capital call: ' || v.name, jsonb_build_object('ventureID', v.id));
      paid := paid + part;
    end loop;
    if paid > 0 then
      perform private.settle(v.chair_id, paid, v.currency, 'venture_capital', v.id::text, 'Capital called from partners', jsonb_build_object('ventureID', v.id, 'companyKey', v.company_key));
    end if;
  elsif k = 'dissolve' then
    val := greatest(v.value, 0);
    scale := private.jv_scale(v.chair_id, val * (tot - (select shares from public.venture_partners where venture_id = v.id and member_id = v.chair_id)) / tot, v.currency);
    for r in select member_id, shares from public.venture_partners where venture_id = v.id and member_id <> v.chair_id loop
      part := floor(val * r.shares / tot * scale * 100) / 100;
      perform private.settle(r.member_id, part, v.currency, 'venture_dissolved', v.id::text, 'Joint venture closed: ' || v.name, jsonb_build_object('ventureID', v.id));
      paid := paid + part;
    end loop;
    if paid > 0 then
      perform private.settle(v.chair_id, -paid, v.currency, 'venture_company_payout', v.id::text, 'Closing payout to partners', jsonb_build_object('ventureID', v.id, 'companyKey', v.company_key));
    end if;
    update public.ventures set dissolved_at = now() where id = v.id;
  elsif k = 'partner' then
    pid := (it.params ->> 'invitee')::uuid;
    begin
      perform private.jv_invite_check(v, v.chair_id, pid, (it.params ->> 'pct')::numeric, (it.params ->> 'price')::numeric);
      insert into public.venture_invites (venture_id, invitee_id, pct, price, fair)
        values (v.id, pid, (it.params ->> 'pct')::numeric, round((it.params ->> 'price')::numeric, 2), round(private.jv_fair_price(v.value, (it.params ->> 'pct')::numeric), 2));
    exception when others then null;
    end;
  else
    perform private.jv_apply_change(v.id, k, it.params);
  end if;
end $$;

create or replace function public.create_venture(p_company_key text, p_name text, p_value numeric, p_currency text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v public.ventures; val numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_value is null or p_value < 0 or p_currency is null or not private.fx_known(p_currency) then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if (select count(*) from public.ventures where chair_id = uid and dissolved_at is null) >= private.pm_num('venture.max_per_chair') then raise exception 'too_many_ventures' using errcode = 'P0001'; end if;
  val := round(least(p_value, private.jv_const('start_cap_nok') / private.market_fx(p_currency), private.server_nw_in(uid, p_currency) * private.pm_num('value.nw_multiple')), 2);
  insert into public.ventures (chair_id, company_key, name, currency, value) values (uid, p_company_key, p_name, p_currency, val) returning * into v;
  insert into public.venture_partners (venture_id, member_id, shares) values (v.id, uid, v.total_shares);
  return private.jv_json(v, uid);
end $$;

create or replace function public.report_venture_value(p_venture uuid, p_value numeric)
 returns numeric language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); v public.ventures; lo numeric; hi numeric; base numeric; val numeric;
begin
  if p_value is null or p_value < 0 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  select * into v from public.ventures where id = p_venture and chair_id = uid and dissolved_at is null for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.venture_value_log where venture_id = v.id and at > now() - private.game_days(1)) then return v.value; end if;
  if exists (select 1 from public.venture_items i join public.venture_meetings m on m.id = i.meeting_id
              where m.venture_id = v.id and m.closed_at is null and i.outcome is null and i.kind::text in ('dividend', 'capital', 'dissolve')) then
    return v.value;
  end if;
  if v.value <= 0 then
    val := least(p_value, private.jv_const('start_cap_nok') / private.market_fx(v.currency));
  else
    lo := v.value * (1 - private.jv_const('value_step'));
    hi := v.value * (1 + private.jv_const('value_step'));
    select min(value) into base from public.venture_value_log where venture_id = v.id and at > now() - private.weeks(7) and value > 0;
    hi := least(hi, greatest(coalesce(base, v.value) * private.jv_const('value_growth_week'), v.value));
    val := least(greatest(p_value, lo), hi);
  end if;
  val := round(least(val, greatest(private.server_nw_in(uid, v.currency) * private.pm_num('value.nw_multiple'), 0)), 2);
  update public.ventures set value = val where id = v.id;
  insert into public.venture_value_log (venture_id, value, asked) values (v.id, val, round(least(p_value, 1e15), 2));
  return val;
end $$;

create function private.cs_stage_approval(s public.startups) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(i.amount) filter (where coalesce(v.approve, false) or pr.is_bot or private.is_computer(i.investor_id)), 0) / nullif(sum(i.amount), 0)
    from public.startup_investments i join public.profiles pr on pr.id = i.investor_id
    left join public.startup_milestone_votes v on v.startup_id = i.startup_id and v.stage = i.stage and v.investor_id = i.investor_id
   where i.startup_id = s.id and i.stage = s.milestones and not i.refunded and not i.released;
$$;

create function public.vote_startup_milestone(p_startup uuid, p_approve boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.startups;
begin
  if p_approve is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into s from public.startups where id = p_startup for update;
  if not found or s.status not in ('raising', 'live') then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.startup_investments i where i.startup_id = s.id and i.investor_id = uid and i.stage = s.milestones and not i.refunded and not i.released) then
    raise exception 'not_an_investor' using errcode = 'P0001';
  end if;
  insert into public.startup_milestone_votes (startup_id, stage, investor_id, approve) values (s.id, s.milestones, uid, p_approve)
    on conflict (startup_id, stage, investor_id) do update set approve = excluded.approve, created_at = now();
  return jsonb_build_object('approval', coalesce(private.cs_stage_approval(s), 0));
end $$;

revoke all on function public.vote_startup_milestone(uuid, boolean) from public, anon;
grant execute on function public.vote_startup_milestone(uuid, boolean) to authenticated;

create or replace function public.report_startup_progress(p_startup uuid, p_milestones integer, p_assets numeric, p_weekly_profit numeric default null)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.startups;
begin
  perform private.supply_limit(uid, 'startup_progress', 300);
  select * into s from public.startups where id = p_startup and founder_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if s.status not in ('raising', 'live') then raise exception 'not_open' using errcode = 'P0001'; end if;
  if p_milestones is null or p_milestones < 0 or p_milestones > 3 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_assets is null or p_assets < 0 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_milestones > s.milestones and now() - s.stage_opened_at >= private.weeks(2) then
    if private.cs_stage_approval(s) <= private.pm_num('startup.vote_share') then raise exception 'awaiting_backers' using errcode = 'P0001'; end if;
    perform private.cs_release(s);
    select * into s from public.startups where id = s.id;
  end if;
  update public.startups set assets = least(p_assets, plan_cost * 3, greatest(assets, private.server_nw_in(uid, s.currency))),
      weekly_profit = case when p_weekly_profit is null then weekly_profit
                           else (weekly_profit || greatest(-plan_cost, least(plan_cost, p_weekly_profit)))[greatest(1, cardinality(weekly_profit) + 1 - 12):] end
    where id = s.id returning * into s;
  return private.cs_json(s, uid);
end $$;

create or replace function public.share_progress(p_level integer default null, p_badges text[] default null, p_game_week integer default null, p_trades_completed integer default null, p_companies jsonb default null)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user(); c jsonb; b text; cur public.profiles; behind boolean;
begin
  select * into cur from public.profiles where id = uid and deleted_at is null for update;
  if not found then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if p_level is not null and p_level not between 0 and 1000 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_game_week is not null and p_game_week < 0 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_trades_completed is not null and p_trades_completed < 0 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
  if p_badges is not null then
    if cardinality(p_badges) > 64 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
    foreach b in array p_badges loop
      if b is null or char_length(b) not between 1 and 40 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
    end loop;
  end if;
  if p_companies is not null then
    if jsonb_typeof(p_companies) <> 'array' or jsonb_array_length(p_companies) > 50 then raise exception 'invalid_progress' using errcode = 'P0001'; end if;
    for c in select * from jsonb_array_elements(p_companies) loop
      if coalesce(c->>'id', '') = '' or coalesce(c->>'name', '') = ''
         or not ((c->>'health') = any (enum_range(null::public.company_health)::text[]))
         or coalesce(c->>'priceLevel', '0') !~ '^-?[01]$' or coalesce(c->>'staff', '0') !~ '^[0-9]{1,5}$' then
        raise exception 'invalid_progress' using errcode = 'P0001';
      end if;
    end loop;
  end if;
  behind := p_game_week is not null and p_game_week < cur.game_week;
  update public.profiles set
      level = private.server_level(uid),
      badges = case when p_badges is null then badges else array(select distinct x from unnest(badges || p_badges) x order by x limit 64) end,
      game_week = case when p_game_week is not null and p_game_week - game_week <= private.pm_num('week.max_jump') then greatest(game_week, p_game_week) else game_week end,
      trades_completed = private.server_trade_count(uid)
   where id = uid;
  if p_companies is not null and not behind then
    delete from public.companies_public where owner_id = uid;
    insert into public.companies_public (owner_id, company_key, name, trade, city, country, health, price_level, staff)
      select uid, e->>'id', e->>'name', coalesce(e->>'trade', ''), coalesce(e->>'city', ''), coalesce(e->>'countryCode', 'US'),
             (e->>'health')::public.company_health, coalesce((e->>'priceLevel')::smallint, 0), coalesce((e->>'staff')::int, 0)
        from jsonb_array_elements(p_companies) e;
  end if;
  return private.profile_json(uid, uid);
end $$;

create or replace function public.publish_leaderboard(p_net_worth numeric, p_trading_result numeric, p_game_week integer) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prior public.leaderboard_entries; me public.profiles; cur text; nw numeric; funding numeric; wk int;
begin
  perform private.require_free(uid, 'trade');
  if p_net_worth is null or p_trading_result is null or p_game_week is null
     or p_net_worth not between -1000000000000 and 10000000000000 or p_trading_result not between -1000000000000 and 1000000000000
     or p_game_week not between 0 and 100000 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  select * into me from public.profiles where id = uid;
  select * into prior from public.leaderboard_entries where user_id = uid;
  if found and now() - prior.updated_at < interval '30 seconds' then return jsonb_build_object('accepted', false, 'reason', 'too_soon'); end if;
  cur := private.country_currency(me.country_code);
  nw := round(private.server_net_worth_nok(uid) / private.market_fx(cur), 2);
  select coalesce(sum(e.delta * private.market_fx(m.currency)), 0) into funding from public.money_entries e join public.money_accounts m on m.id = e.account_id
   where m.owner_kind = 'player' and m.owner_id = uid and e.kind in ('wallet_deposit', 'wallet_withdraw');
  wk := least(greatest(coalesce(prior.game_week, 0), p_game_week), coalesce(prior.game_week, 0) + private.pm_num('week.max_jump')::int);
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week, anchor_week, anchor_worth)
    values (uid, nw, round(nw - funding / private.market_fx(cur), 2), wk, null, null)
    on conflict (user_id) do update set net_worth = excluded.net_worth, trading_result = excluded.trading_result,
      game_week = greatest(public.leaderboard_entries.game_week, excluded.game_week), anchor_week = null, anchor_worth = null, updated_at = now();
  return jsonb_build_object('accepted', true, 'netWorth', nw);
end $$;

create or replace function public.update_my_profile(p_display_name text default null, p_avatar_colour integer default null, p_country_code text default null, p_privacy privacy_level default null, p_avatar_icon text default null, p_avatar_look text default null)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_user();
begin
  if not exists (select 1 from public.profiles where id = uid and deleted_at is null) then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if p_country_code is not null and upper(p_country_code) <> (select country_code from public.profiles where id = uid) then
    if (select country_changed_at from public.profiles where id = uid) > now() - make_interval(days => private.pm_num('country.cooldown_days')::int) then
      raise exception 'country_cooldown' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.exchange_orders where trader_id = uid and status = 'open') or exists (select 1 from public.company_offers where buyer_id = uid and status = 'pending')
       or exists (select 1 from public.player_market_listings where seller_id = uid and status = 'live') then
      raise exception 'country_locked' using errcode = 'P0001';
    end if;
    update public.profiles set country_changed_at = now() where id = uid;
  end if;
  update public.profiles set
      avatar_colour = coalesce(p_avatar_colour, avatar_colour),
      country_code = coalesce(upper(p_country_code), country_code),
      privacy = coalesce(p_privacy, privacy),
      avatar_icon = case when p_avatar_icon is null then avatar_icon when p_avatar_icon = '' then null else p_avatar_icon end,
      avatar_look = case when p_avatar_look is null then avatar_look when p_avatar_look = '' then null else p_avatar_look end
   where id = uid and deleted_at is null;
  return private.profile_json(uid, uid);
end $$;

create or replace function public.reverse_company_purchase(p_offer uuid)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; tax numeric; bcc text;
begin
  select * into o from public.company_offers where id = p_offer and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.reversed_at is not null then return jsonb_build_object('status', 'reversed', 'repeated', true); end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if o.status <> 'accepted' or o.answered_at < now() - interval '1 day' then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  if exists (select 1 from public.settlements where recipient_id = uid and ref = o.id::text and kind in ('company_purchase', 'company_stake_purchase') and claimed_at is not null) then raise exception 'already_delivered' using errcode = 'P0001'; end if;
  if exists (select 1 from public.company_offers where buyer_id = uid and reversed_at > now() - interval '30 days') then raise exception 'reversal_limit' using errcode = 'P0001'; end if;
  select country_code into bcc from public.profiles where id = uid;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  update public.company_offers set reversed_at = now() where id = o.id;
  perform private.settle(uid, o.price + tax, l.currency, 'company_refund', o.id::text, 'Refund: ' || l.company_name || ' could not be handed over',
    jsonb_build_object('offerID', o.id, 'name', l.company_name));
  perform private.settle(l.owner_id, -o.price, l.currency, 'company_sale_reversed', o.id::text, 'Sale of ' || l.company_name || ' undone: the buyer could not take it over',
    jsonb_build_object('offerID', o.id, 'name', l.company_name, 'listingKey', l.company_key, 'snapshot', l.snapshot));
  perform private.treasury_post(bcc, -tax, 'company_transfer_tax_refund', l.id::text);
  return jsonb_build_object('status', 'reversed', 'repeated', false);
end $$;

create or replace function public.publish_company_listing(p_company_key text, p_name text, p_trade text, p_country text, p_currency text, p_value numeric, p_ask numeric, p_days integer, p_snapshot jsonb, p_share numeric)
 returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); old public.company_listings;
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_name is null or char_length(btrim(p_name)) not between 1 and 60
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$' or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_value is null or p_value <= 0 or p_value > 1000000000 or p_ask is null or p_ask <= 0 or p_ask > 1250000000 or p_days is null or p_days not between 1 and 30
     or p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or char_length(p_snapshot::text) > 4000 or p_share is null or p_share <= 0 or p_share > 1 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  if p_ask < p_value * private.rule_num('band.startup_low') - 0.005 or p_ask > p_value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  if p_value > private.server_nw_in(uid, p_currency) * private.pm_num('value.nw_multiple') then raise exception 'value_not_backed' using errcode = 'P0001'; end if;
  select * into old from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if found then
    if old.status = 'sold' and old.share >= 1 then return; end if;
    if old.status = 'open' and now() - old.value_reported_at < interval '1 day' and old.value <> round(p_value, 2)
       and (p_value > old.value * 1.25 or p_value < old.value * 0.75) then
      raise exception 'value_jump' using errcode = 'P0001';
    end if;
  elsif (select count(*) from public.company_listings where owner_id = uid and status = 'open') >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  insert into public.company_listings (owner_id, company_key, company_name, trade, country, currency, value, ask, snapshot, expires_at, share)
    values (uid, p_company_key, btrim(p_name), p_trade, coalesce(p_country, ''), p_currency, round(p_value, 2), round(p_ask, 2), p_snapshot,
            now() + make_interval(days => p_days), round(p_share, 4))
  on conflict (owner_id, company_key) do update set company_name = excluded.company_name, trade = excluded.trade, country = excluded.country, currency = excluded.currency,
    value = excluded.value, value_reported_at = case when public.company_listings.value = excluded.value and public.company_listings.status = 'open'
                                                      then public.company_listings.value_reported_at else now() end,
    ask = excluded.ask, snapshot = excluded.snapshot, status = 'open', expires_at = excluded.expires_at, share = excluded.share, sold_at = null, sold_seen_at = null,
    updated_at = now()
    where public.company_listings.status <> 'sold' or public.company_listings.share < 1;
end $$;

create or replace function public.list_on_exchange(p_company_key text, p_name text, p_value numeric, p_currency text)
 returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.exchange_listings; sc numeric := private.currency_scale(p_currency); fee numeric; cc text;
begin
  perform private.require_free(uid, 'trade');
  if p_value is null or p_value < 30000000 * sc then raise exception 'too_small' using errcode = 'P0001'; end if;
  if p_value > private.server_nw_in(uid, p_currency) * private.pm_num('value.nw_multiple') then raise exception 'value_not_backed' using errcode = 'P0001'; end if;
  if exists (select 1 from public.exchange_listings where owner_id = uid and company_key = p_company_key and delisted_at is null) then raise exception 'already_listed' using errcode = 'P0001'; end if;
  insert into public.exchange_listings (owner_id, company_key, name, currency, value) values (uid, p_company_key, p_name, p_currency, round(p_value, 2)) returning * into l;
  insert into public.exchange_holdings (listing_id, owner_id, shares, cost) values (l.id, uid, l.total_shares, 0);
  fee := round(1500000 * sc, 2);
  perform private.settle(uid, -fee, p_currency, 'exchange_listing_fee', l.id::text, 'Stock exchange listing: ' || p_name, jsonb_build_object('listingID', l.id, 'companyKey', p_company_key));
  select country_code into cc from public.profiles where id = uid;
  perform private.treasury_post(cc, fee, 'exchange_listing_fee', l.id::text);
  return jsonb_build_object('id', l.id, 'totalShares', l.total_shares, 'navPerShare', private.exchange_nav(l));
end $$;

create or replace function public.report_exchange_value(p_listing uuid, p_value numeric)
 returns numeric language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.exchange_listings; floor_value numeric;
begin
  select * into l from public.exchange_listings where id = p_listing and owner_id = uid and delisted_at is null for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_value is null or p_value <= 0 then raise exception 'invalid_value' using errcode = 'P0001'; end if;
  if now() - l.value_reported_at < private.game_days(1) then raise exception 'too_soon' using errcode = 'P0001'; end if;
  if p_value > l.value * (1 + private.exchange_const('value_step')) or p_value < l.value * (1 - private.exchange_const('value_step')) then raise exception 'value_jump' using errcode = 'P0001'; end if;
  select min(value) into floor_value from public.exchange_value_log where listing_id = l.id and at > now() - private.weeks(7);
  if p_value > coalesce(floor_value, l.value) * private.exchange_const('value_growth_week') then raise exception 'value_jump' using errcode = 'P0001'; end if;
  if p_value > private.server_nw_in(uid, l.currency) * private.pm_num('value.nw_multiple') then raise exception 'value_not_backed' using errcode = 'P0001'; end if;
  update public.exchange_listings set value = round(p_value, 2), value_reported_at = now() where id = l.id;
  insert into public.exchange_value_log (listing_id, value) values (l.id, round(p_value, 2));
  return private.exchange_nav(l) * p_value / l.value;
end $$;

revoke all on function private.wallet_in(uuid, text), private.wallet_can_pay(uuid, numeric, text), private.server_nw_in(uuid, text), private.jv_scale(uuid, numeric, text),
  private.cs_stage_approval(public.startups) from public, anon, authenticated;
