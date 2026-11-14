-- Auctions between players open to the app. The server holds the piece while it is on sale and is the only judge of bids.
--
-- What can be sold: a numbered piece in the server cabinet (artifact, profile card, company card) that may also be gifted:
-- not bought for gold (origin 'bought'), not brought over late from a phone (source 'import_late'), and not bound in the
-- catalogue (store_items.bound). Clothing and other looks are not pieces, carry no number and stay with the account.
-- Prices are in game money (the game's own unit, one Norwegian krone at par); each player is paid or charged in the
-- currency of their country through private.settle, so money only moves through settlements.
-- A bid is a promise: it must fit in the cash the app reports minus the bidder's other leading bids, nothing moves while
-- it leads, and only the winner pays when the auction ends. Being outbid releases the promise at once.
-- No price or bid may be above three times the piece's market value. A bid in the last two minutes adds fifteen seconds,
-- at most twelve times. A sale costs the seller 10%, which leaves the game. Linked accounts never trade with each other.
-- World collectors (computer-run players) list look-alike pieces when few are on sale and sometimes bid, never above the
-- piece's market value, so a sale to them never pays more than the market would.

-- ---------------------------------------------------------------------------------------------------------------------
-- Tables

alter table public.auctions drop constraint if exists auctions_def_id_serial_fkey;
drop index if exists public.auctions_piece_live;
alter table public.auctions
  add column if not exists buy_now bigint,
  add column if not exists origin text not null default 'found',
  add column if not exists source text not null default 'box',
  add column if not exists cabinet boolean not null default false,
  add column if not exists closed_at timestamptz;
alter table public.auctions drop constraint if exists auctions_buy_now_rules;
alter table public.auctions add constraint auctions_buy_now_rules check (buy_now is null or (buy_now > start_price and buy_now >= coalesce(reserve, 0)));
comment on column public.auctions.cabinet is 'True when the piece came out of store_cabinet and goes back there; older rows used artifact_pieces.';
create unique index if not exists auctions_seller_piece_live on public.auctions (seller_id, def_id, serial) where status = 'live';
create index if not exists auctions_seller on public.auctions (seller_id, status);
alter table public.auction_bids add column if not exists buy_now boolean not null default false;
create index if not exists auction_bids_bidder on public.auction_bids (bidder_id, auction_id);

alter table public.bots add column if not exists collector boolean not null default false;

create table if not exists private.auction_ticks (key text primary key, at timestamptz not null);
revoke all on private.auction_ticks from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------------
-- Old calls on the retired artifact_pieces cabinet

drop function if exists public.list_artifact(text, int, bigint, bigint, int, text);
drop function if exists public.place_bid(uuid, bigint);
drop function if exists public.cancel_auction(uuid);
drop function if exists private.auction_close(public.auctions);
drop function if exists private.auction_json(public.auctions, uuid);
drop function if exists private.auction_ceiling(text, text);
drop function if exists private.bid_headroom(uuid, text);
drop function if exists private.auction_min_start(text);

-- ---------------------------------------------------------------------------------------------------------------------
-- Rules

-- Market value of a piece in game money, by rarity (the gold value of the rarity at the game's gold rate).
create or replace function private.auction_value(def text) returns bigint language sql stable security definer set search_path = '' as $$
  select case i.rarity when 'rare' then 6000 when 'epic' then 20000 when 'legendary' then 75000 else 2000 end::bigint
    from private.store_items i where i.id = def;
$$;

create or replace function private.auction_max(def text) returns bigint language sql stable security definer set search_path = '' as $$
  select private.auction_value(def) * 3;
$$;

-- The smallest raise the server takes; the app asks for a larger, rounder step.
create or replace function private.auction_raise(price bigint) returns bigint language sql immutable as $$
  select greatest(1, ceil(price * 0.01))::bigint;
$$;

-- The app's bid step (1, 2 or 5 of a power of ten near 5% of the price), used by world bidders so they look like players.
create or replace function private.auction_step(price bigint) returns bigint language plpgsql immutable as $$
declare raw bigint := greatest(1, price / 20); step bigint := 1; lead bigint;
begin
  while step * 10 <= raw loop step := step * 10; end loop;
  lead := raw / step;
  return (case when lead >= 5 then 5 when lead >= 2 then 2 else 1 end) * step;
end $$;

-- Two significant digits, rounded down, as the app shows suggested prices.
create or replace function private.auction_tidy(v double precision) returns bigint language plpgsql immutable as $$
declare n bigint := greatest(1, round(v)::bigint); step bigint := 1;
begin
  while step * 100 <= n loop step := step * 10; end loop;
  return greatest(1, n / step * step);
end $$;

-- A country's currency and how much game money one unit of it is worth (the game's base rates).
create or replace function private.auction_fx(cc text) returns table (currency text, fx numeric) language sql immutable as $$
  select coalesce(x.cur, 'NOK'), coalesce(x.fx, 1)
    from (select 1) one
    left join (values ('NO', 'NOK', 1.0), ('SE', 'SEK', 1.0190476), ('PL', 'PLN', 2.675), ('LT', 'EUR', 11.6304348), ('DE', 'EUR', 11.6304348),
                      ('UK', 'GBP', 13.5443038), ('GB', 'GBP', 13.5443038), ('FR', 'EUR', 11.6304348), ('ES', 'EUR', 11.6304348),
                      ('NL', 'EUR', 11.6304348), ('US', 'USD', 10.7), ('CA', 'CAD', 7.6428571), ('AU', 'AUD', 7.1333333), ('JP', 'JPY', 0.0713333),
                      ('KR', 'KRW', 0.0076429), ('BR', 'BRL', 1.8448276), ('CH', 'CHF', 13.4), ('MX', 'MXN', 0.578), ('AE', 'AED', 2.9135),
                      ('IT', 'EUR', 11.6304348), ('DK', 'DKK', 1.562), ('FI', 'EUR', 11.6304348), ('IE', 'EUR', 11.6304348), ('SG', 'SGD', 8.29))
           as x(cc, cur, fx) on x.cc = $1;
$$;

-- Pays or charges an amount of game money in the player's own currency.
create or replace function private.auction_pay(uid uuid, gm bigint, k text, ref text, label text, meta jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare c text; f numeric;
begin
  select x.currency, x.fx into c, f from public.profiles p cross join lateral private.auction_fx(p.country_code) x where p.id = uid;
  if c is null then return; end if;
  perform private.settle(uid, round(gm / f, 2), c, k, ref, label, meta || jsonb_build_object('gameMoney', gm));
end $$;

create or replace function private.auction_item_name(def text) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select name from public.artifact_defs where id = def), 'A collector''s piece');
$$;

create or replace function private.auction_is_bot(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select is_bot from public.profiles where id = uid), false);
$$;

-- The leading bid: the latest one by an account that still exists.
create or replace function private.auction_lead(aid uuid) returns public.auction_bids language sql stable security definer set search_path = '' as $$
  select b.* from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.deleted_at is null
   where b.auction_id = aid order by b.id desc limit 1;
$$;

create or replace function private.auction_minimum(a public.auctions) returns bigint language plpgsql stable security definer set search_path = '' as $$
declare lead public.auction_bids := private.auction_lead(a.id);
begin
  return case when lead.id is null then a.start_price else lead.amount + private.auction_raise(lead.amount) end;
end $$;

-- Auctions are a level 8 feature in the game; administrators pass.
create or replace function private.auction_gate(uid uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce((select level from public.profiles where id = uid), 0) < 8 and not private.is_admin(uid) then
    raise exception 'auction_level' using errcode = 'P0001';
  end if;
end $$;

-- Cash a bidder has promised on other auctions they lead.
create or replace function private.auction_committed(uid uuid, skip uuid) returns table (total bigint, n int) language sql stable security definer set search_path = '' as $$
  select coalesce(sum(l.amount), 0)::bigint, count(*)::int
    from public.auctions a cross join lateral private.auction_lead(a.id) l
   where a.status = 'live' and a.id is distinct from skip and l.bidder_id = uid
     and exists (select 1 from public.auction_bids b where b.auction_id = a.id and b.bidder_id = uid);
$$;

-- ---------------------------------------------------------------------------------------------------------------------
-- Ending an auction: the piece goes to the winner and the seller is paid less the fee, or the piece goes back. Runs once.

create or replace function private.auction_finish(aid uuid) returns void language plpgsql security definer set search_path = '' as $$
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
  if lead.id is not null and (a.reserve is null or lead.amount >= a.reserve) and not private.linked(a.seller_id, lead.bidder_id) then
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

-- ---------------------------------------------------------------------------------------------------------------------
-- World collectors

-- A collector the world runs, named like a player of a country (as the supplier owners of 0031).
create or replace function private.auction_collector_new(cc text) returns uuid language plpgsql security definer set search_path = '' as $$
declare pl record; uid uuid := gen_random_uuid(); nm text; k int := 0; s int; days int;
begin
  select * into pl from private.supply_places() sp where sp.country = cc;
  if not found or cardinality(pl.first_names) = 0 or cardinality(pl.last_names) = 0 then return null; end if;
  select coalesce(max(b.slot), 4999) + 1 into s from public.bots b where b.slot >= 5000;
  loop
    nm := private.bot_handle(pl.first_names[1 + abs(hashtext('af' || s || ':' || k)) % cardinality(pl.first_names)],
                             pl.last_names[1 + abs(hashtext('al' || s || ':' || k)) % cardinality(pl.last_names)], 'a' || s || ':' || k);
    exit when private.bot_name_free(nm);
    k := k + 1;
    if k > 40 then return null; end if;
  end loop;
  days := 40 + abs(hashtext(nm)) % 300;
  insert into auth.users (id, aud, role, banned_until, created_at, updated_at) values (uid, 'authenticated', 'authenticated', 'infinity', now(), now());
  insert into public.profiles (id, display_name, avatar_colour, country_code, level, privacy, game_week, trades_completed, created_at,
                               adult_confirmed, is_bot, last_seen_at)
    values (uid, nm, abs(hashtext(nm)) % 8, cc, 8 + days / 10, 'public', days * 3, days * 2, now() - make_interval(days => days), true, true, now());
  insert into public.bots (user_id, slot, active, supplier, collector) values (uid, s, false, false, true);
  perform private.bot_dress(uid, nm);
  return uid;
end $$;

-- Keeps the auction house from looking empty and gives real listings a believable bid now and then. Runs about once a minute.
create or replace function private.auction_fill() returns int language plpgsql security definer set search_path = '' as $$
declare live int; made int := 0; bids int := 0; cc text; cols uuid[]; seller uuid; who uuid; r public.auctions; lead public.auction_bids;
        rr numeric; rar text; d text; ed int; worth bigint; sp bigint; res bigint; bn bigint; hrs int; started timestamptz; tick int;
        cap numeric; app numeric; p numeric; left_s numeric; amount bigint; real_lead boolean;
begin
  if private.fakes_removed() then
    for r in select a.* from public.auctions a join public.profiles p on p.id = a.seller_id and p.is_bot
              where a.status = 'live' and (private.auction_lead(a.id)).id is null for update of a loop
      update public.auctions set status = 'cancelled', closed_at = now() where id = r.id;
    end loop;
    return 0;
  end if;
  insert into private.auction_ticks as t (key, at) values ('fill', now())
    on conflict (key) do update set at = now() where t.at < now() - interval '50 seconds';
  get diagnostics tick = row_count;
  if tick = 0 then return 0; end if;
  -- Only while real players are about.
  if not exists (select 1 from public.profiles where not is_bot and deleted_at is null and last_seen_at > now() - interval '14 days') then return 0; end if;

  -- Enough collectors to look like a crowd: twelve, from the countries players are in first.
  select coalesce(array_agg(p.id), '{}') into cols from public.bots b join public.profiles p on p.id = b.user_id
   where b.collector and p.deleted_at is null;
  while cardinality(cols) < 12 loop
    select coalesce((select sp.country from public.profiles q join private.supply_places() sp on sp.country = q.country_code
                      where not q.is_bot and q.deleted_at is null order by random() limit 1),
                    (select sp.country from private.supply_places() sp order by random() limit 1)) into cc;
    who := private.auction_collector_new(cc);
    exit when who is null;
    cols := cols || who;
  end loop;
  if cardinality(cols) < 3 then return 0; end if;

  -- Listings: at least nine on sale, three new ones a run at most.
  select count(*) into live from public.auctions where status = 'live' and cabinet and ends_at > now();
  while live < 9 and made < 3 loop
    rr := random();
    rar := case when rr < 0.55 then 'common' when rr < 0.85 then 'rare' when rr < 0.97 then 'epic' else 'legendary' end;
    select i.id into d from private.store_items i where i.rarity = rar and not i.bound and private.theme_live(i.theme) order by random() limit 1;
    exit when d is null;
    ed := private.rarity_edition(rar);
    worth := private.auction_value(d);
    -- A world start price never undercuts the quick sale, so buying from the world and selling at once never pays.
    sp := private.auction_tidy(worth * (0.9 + random() * 0.3));
    res := case when random() < 0.3 then greatest(sp, private.auction_tidy(least(worth * 2, sp * (1.1 + random() * 0.5)))) end;
    bn := case when random() < 0.3 then least(worth * 3, greatest(private.auction_tidy(least(worth * 3, sp * (1.6 + random() * 1.4))), coalesce(res, 0) + 1, sp + 1)) end;
    hrs := (array[1, 6, 24])[1 + floor(random() * 3)::int];
    started := now() - make_interval(secs => hrs * 3600 * case when live < 5 then random() * 0.6 else random() * 0.1 end);
    if started + make_interval(hours => hrs) < now() + interval '5 minutes' then started := now(); end if;
    seller := cols[1 + floor(random() * cardinality(cols))::int];
    insert into public.auctions (def_id, serial, seller_id, start_price, reserve, buy_now, starts_at, ends_at, duration_hours, currency, cabinet, origin, source)
      values (d, 1 + floor(random() * ed)::int, seller, sp, res, bn, started, started + make_interval(hours => hrs), hrs, 'NOK', true, 'found', 'world')
      on conflict do nothing;
    made := made + 1;
    live := live + 1;
  end loop;

  -- Bids: each live auction may draw one bid a run, more often near the end and when a real player leads. A collector
  -- values a piece at 75 to 100% of its market value and never bids above that.
  for r in select * from public.auctions where status = 'live' and cabinet and ends_at > now() order by ends_at limit 200 for update skip locked loop
    lead := private.auction_lead(r.id);
    worth := private.auction_value(r.def_id);
    continue when worth is null;
    cap := worth * (0.75 + (abs(hashtext(r.id::text || ':cap')) % 1000) / 4000.0);
    app := 0.4 + (abs(hashtext(r.id::text || ':app')) % 1000) / 1000.0 * 1.2;
    left_s := extract(epoch from r.ends_at - now());
    real_lead := lead.id is not null and not private.auction_is_bot(lead.bidder_id);
    p := 0.04 * app;
    if left_s < 300 then p := p + 0.25 * app; end if;
    if real_lead then p := p + 0.08 * app; end if;
    if lead.id is null and left_s > r.duration_hours * 1800 then p := p * 0.5; end if;
    continue when random() >= p;
    amount := case when lead.id is null then r.start_price else lead.amount + private.auction_step(lead.amount) end;
    if random() < 0.2 then amount := amount + private.auction_step(amount) * (1 + floor(random() * 2)::bigint); end if;
    continue when amount > cap or amount > worth * 3;
    select c into who from unnest(cols) c where c <> r.seller_id and c is distinct from lead.bidder_id and not private.linked(c, r.seller_id)
     order by random() limit 1;
    continue when who is null;
    insert into public.auction_bids (auction_id, bidder_id, amount) values (r.id, who, amount);
    if r.extensions < 12 and r.ends_at - now() <= interval '120 seconds' then
      update public.auctions set ends_at = ends_at + interval '15 seconds', extensions = extensions + 1 where id = r.id;
    end if;
    bids := bids + 1;
  end loop;
  return made + bids;
end $$;

-- The minute job: ends what is due, then lets the world collectors act. A failing fill never stops the closing.
create or replace function private.settle_due_auctions() returns int language plpgsql security definer set search_path = '' as $$
declare aid uuid; n int := 0;
begin
  for aid in select id from public.auctions where status = 'live' and ends_at <= now() order by ends_at limit 500 for update skip locked loop
    perform private.auction_finish(aid);
    n := n + 1;
  end loop;
  begin
    perform private.auction_fill();
  exception when others then
    raise warning 'auction_fill failed: %', sqlerrm;
  end;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- What the app reads

create or replace function private.auction_view(a public.auctions, viewer uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lead public.auction_bids := private.auction_lead(a.id);
begin
  return jsonb_build_object('id', a.id, 'defID', a.def_id, 'serial', a.serial, 'seller', a.seller_id, 'startPrice', a.start_price,
    'reserve', case when a.seller_id = viewer then to_jsonb(a.reserve) else 'null'::jsonb end, 'hasReserve', a.reserve is not null,
    'reserveMet', a.reserve is null or (lead.id is not null and lead.amount >= a.reserve), 'buyNow', a.buy_now,
    'startsAt', extract(epoch from a.starts_at), 'endsAt', extract(epoch from a.ends_at), 'durationHours', a.duration_hours,
    'extensions', a.extensions, 'status', a.status, 'soldFor', a.sold_for, 'minimumBid', private.auction_minimum(a),
    'value', private.auction_value(a.def_id),
    'bids', coalesce((select jsonb_agg(jsonb_build_object('bidder', x.bidder_id, 'amount', x.amount, 'at', extract(epoch from x.placed_at)) order by x.id)
                        from (select b.* from public.auction_bids b join public.profiles p on p.id = b.bidder_id and p.deleted_at is null
                               where b.auction_id = a.id order by b.id desc limit 12) x), '[]'::jsonb));
end $$;

-- Live auctions, the viewer's own from the last two days, names, results not yet shown (shown once) and the store state.
create or replace function private.auction_snapshot(uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare ids uuid[]; notices jsonb;
begin
  select coalesce(array_agg(id), '{}') into ids from (
    (select a.id from public.auctions a join public.profiles s on s.id = a.seller_id and s.deleted_at is null
      where a.status = 'live' and a.cabinet and not private.is_blocked_between(uid, a.seller_id) order by a.ends_at limit 80)
    union
    (select a.id from public.auctions a
      where a.cabinet and a.status <> 'live' and coalesce(a.closed_at, a.ends_at) > now() - interval '2 days'
        and (a.seller_id = uid or exists (select 1 from public.auction_bids b where b.auction_id = a.id and b.bidder_id = uid))
      order by coalesce(a.closed_at, a.ends_at) desc limit 30)) x;
  with n as (update public.auction_notices set seen = true where user_id = uid and not seen returning *)
  select coalesce(jsonb_agg(jsonb_build_object('auctionID', n.auction_id, 'role', n.role, 'status', n.status, 'price', n.price, 'fee', n.fee,
           'completed', to_jsonb(n.completed), 'defID', a.def_id, 'serial', a.serial, 'seller', a.seller_id, 'winner', a.winner_id) order by n.id), '[]'::jsonb)
    into notices from n join public.auctions a on a.id = n.auction_id;
  return jsonb_build_object('now', extract(epoch from now()), 'me', uid,
    'auctions', coalesce((select jsonb_agg(private.auction_view(a, uid) order by a.ends_at) from public.auctions a where a.id = any (ids)), '[]'::jsonb),
    'names', coalesce((select jsonb_object_agg(p.id, p.display_name) from public.profiles p
                        where p.id in (select a.seller_id from public.auctions a where a.id = any (ids)
                                       union select b.bidder_id from public.auction_bids b where b.auction_id = any (ids))), '{}'::jsonb),
    'settled', notices,
    'state', private.store_state_for(uid));
end $$;

create or replace function public.auctions_snapshot() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.settle_due_auctions();
  return private.auction_snapshot(uid);
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- What the app does. Each call carries a request id: a repeated id returns the first answer and changes nothing.

create or replace function public.list_auction(p_def text, p_serial int, p_start bigint, p_reserve bigint, p_buy_now bigint, p_hours int, p_request text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; k public.store_cabinet; top bigint; a public.auctions; out jsonb;
begin
  perform private.require_free(uid, 'trade');
  perform private.auction_gate(uid);
  prev := private.store_request(uid, p_request, 'auction_list', 20, 40);
  if prev is not null then return prev || private.auction_snapshot(uid); end if;
  if p_def is null or p_serial is null or p_start is null or p_hours is null or p_hours not in (1, 6, 24) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  select * into k from public.store_cabinet where user_id = uid and def_id = p_def and serial = p_serial for update;
  if not found then raise exception 'not_yours' using errcode = 'P0001'; end if;
  if k.origin = 'bought' or k.source = 'import_late' or coalesce((select i.bound from private.store_items i where i.id = p_def), true) then
    raise exception 'auction_bound' using errcode = 'P0001';
  end if;
  if (select count(*) from public.auctions where seller_id = uid and status = 'live') >= 10 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  top := private.auction_max(p_def);
  if p_start < 1 then raise exception 'start_price_too_low' using errcode = 'P0001'; end if;
  if p_start > top or coalesce(p_reserve, 0) > top or coalesce(p_buy_now, 0) > top then raise exception 'auction_value' using errcode = 'P0001'; end if;
  if p_reserve is not null and (p_reserve < p_start or p_reserve > p_start * 50) then raise exception 'invalid_reserve' using errcode = 'P0001'; end if;
  if p_buy_now is not null and (p_buy_now <= p_start or p_buy_now < coalesce(p_reserve, 0)) then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  delete from public.store_cabinet where user_id = uid and def_id = p_def and serial = p_serial;
  insert into public.auctions (def_id, serial, seller_id, start_price, reserve, buy_now, ends_at, duration_hours, currency, cabinet, origin, source)
    values (p_def, p_serial, uid, p_start, p_reserve, p_buy_now, now() + make_interval(hours => p_hours), p_hours, 'NOK', true, k.origin, k.source)
    returning * into a;
  out := jsonb_build_object('auctionID', a.id);
  perform private.store_done(uid, p_request, 'auction_list', out);
  return out || private.auction_snapshot(uid);
end $$;

-- Checks shared by a bid and a buy-now; returns the auction locked.
create or replace function private.auction_for_bid(uid uuid, p_auction uuid) returns public.auctions language plpgsql security definer set search_path = '' as $$
declare a public.auctions;
begin
  select * into a from public.auctions where id = p_auction for update;
  if not found or not a.cabinet or private.is_blocked_between(uid, a.seller_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if a.status <> 'live' or a.ends_at <= now() then raise exception 'not_live' using errcode = 'P0001'; end if;
  if a.seller_id = uid then raise exception 'seller_cannot_bid' using errcode = 'P0001'; end if;
  if private.linked(uid, a.seller_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if (select count(*) from public.auction_bids where auction_id = a.id and bidder_id = uid) >= 25 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  return a;
end $$;

-- The cash check: the bid and the bidder's other leading bids must fit in the cash the app reports, at most ten leads at a time.
create or replace function private.auction_cash_check(uid uuid, aid uuid, amount bigint, cash bigint) returns void language plpgsql stable security definer set search_path = '' as $$
declare c record;
begin
  select * into c from private.auction_committed(uid, aid);
  if c.n >= 10 then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  if cash is null or cash < 0 or amount + c.total > cash then raise exception 'auction_cash' using errcode = 'P0001'; end if;
end $$;

create or replace function public.place_bid(p_auction uuid, p_amount bigint, p_cash bigint, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; a public.auctions; lead public.auction_bids; out jsonb;
begin
  perform private.require_free(uid, 'trade');
  perform private.auction_gate(uid);
  prev := private.store_request(uid, p_request, 'auction_bid', 30, 400);
  if prev is not null then return prev || private.auction_snapshot(uid); end if;
  a := private.auction_for_bid(uid, p_auction);
  lead := private.auction_lead(a.id);
  if lead.bidder_id = uid then raise exception 'already_leading' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount < private.auction_minimum(a) then raise exception 'auction_low' using errcode = 'P0001'; end if;
  if p_amount > private.auction_max(a.def_id) then raise exception 'auction_value' using errcode = 'P0001'; end if;
  perform private.auction_cash_check(uid, a.id, p_amount, p_cash);
  insert into public.auction_bids (auction_id, bidder_id, amount) values (a.id, uid, p_amount);
  if a.extensions < 12 and a.ends_at - now() <= interval '120 seconds' then
    update public.auctions set ends_at = ends_at + interval '15 seconds', extensions = extensions + 1 where id = a.id;
  end if;
  out := jsonb_build_object('auctionID', a.id);
  perform private.store_done(uid, p_request, 'auction_bid', out);
  return out || private.auction_snapshot(uid);
end $$;

-- Buying outright at the seller's buy-now price, while no bid has reached it: the auction ends at once.
create or replace function public.buy_now(p_auction uuid, p_cash bigint, p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; a public.auctions; lead public.auction_bids; out jsonb;
begin
  perform private.require_free(uid, 'trade');
  perform private.auction_gate(uid);
  prev := private.store_request(uid, p_request, 'auction_buy', 20, 100);
  if prev is not null then return prev || private.auction_snapshot(uid); end if;
  a := private.auction_for_bid(uid, p_auction);
  lead := private.auction_lead(a.id);
  if lead.bidder_id = uid then raise exception 'already_leading' using errcode = 'P0001'; end if;
  if a.buy_now is null or (lead.id is not null and lead.amount >= a.buy_now) then raise exception 'auction_no_buy_now' using errcode = 'P0001'; end if;
  perform private.auction_cash_check(uid, a.id, a.buy_now, p_cash);
  insert into public.auction_bids (auction_id, bidder_id, amount, buy_now) values (a.id, uid, a.buy_now, true);
  update public.auctions set ends_at = now() where id = a.id;
  perform private.auction_finish(a.id);
  out := jsonb_build_object('auctionID', a.id);
  perform private.store_done(uid, p_request, 'auction_buy', out);
  return out || private.auction_snapshot(uid);
end $$;

-- The seller takes a piece back while nobody has bid; it returns to the cabinet as it was.
create or replace function public.cancel_auction(p_auction uuid, p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; a public.auctions; out jsonb;
begin
  prev := private.store_request(uid, p_request, 'auction_cancel', 20, 60);
  if prev is not null then return prev || private.auction_snapshot(uid); end if;
  select * into a from public.auctions where id = p_auction and seller_id = uid and cabinet for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if a.status <> 'live' then raise exception 'not_live' using errcode = 'P0001'; end if;
  if (private.auction_lead(a.id)).id is not null then raise exception 'has_bids' using errcode = 'P0001'; end if;
  update public.auctions set status = 'cancelled', closed_at = now() where id = a.id;
  perform private.cabinet_add(uid, a.def_id, a.serial, a.origin, a.source);
  out := jsonb_build_object('auctionID', a.id);
  perform private.store_done(uid, p_request, 'auction_cancel', out);
  return out || private.auction_snapshot(uid);
end $$;

-- ---------------------------------------------------------------------------------------------------------------------
-- News and pushes

create or replace function private.activity_auction() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'sold' and old.status = 'live' and not private.auction_is_bot(new.seller_id) then
    perform private.log_activity(new.seller_id, 'auctionSold', null, private.auction_item_name(new.def_id), 'auction:' || new.id);
  end if;
  return new;
end $$;

create or replace function private.push_on_auction_notice() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.role = 'winner' and new.status = 'sold' then
    perform private.queue_push(new.user_id, 'auction', 'You won the auction', 'The piece is in your cabinet.');
  elsif new.role = 'seller' and new.status = 'sold' then
    perform private.queue_push(new.user_id, 'auction', 'Your piece sold', 'The money, less the fee, is paid into your game.');
  elsif new.role = 'seller' and new.status = 'unsold' then
    perform private.queue_push(new.user_id, 'auction', 'Your auction ended', 'It did not sell, so the piece is back in your cabinet.');
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------------------------------------------------------

revoke execute on all functions in schema public from public, anon;
grant execute on function public.auctions_snapshot(), public.list_auction(text, int, bigint, bigint, bigint, int, text),
  public.place_bid(uuid, bigint, bigint, text), public.buy_now(uuid, bigint, text), public.cancel_auction(uuid, text) to authenticated;
