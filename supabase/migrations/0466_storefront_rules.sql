create table public.storefront_rules (
  storefront text primary key check (storefront ~ '^[A-Z]{3}$'),
  paid_boxes boolean not null default true,
  look_trade boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.storefront_rules enable row level security;
revoke all on public.storefront_rules from public, anon, authenticated;
insert into public.storefront_rules (storefront, paid_boxes, look_trade) values ('BEL', false, false), ('NLD', false, false);

create table private.player_storefronts (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  storefront text not null check (storefront ~ '^[A-Z]{3}$'),
  seen_at timestamptz not null default now()
);
alter table private.player_storefronts enable row level security;
revoke all on private.player_storefronts from public, anon, authenticated;

create function private.storefront_allows(uid uuid, what text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select case what when 'boxes' then r.paid_boxes else r.look_trade end
                     from private.player_storefronts p join public.storefront_rules r on r.storefront = p.storefront where p.user_id = uid), true);
$$;

create function public.storefront_rules() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('storefront', storefront, 'paidBoxes', paid_boxes, 'lookTrade', look_trade) order by storefront), '[]'::jsonb)
    from public.storefront_rules;
$$;

create function public.set_storefront(p_storefront text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_storefront is null or p_storefront !~ '^[A-Z]{3}$' then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  insert into private.player_storefronts (user_id, storefront) values (uid, p_storefront)
    on conflict (user_id) do update set storefront = excluded.storefront, seen_at = now();
end $$;

create function public.admin_set_storefront_rule(p_storefront text, p_paid_boxes boolean, p_look_trade boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); was jsonb;
begin
  if p_storefront is null or p_storefront !~ '^[A-Z]{3}$' or p_paid_boxes is null or p_look_trade is null then
    raise exception 'invalid_input' using errcode = 'P0001';
  end if;
  select to_jsonb(r) into was from public.storefront_rules r where r.storefront = p_storefront;
  insert into public.storefront_rules (storefront, paid_boxes, look_trade) values (p_storefront, p_paid_boxes, p_look_trade)
    on conflict (storefront) do update set paid_boxes = excluded.paid_boxes, look_trade = excluded.look_trade, updated_at = now();
  perform private.audit(me, 'storefront_rule', p_storefront, was, jsonb_build_object('paidBoxes', p_paid_boxes, 'lookTrade', p_look_trade), '');
  return public.storefront_rules();
end $$;

create or replace function private.store_spend(uid uuid, amount integer, kind text, ref text) returns void language plpgsql security definer set search_path = '' as $$
declare w public.gold_wallets := private.wallet(uid);
begin
  if ((store_spend.kind = 'box' and coalesce(store_spend.ref, '') not like '%:xray:%') or store_spend.kind in ('bundle', 'starter'))
     and not private.storefront_allows(uid, 'boxes') then
    raise exception 'boxes_unavailable' using errcode = 'P0001';
  end if;
  if w.debt > 0 and private.is_admin(uid) then
    update public.gold_wallets set debt = 0 where user_id = uid;
    w.debt := 0;
  end if;
  if w.debt > 0 then raise exception 'in_debt:%', w.debt using errcode = 'P0001'; end if;
  perform private.gold_spend(uid, amount, left(kind, 40), left(coalesce(ref, ''), 80));
end $$;

alter table public.look_listings add column from_box boolean not null default false;
update public.look_listings l set from_box = true
  where l.status = 'live' and exists (select 1 from public.cosmetic_grants g where g.user_id = l.seller_id and g.cosmetic_id = l.look_id and g.source = 'box');

create function private.look_listing_storefront() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.from_box := exists (select 1 from public.cosmetic_grants g where g.user_id = new.seller_id and g.cosmetic_id = new.look_id
      and (g.source = 'box' or (g.source = 'market' and exists (select 1 from public.look_listings o
            where o.buyer_id = new.seller_id and o.look_id = new.look_id and o.from_box))));
  if new.from_box and not private.storefront_allows(new.seller_id, 'look') then raise exception 'look_trade_unavailable' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger storefront before insert on public.look_listings for each row execute function private.look_listing_storefront();

create function private.look_buyer_storefront() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
begin
  if exists (select 1 from public.look_listings l where l.id = new.listing_id and l.from_box) and not private.storefront_allows(who, 'look') then
    raise exception 'look_trade_unavailable' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger storefront before insert on private.look_bids for each row execute function private.look_buyer_storefront('bidder_id');
create trigger storefront before insert on private.look_sales for each row execute function private.look_buyer_storefront('buyer_id');

create function private.auction_storefront() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
begin
  if who = auth.uid() and not private.storefront_allows(who, 'look') then raise exception 'look_trade_unavailable' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger storefront before insert on public.auctions for each row execute function private.auction_storefront('seller_id');
create trigger storefront before insert on public.auction_bids for each row execute function private.auction_storefront('bidder_id');

revoke all on function private.storefront_allows(uuid, text), private.look_listing_storefront(), private.look_buyer_storefront(), private.auction_storefront() from public, anon, authenticated;
revoke execute on function public.storefront_rules(), public.set_storefront(text), public.admin_set_storefront_rule(text, boolean, boolean) from public, anon;
grant execute on function public.storefront_rules(), public.set_storefront(text), public.admin_set_storefront_rule(text, boolean, boolean) to authenticated;
