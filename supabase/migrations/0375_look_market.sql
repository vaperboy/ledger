insert into public.player_market_rules (key, value, minimum, maximum) values
  ('look.fee', 0.05, 0, 0.25),
  ('look.days', 14, 1, 60),
  ('look.max_live', 20, 1, 200),
  ('look.hold_days', 7, 0, 90),
  ('look.min_age_days', 7, 0, 365),
  ('look.pair_days', 30, 0, 365),
  ('look.pair_max', 3, 1, 100),
  ('look.price_days', 30, 1, 365),
  ('look.reference_low', 0.25, 0.05, 1),
  ('look.reference_high', 5, 1, 50),
  ('look.admins', 0, 0, 1)
on conflict (key) do nothing;

create table private.look_trade_sources (source text primary key);
insert into private.look_trade_sources (source) values ('store'), ('box'), ('event');
create table private.look_trade_kinds (kind text primary key);
insert into private.look_trade_kinds (kind) values
  ('outfit'), ('hair'), ('backdrop'), ('richListFlair'), ('tradePlate'), ('bankCard'), ('screenBackground'), ('buildingStyle');
alter table private.look_trade_sources enable row level security;
alter table private.look_trade_kinds enable row level security;

create table public.look_listings (
  id uuid primary key default gen_random_uuid(),
  look_id text not null,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  method text not null check (method in ('price', 'auction')),
  price int not null check (price > 0),
  status text not null default 'live' check (status in ('live', 'sold', 'unsold', 'cancelled')),
  created_at timestamptz not null default now(),
  ends_at timestamptz not null,
  extensions int not null default 0 check (extensions between 0 and 12),
  leader_id uuid references public.profiles (id) on delete set null,
  top_bid int check (top_bid > 0),
  buyer_id uuid references public.profiles (id) on delete set null,
  sold_for int check (sold_for > 0),
  fee int not null default 0 check (fee >= 0),
  closed_at timestamptz
);
create unique index look_listings_one_live on public.look_listings (seller_id, look_id) where status = 'live';
create index look_listings_live on public.look_listings (ends_at) where status = 'live';
create index look_listings_seller on public.look_listings (seller_id, status);
create index look_listings_leader on public.look_listings (leader_id) where leader_id is not null;
create index look_listings_buyer on public.look_listings (buyer_id) where buyer_id is not null;
alter table public.look_listings enable row level security;
revoke all on public.look_listings from anon, authenticated;

create table private.look_bids (
  id bigint generated always as identity primary key,
  listing_id uuid not null references public.look_listings (id) on delete cascade,
  bidder_id uuid not null references public.profiles (id) on delete cascade,
  amount int not null check (amount > 0),
  at timestamptz not null default now()
);
create index look_bids_listing on private.look_bids (listing_id, id desc);
create index look_bids_bidder on private.look_bids (bidder_id, listing_id);
alter table private.look_bids enable row level security;

create table private.look_sales (
  id bigint generated always as identity primary key,
  listing_id uuid references public.look_listings (id) on delete set null,
  look_id text not null,
  seller_id uuid references public.profiles (id) on delete set null,
  buyer_id uuid references public.profiles (id) on delete set null,
  price int not null check (price > 0),
  at timestamptz not null default now()
);
create index look_sales_look on private.look_sales (look_id, at desc);
create index look_sales_seller on private.look_sales (seller_id, at desc);
create index look_sales_buyer on private.look_sales (buyer_id, at desc);
create index look_sales_listing on private.look_sales (listing_id);
alter table private.look_sales enable row level security;

alter table public.cosmetic_grants add column listed uuid references public.look_listings (id) on delete set null;
create index cosmetic_grants_listed on public.cosmetic_grants (listed) where listed is not null;

create function private.look_kind_trades(p_look text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.store_cosmetics c
                   join private.look_trade_sources s on s.source = c.source
                   join private.look_trade_kinds k on k.kind = c.kind
                  where c.id = p_look)
     and not exists (select 1 from private.store_pass_rewards r where r.reward_id = p_look)
     and not exists (select 1 from private.store_club b where b.cosmetic_id = p_look)
     and not exists (select 1 from private.store_retired t where t.id = p_look);
$$;

create function private.look_held_until(g public.cosmetic_grants) returns timestamptz language sql stable security definer set search_path = '' as $$
  select max(t.granted_at) + make_interval(days => private.pm_num('look.hold_days')::int)
    from public.store_transactions t
   where g.source in ('store', 'box') and t.user_id = g.user_id and t.granted_at <= g.granted_at and (t.gold > 0 or t.box_count > 0)
  having max(t.granted_at) + make_interval(days => private.pm_num('look.hold_days')::int) > now();
$$;

create function private.look_free_gold(uid uuid) returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select greatest(0, w.balance - w.held - coalesce((select sum(t.gold) from public.store_transactions t
           where t.user_id = uid and t.revoked_at is null and t.granted_at > now() - make_interval(days => private.pm_num('look.hold_days')::int)), 0))
    from public.gold_wallets w where w.user_id = uid), 0)::int;
$$;

create function private.look_prices(p_look text) returns table (sales int, pairs int, median numeric, low numeric, high numeric, week numeric, before numeric, week_pairs int, before_pairs int)
language sql stable security definer set search_path = '' as $$
  with fair as (
    select s.price, s.at, coalesce(b.link_key::text, s.buyer_id::text) as buyer, coalesce(v.link_key::text, s.seller_id::text) as seller
      from private.look_sales s join public.profiles b on b.id = s.buyer_id join public.profiles v on v.id = s.seller_id
     where s.look_id = p_look and s.at > now() - make_interval(days => private.pm_num('look.price_days')::int)
       and not private.linked(s.seller_id, s.buyer_id) and not private.same_device(s.seller_id, s.buyer_id)
  ), whole as (
    select percentile_cont(0.5) within group (order by f.price) as m, count(*)::int as n from fair f group by f.buyer, f.seller
  ), recent as (
    select percentile_cont(0.5) within group (order by f.price) as m from fair f where f.at > now() - interval '7 days' group by f.buyer, f.seller
  ), earlier as (
    select percentile_cont(0.5) within group (order by f.price) as m from fair f where f.at <= now() - interval '7 days' group by f.buyer, f.seller
  )
  select coalesce((select sum(n) from whole), 0)::int, (select count(*) from whole)::int,
         (select percentile_cont(0.5) within group (order by m) from whole)::numeric,
         (select percentile_cont(0.1) within group (order by m) from whole)::numeric,
         (select percentile_cont(0.9) within group (order by m) from whole)::numeric,
         (select percentile_cont(0.5) within group (order by m) from recent)::numeric,
         (select percentile_cont(0.5) within group (order by m) from earlier)::numeric,
         (select count(*) from recent)::int, (select count(*) from earlier)::int;
$$;

create function private.look_reference(p_look text) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare base numeric; p record;
begin
  select coalesce(private.cosmetic_price(c.id), private.rarity_price(c.rarity)) into base from private.store_cosmetics c where c.id = p_look;
  if base is null or base <= 0 then raise exception 'unknown_item' using errcode = 'P0001'; end if;
  select * into p from private.look_prices(p_look);
  if p.pairs < private.pm_num('reference.min_pairs') then return base; end if;
  return least(base * private.pm_num('look.reference_high'), greatest(base * private.pm_num('look.reference_low'), p.median));
end $$;

create function private.look_floor(p_look text) returns int language sql stable security definer set search_path = '' as $$
  select greatest(1, ceil(private.look_reference(p_look) * private.pm_num('band.low')))::int;
$$;

create function private.look_ceiling(p_look text) returns int language sql stable security definer set search_path = '' as $$
  select greatest(1, floor(private.look_reference(p_look) * private.pm_num('band.high')))::int;
$$;

create function private.look_fee(price int) returns int language sql stable security definer set search_path = '' as $$
  select least(price, ceil(price * private.pm_num('look.fee')))::int;
$$;

create function public.look_price(p_look text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p record; need int := private.pm_num('reference.min_pairs')::int; ref numeric; enough boolean;
begin
  if p_look is null then raise exception 'unknown_item' using errcode = 'P0001'; end if;
  ref := private.look_reference(p_look);
  select * into p from private.look_prices(p_look);
  enough := p.pairs >= need;
  return jsonb_build_object('look', p_look, 'price', round(ref)::int, 'estimated', not enough, 'sales', p.sales, 'days', private.pm_num('look.price_days')::int,
    'low', case when enough then round(p.low)::int end, 'high', case when enough then round(p.high)::int end,
    'trend', case when p.week_pairs >= need and p.before_pairs >= need and p.before > 0 then round((p.week / p.before - 1) * 100)::int end,
    'floor', private.look_floor(p_look), 'ceiling', private.look_ceiling(p_look), 'feePercent', private.pm_num('look.fee') * 100);
end $$;

create function private.look_gone(uid uuid, p_look text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.look_listings l where l.seller_id = uid and l.look_id = p_look and l.status in ('live', 'sold'))
     and not exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = p_look and g.listed is null);
$$;

create function private.look_undress(uid uuid, p_code text) returns text language plpgsql stable security definer set search_path = '' as $$
declare parts text[]; body text[]; kept text[]; seg text;
begin
  if p_code is null or not exists (select 1 from public.look_listings l where l.seller_id = uid and l.status in ('live', 'sold')) then return p_code; end if;
  parts := string_to_array(p_code, '|');
  body := string_to_array(parts[1], ',');
  if private.look_gone(uid, 'hair.' || coalesce(body[2], '')) then body[2] := '0'; end if;
  if private.look_gone(uid, 'outfit.' || coalesce(body[4], '')) then body[4] := 'shirt'; end if;
  kept := array[array_to_string(body, ',')];
  foreach seg in array coalesce(parts[2:], '{}'::text[]) loop
    if not (split_part(seg, '=', 1) in ('bd', 'np', 'fl', 'fr') and private.look_gone(uid, split_part(seg, '=', 2))) then kept := kept || seg; end if;
  end loop;
  return array_to_string(kept, '|');
end $$;

create function private.look_worn_guard() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.avatar_look := private.look_undress(new.id, new.avatar_look);
  return new;
end $$;
create trigger look_worn_guard before update of avatar_look on public.profiles for each row execute function private.look_worn_guard();

create function private.look_take_off(uid uuid) returns void language sql security definer set search_path = '' as $$
  update public.profiles set avatar_look = avatar_look
   where id = uid and avatar_look is distinct from private.look_undress(uid, avatar_look);
$$;

create function private.look_player(uid uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_free(uid, 'trade');
  perform private.require_free(uid, 'gold');
  perform private.auction_gate(uid);
  if private.is_admin(uid) and private.pm_num('look.admins') = 0 then raise exception 'look_admin' using errcode = 'P0001'; end if;
  if private.is_computer(uid) then raise exception 'not_signed_in' using errcode = 'P0001'; end if;
  if coalesce((select u.is_anonymous from auth.users u where u.id = uid), false) then raise exception 'link_account' using errcode = 'P0001'; end if;
  if (select created_at from public.profiles where id = uid) > now() - make_interval(days => private.pm_num('look.min_age_days')::int) then
    raise exception 'look_account_new' using errcode = 'P0001';
  end if;
end $$;

create function private.look_between(buyer uuid, seller uuid) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if buyer = seller then raise exception 'seller_cannot_bid' using errcode = 'P0001'; end if;
  if private.is_blocked_between(buyer, seller) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if private.linked(buyer, seller) or private.same_device(buyer, seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if (select count(*) from private.look_sales s where s.at > now() - make_interval(days => private.pm_num('look.pair_days')::int)
        and ((s.buyer_id = buyer and s.seller_id = seller) or (s.buyer_id = seller and s.seller_id = buyer))) >= private.pm_num('look.pair_max') then
    raise exception 'look_pair' using errcode = 'P0001';
  end if;
end $$;

create function private.look_top(l public.look_listings) returns int language sql stable security definer set search_path = '' as $$
  select greatest(l.price, private.look_ceiling(l.look_id));
$$;

create function private.look_minimum(l public.look_listings) returns int language sql stable security definer set search_path = '' as $$
  select case when l.leader_id is null or l.top_bid is null then l.price
              else least(greatest(l.top_bid + 1, private.look_top(l)), l.top_bid + private.auction_increment(l.top_bid))::int end;
$$;

create function private.look_can_pay(uid uuid, amount int) returns void language plpgsql security definer set search_path = '' as $$
declare w public.gold_wallets := private.wallet(uid);
begin
  if w.debt > 0 then raise exception 'in_debt:%', w.debt using errcode = 'P0001'; end if;
  if amount > w.balance - w.held then raise exception 'not_enough_gold:%', amount - (w.balance - w.held) using errcode = 'P0001'; end if;
  if amount > private.look_free_gold(uid) then raise exception 'look_gold_new' using errcode = 'P0001'; end if;
end $$;

create function private.look_release(uid uuid, amount int) returns void language sql security definer set search_path = '' as $$
  update public.gold_wallets set held = held - least(held, amount) where user_id = uid and amount > 0;
$$;

create function private.look_lock_wallets(a uuid, b uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.wallet(least(a, b));
  if a <> b then perform private.wallet(greatest(a, b)); end if;
end $$;

create function private.look_noun(p_look text) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select case c.kind when 'outfit' then 'outfit' when 'hair' then 'hair style' when 'backdrop' then 'backdrop' when 'bankCard' then 'bank card'
    when 'screenBackground' then 'background' when 'buildingStyle' then 'building style' else 'look' end from private.store_cosmetics c where c.id = p_look), 'look');
$$;

create function private.look_sell(l public.look_listings, buyer uuid, amount int) returns void language plpgsql security definer set search_path = '' as $$
declare v_fee int := private.look_fee(amount); moved int;
begin
  delete from public.cosmetic_grants where user_id = l.seller_id and cosmetic_id = l.look_id and listed = l.id;
  get diagnostics moved = row_count;
  if moved <> 1 then raise exception 'look_gone' using errcode = 'P0001'; end if;
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (buyer, l.look_id, 'market');
  perform private.gold_spend(buyer, amount, 'look_buy', l.id::text);
  perform private.store_credit(l.seller_id, amount - v_fee, 'look_sale', l.id::text);
  update public.look_listings set status = 'sold', buyer_id = buyer, sold_for = amount, fee = v_fee, closed_at = now(), ends_at = least(ends_at, now()) where id = l.id;
  insert into private.look_sales (listing_id, look_id, seller_id, buyer_id, price) values (l.id, l.look_id, l.seller_id, buyer, amount);
  perform private.look_take_off(l.seller_id);
  perform private.queue_push(l.seller_id, 'auction', 'Your ' || private.look_noun(l.look_id) || ' sold', (amount - v_fee) || ' gold is on your account.', 'look:' || l.id::text);
end $$;

create function private.look_back(l public.look_listings, p_status text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if l.leader_id is not null then perform private.look_release(l.leader_id, l.top_bid); end if;
  update public.look_listings set status = p_status, leader_id = null, closed_at = now(), ends_at = least(ends_at, now()) where id = l.id;
  update public.cosmetic_grants set listed = null where user_id = l.seller_id and cosmetic_id = l.look_id and listed = l.id;
end $$;

create function private.look_finish(p_listing uuid) returns void language plpgsql security definer set search_path = '' as $$
declare l public.look_listings;
begin
  select * into l from public.look_listings where id = p_listing for update skip locked;
  if not found or l.status <> 'live' or l.ends_at > now() then return; end if;
  if l.leader_id is not null then
    if not pg_try_advisory_xact_lock(hashtext('store:' || l.leader_id::text)) then return; end if;
    if not private.owns_cosmetic(l.leader_id, l.look_id) and not private.linked(l.leader_id, l.seller_id) then
      perform private.look_lock_wallets(l.leader_id, l.seller_id);
      perform private.look_release(l.leader_id, l.top_bid);
      perform private.look_sell(l, l.leader_id, l.top_bid);
      perform private.queue_push(l.leader_id, 'auction', 'You won the auction', 'The ' || private.look_noun(l.look_id) || ' is yours to use.', 'look-won:' || l.id::text);
      return;
    end if;
  end if;
  perform private.look_back(l, 'unsold');
  perform private.queue_push(l.seller_id, 'auction', 'Your ' || private.look_noun(l.look_id) || ' did not sell', 'It is yours to use again.', 'look:' || l.id::text);
end $$;

create function private.look_tick(p_most int default 200) returns int language plpgsql security definer set search_path = '' as $$
declare i uuid; n int := 0;
begin
  for i in select id from public.look_listings where status = 'live' and ends_at <= now() order by ends_at limit p_most loop
    begin
      perform private.look_finish(i);
      n := n + 1;
    exception when others then
      raise warning 'look listing % failed: %', i, sqlerrm;
    end;
  end loop;
  return n;
end $$;

create function private.look_view(l public.look_listings, viewer uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', l.id, 'look', l.look_id, 'method', l.method, 'status', l.status, 'mine', l.seller_id = viewer, 'seller', l.seller_id,
    'price', coalesce(l.sold_for, case when l.leader_id is not null then l.top_bid end, l.price), 'start', l.price,
    'minimum', case when l.method = 'auction' and l.status = 'live' then private.look_minimum(l) end,
    'maximum', case when l.method = 'auction' and l.status = 'live' then private.look_top(l) end,
    'leading', coalesce(l.leader_id = viewer, false), 'won', coalesce(l.status = 'sold' and l.buyer_id = viewer, false),
    'bidIn', exists (select 1 from private.look_bids b where b.listing_id = l.id and b.bidder_id = viewer),
    'bids', (select count(*)::int from private.look_bids b where b.listing_id = l.id),
    'ladder', coalesce((select jsonb_agg(jsonb_build_object('bidder', x.bidder_id, 'amount', x.amount, 'at', extract(epoch from x.at)) order by x.id desc)
                          from (select * from private.look_bids b where b.listing_id = l.id order by b.id desc limit 6) x), '[]'::jsonb),
    'fee', l.fee, 'createdAt', extract(epoch from l.created_at), 'endsAt', extract(epoch from l.ends_at));
$$;

create function private.look_snapshot(uid uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare ids uuid[]; own jsonb;
begin
  select coalesce(array_agg(id), '{}') into ids from (
    (select l.id from public.look_listings l join public.profiles s on s.id = l.seller_id and s.deleted_at is null
      where l.status = 'live' and l.ends_at > now() and not private.is_blocked_between(uid, l.seller_id) order by l.created_at desc limit 150)
    union
    (select l.id from public.look_listings l where l.seller_id = uid and l.status = 'live')
    union
    (select l.id from public.look_listings l where l.leader_id = uid and l.status = 'live')
    union
    (select l.id from public.look_listings l
      where l.status <> 'live' and l.closed_at > now() - interval '7 days'
        and (l.seller_id = uid or l.buyer_id = uid or exists (select 1 from private.look_bids b where b.listing_id = l.id and b.bidder_id = uid))
      order by l.closed_at desc limit 30)) x;
  select coalesce(jsonb_agg(jsonb_build_object('look', g.cosmetic_id, 'since', extract(epoch from g.granted_at), 'from', g.source,
           'state', case when g.listed is not null then 'listed' when g.source not in ('store', 'box', 'market') or not private.look_kind_trades(g.cosmetic_id) then 'bound'
                         when h.until is not null then 'held' else 'free' end,
           'until', extract(epoch from h.until)) order by g.cosmetic_id), '[]'::jsonb) into own
    from public.cosmetic_grants g cross join lateral (select private.look_held_until(g) as until) h where g.user_id = uid;
  return jsonb_build_object('now', extract(epoch from now()), 'me', uid,
    'listings', coalesce((select jsonb_agg(private.look_view(l, uid) order by l.created_at desc) from public.look_listings l where l.id = any (ids)), '[]'::jsonb),
    'names', coalesce((select jsonb_object_agg(p.id, p.display_name) from public.profiles p
                        where p.id in (select l.seller_id from public.look_listings l where l.id = any (ids)
                                       union select b.bidder_id from private.look_bids b where b.listing_id = any (ids))), '{}'::jsonb),
    'own', own, 'freeGold', private.look_free_gold(uid), 'feePercent', private.pm_num('look.fee') * 100,
    'days', private.pm_num('look.days')::int, 'holdDays', private.pm_num('look.hold_days')::int,
    'state', private.store_state_for(uid));
end $$;

create function public.look_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.look_tick(20);
  return private.look_snapshot(uid);
end $$;

create function public.look_list(p_look text, p_price int, p_method text, p_hours int, p_request text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; g public.cosmetic_grants; l public.look_listings; out jsonb; stopped boolean := false;
begin
  perform private.look_player(uid);
  if to_regprocedure('private.is_suspended(uuid, text)') is not null then
    execute 'select private.is_suspended($1, $2)' into stopped using uid, 'listing';
    if stopped then raise exception 'suspended' using errcode = 'P0001'; end if;
  end if;
  prev := private.store_request(uid, p_request, 'look_list', 20, 60);
  if prev is not null then return prev || private.look_snapshot(uid); end if;
  if p_look is null or p_price is null or p_method is null or p_method not in ('price', 'auction') or (p_method = 'auction' and (p_hours is null or p_hours not in (1, 6, 24))) then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  select * into g from public.cosmetic_grants where user_id = uid and cosmetic_id = p_look for update;
  if not found then raise exception 'not_yours' using errcode = 'P0001'; end if;
  if g.listed is not null then raise exception 'look_listed' using errcode = 'P0001'; end if;
  if g.source not in ('store', 'box', 'market') or not private.look_kind_trades(p_look) then raise exception 'auction_bound' using errcode = 'P0001'; end if;
  if private.look_held_until(g) is not null then raise exception 'look_held' using errcode = 'P0001'; end if;
  if (select count(*) from public.look_listings where seller_id = uid and status = 'live') >= private.pm_num('look.max_live') then raise exception 'auction_limit' using errcode = 'P0001'; end if;
  if p_price < private.look_floor(p_look) or p_price > private.look_ceiling(p_look) then raise exception 'look_price' using errcode = 'P0001'; end if;
  insert into public.look_listings (look_id, seller_id, method, price, ends_at)
    values (p_look, uid, p_method, p_price, now() + case when p_method = 'auction' then make_interval(hours => p_hours) else make_interval(days => private.pm_num('look.days')::int) end)
    returning * into l;
  update public.cosmetic_grants set listed = l.id where user_id = uid and cosmetic_id = p_look;
  perform private.look_take_off(uid);
  out := jsonb_build_object('listing', l.id);
  perform private.store_done(uid, p_request, 'look_list', out);
  return out || private.look_snapshot(uid);
end $$;

create function public.look_cancel(p_listing uuid, p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; l public.look_listings; out jsonb;
begin
  prev := private.store_request(uid, p_request, 'look_cancel', 20, 120);
  if prev is not null then return prev || private.look_snapshot(uid); end if;
  select * into l from public.look_listings where id = p_listing and seller_id = uid for update;
  if not found then raise exception 'look_gone' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.ends_at <= now() then raise exception 'look_gone' using errcode = 'P0001'; end if;
  if l.leader_id is not null then raise exception 'has_bids' using errcode = 'P0001'; end if;
  perform private.look_back(l, 'cancelled');
  out := jsonb_build_object('listing', l.id);
  perform private.store_done(uid, p_request, 'look_cancel', out);
  return out || private.look_snapshot(uid);
end $$;

create function public.look_buy(p_listing uuid, p_seen int, p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; l public.look_listings; out jsonb;
begin
  perform private.look_player(uid);
  prev := private.store_request(uid, p_request, 'look_buy', 20, 100);
  if prev is not null then return prev || private.look_snapshot(uid); end if;
  select * into l from public.look_listings where id = p_listing for update;
  if not found or l.method <> 'price' then raise exception 'look_gone' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.ends_at <= now() then raise exception 'look_gone' using errcode = 'P0001'; end if;
  perform private.look_between(uid, l.seller_id);
  if p_seen is distinct from l.price then raise exception 'price_changed' using errcode = 'P0001'; end if;
  if private.owns_cosmetic(uid, l.look_id) then raise exception 'already_owned' using errcode = 'P0001'; end if;
  perform private.look_lock_wallets(uid, l.seller_id);
  perform private.look_can_pay(uid, l.price);
  perform private.look_sell(l, uid, l.price);
  out := jsonb_build_object('listing', l.id);
  perform private.store_done(uid, p_request, 'look_buy', out);
  return out || private.look_snapshot(uid);
end $$;

create function public.look_bid(p_listing uuid, p_amount int, p_request text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); prev jsonb; l public.look_listings; out jsonb; late boolean;
begin
  perform private.look_player(uid);
  prev := private.store_request(uid, p_request, 'look_bid', 30, 400);
  if prev is not null then return prev || private.look_snapshot(uid); end if;
  select * into l from public.look_listings where id = p_listing for update;
  if not found or l.method <> 'auction' then raise exception 'look_gone' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.ends_at <= now() then raise exception 'look_gone' using errcode = 'P0001'; end if;
  perform private.look_between(uid, l.seller_id);
  if l.leader_id = uid then raise exception 'already_leading' using errcode = 'P0001'; end if;
  if private.owns_cosmetic(uid, l.look_id) then raise exception 'already_owned' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount < private.look_minimum(l) then raise exception 'auction_low:%', private.look_minimum(l) using errcode = 'P0001'; end if;
  if p_amount > private.look_top(l) then raise exception 'look_price' using errcode = 'P0001'; end if;
  perform private.look_lock_wallets(uid, coalesce(l.leader_id, uid));
  perform private.look_can_pay(uid, p_amount);
  if l.leader_id is not null then
    perform private.look_release(l.leader_id, l.top_bid);
    perform private.queue_push(l.leader_id, 'auction', 'You were outbid', 'Your gold is free again.');
  end if;
  update public.gold_wallets set held = held + p_amount where user_id = uid;
  insert into private.look_bids (listing_id, bidder_id, amount) values (l.id, uid, p_amount);
  late := l.extensions < 12 and l.ends_at - now() <= interval '120 seconds';
  update public.look_listings set leader_id = uid, top_bid = p_amount, ends_at = case when late then ends_at + interval '15 seconds' else ends_at end,
         extensions = extensions + case when late then 1 else 0 end where id = l.id;
  out := jsonb_build_object('listing', l.id);
  perform private.store_done(uid, p_request, 'look_bid', out);
  return out || private.look_snapshot(uid);
end $$;

create function private.look_leave() returns trigger language plpgsql security definer set search_path = '' as $$
declare l public.look_listings;
begin
  for l in select * from public.look_listings where status = 'live' and seller_id = new.id order by id for update loop
    perform private.look_back(l, 'cancelled');
  end loop;
  for l in select * from public.look_listings where status = 'live' and leader_id = new.id order by id for update loop
    perform private.look_release(new.id, l.top_bid);
    delete from private.look_bids where listing_id = l.id;
    update public.look_listings set leader_id = null, top_bid = null, ends_at = greatest(ends_at, now() + interval '1 hour') where id = l.id;
  end loop;
  return null;
end $$;
create trigger look_leave after update of deleted_at on public.profiles for each row when (new.deleted_at is not null and old.deleted_at is null) execute function private.look_leave();

create function private.look_listing_removed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.status = 'live' and old.leader_id is not null then perform private.look_release(old.leader_id, old.top_bid); end if;
  return old;
end $$;
create trigger look_listing_removed before delete on public.look_listings for each row execute function private.look_listing_removed();

create function private.look_pulse() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.pulse('auctions', case when tg_op = 'INSERT' then 'insert' when new.top_bid is distinct from old.top_bid then 'bid' else 'update' end, new.id::text);
  return null;
end $$;
create trigger look_pulse after insert or update on public.look_listings for each row execute function private.look_pulse();

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.store_state_unlimited(uuid)'::regprocedure);
  a := 'select cosmetic_id as id from public.cosmetic_grants where user_id = uid';
  if position(a in def) = 0 then raise exception 'store_state_unlimited changed'; end if;
  execute replace(def, a, a || ' and listed is null');

  def := pg_get_functiondef('private.store_state_for(uuid)'::regprocedure);
  a := 'return private.store_state_before_club(uid);';
  if position(a in def) = 0 then raise exception 'store_state_for changed'; end if;
  execute replace(def, a, 'return private.store_state_before_club(uid) || jsonb_build_object(''listedLooks'',
    coalesce((select jsonb_agg(g.cosmetic_id order by g.cosmetic_id) from public.cosmetic_grants g where g.user_id = uid and g.listed is not null), ''[]''::jsonb), ''soldLooks'',
    coalesce((select jsonb_agg(distinct l.look_id) from public.look_listings l where l.seller_id = uid and l.status = ''sold''
               and not exists (select 1 from public.cosmetic_grants g where g.user_id = uid and g.cosmetic_id = l.look_id)), ''[]''::jsonb));');

  def := pg_get_functiondef('private.export_account_rows()'::regprocedure);
  a := '''cosmetics'', private.acct_rows(';
  if position(a in def) = 0 then raise exception 'export_account_rows changed'; end if;
  execute replace(def, a, '''lookListings'', private.acct_rows(''select * from public.look_listings where seller_id = $1 or buyer_id = $1'', uid), ' || a);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('look_market', 40, 6000, false, false), ('look_price', 60, 3000, false, false),
  ('look_list', 10, 100, true, true), ('look_cancel', 10, 200, true, true), ('look_buy', 20, 200, true, true), ('look_bid', 30, 600, true, true)
on conflict (rpc) do nothing;

do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'private'::regnamespace and p.proname like 'look\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
revoke all on function public.look_market(), public.look_price(text), public.look_list(text, int, text, int, text), public.look_cancel(uuid, text),
  public.look_buy(uuid, int, text), public.look_bid(uuid, int, text) from public, anon;
grant execute on function public.look_market(), public.look_price(text), public.look_list(text, int, text, int, text), public.look_cancel(uuid, text),
  public.look_buy(uuid, int, text), public.look_bid(uuid, int, text) to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-looks', '* * * * *', 'select private.look_tick()');
  end if;
end $$;
