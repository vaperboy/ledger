alter table public.supply_contracts add column if not exists generosity text not null default 'normal';
alter table public.supply_contracts drop constraint if exists supply_contracts_generosity_check;
alter table public.supply_contracts add constraint supply_contracts_generosity_check check (generosity in ('lean', 'normal', 'generous'));
alter table public.desk_requests add column if not exists generosity text;
alter table public.desk_requests add column if not exists need int;
alter table public.desk_requests drop constraint if exists desk_requests_generosity_check;
alter table public.desk_requests add constraint desk_requests_generosity_check check (
  (generosity is null and need is null) or (kind = 'supply' and generosity in ('lean', 'normal', 'generous') and need between 1 and 1000000));

update public.supply_contracts set ends_at = null where ended_at is null and ends_at is not null;
update public.supply_wants set status = 'withdrawn', closed_at = now() where status = 'open';

create or replace function private.supply_generosity_share(g text) returns numeric language sql immutable as $$
  select case g when 'lean' then 0.9 when 'generous' then 1.2 else 1.0 end;
$$;

create or replace function private.supply_order_units(need int, g text) returns int language sql immutable as $$
  select least(1000000, greatest(1, round(greatest(1, need) * private.supply_generosity_share(g))::int));
$$;

create or replace function private.desk_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.desk_requests set status = 'expired', answered_at = now(), changed_at = clock_timestamp()
   where status in ('pending', 'countered') and created_at < now() - interval '7 days';
  update public.desk_requests r set status = 'declined', answered_at = now(), changed_at = clock_timestamp()
   where r.kind = 'supply' and r.status in ('pending', 'countered')
     and exists (select 1 from public.supply_listings l where l.id = r.listing_id and l.stopped);
  update public.supply_wants set status = 'expired', closed_at = now() where status = 'open' and created_at < now() - interval '14 days';
end $$;

create or replace function private.desk_sign_supply(r public.desk_requests, unit numeric) returns text language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; old public.supply_contracts; room int; why text; c public.supply_contracts;
begin
  select * into l from public.supply_listings where id = r.listing_id for update;
  if not found then return 'gone'; end if;
  why := private.supply_availability(l, r.buyer_id, r.quantity);
  if why <> 'available' then return why; end if;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id);
  select * into old from public.supply_contracts k
   where k.buyer_id = r.buyer_id and k.buyer_company_key = r.buyer_key and k.line_id = r.product and k.ended_at is null for update;
  if found and old.listing_id = l.id then room := room + old.units_per_week; end if;
  if r.quantity > room or r.quantity < l.min_order then return 'full'; end if;
  if old.id is not null then
    update public.supply_contracts set ended_at = now(), end_reason = 'replaced', acknowledged = true where id = old.id;
  end if;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price, need, ends_at, generosity)
    values (r.buyer_id, r.buyer_key, r.product, l.id, l.owner_id, private.display_name(l.owner_id), r.quantity, private.supply_unit_price(l),
            coalesce(r.need, r.quantity), null, coalesce(r.generosity, 'normal'))
    returning * into c;
  perform private.settle(l.owner_id, 0, l.currency, 'supply_notice', c.id::text || ':start',
    r.buyer_name || ' started buying about ' || r.quantity || ' units a week from you at your price.',
    jsonb_build_object('companyKey', l.company_key, 'listingID', l.id, 'units', r.quantity));
  return 'ok';
end $$;

create or replace function private.supply_contract_json(c public.supply_contracts) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'buyerCompanyKey', c.buyer_company_key, 'lineID', c.line_id, 'listingID', c.listing_id,
    'supplierOwnerID', c.supplier_id, 'supplierName', c.supplier_name, 'unitsPerWeek', c.units_per_week, 'need', c.need, 'unitPrice', c.unit_price,
    'generosity', c.generosity, 'signedAt', c.signed_at, 'endsAt', c.ends_at, 'endedAt', c.ended_at, 'endReason', c.end_reason);
$$;

create or replace function private.supply_follow_listing_price() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.supply_contracts set unit_price = round(new.unit_value, 2) where listing_id = new.id and ended_at is null and unit_price is distinct from round(new.unit_value, 2);
  update public.desk_requests set price = round(new.unit_value, 2), changed_at = clock_timestamp()
   where listing_id = new.id and kind = 'supply' and status = 'pending' and generosity is not null and price <> round(new.unit_value, 2);
  return new;
end $$;

drop trigger if exists supply_listing_price_follow on public.supply_listings;
create trigger supply_listing_price_follow after update of unit_value on public.supply_listings
  for each row when (old.unit_value is distinct from new.unit_value) execute function private.supply_follow_listing_price();

do $$
declare def text := pg_get_functiondef('public.answer_desk_request(uuid, text, numeric)'::regprocedure);
        old text := $a$if r.kind <> 'supply' or r.status <> 'pending' or p_counter is null$a$;
begin
  if position(old in def) = 0 then raise exception 'answer_desk_request has changed: its counter check was not found'; end if;
  execute replace(def, old, $a$if r.kind <> 'supply' or r.generosity is not null or r.status <> 'pending' or p_counter is null$a$);
end $$;

do $$
declare def text := pg_get_functiondef('public.desk_inbox()'::regprocedure);
        old text := $a$'weeks', q.weeks,$a$;
begin
  if position(old in def) = 0 then raise exception 'desk_inbox has changed: its weeks field was not found'; end if;
  if position($a$'generosity', q.generosity$a$ in def) = 0 then
    execute replace(def, old, $a$'weeks', q.weeks, 'generosity', q.generosity, 'need', q.need,$a$);
  end if;
end $$;

create or replace function public.send_supply_offer(p_seller uuid, p_seller_key text, p_buyer_key text, p_line text, p_need int, p_generosity text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.supply_listings; units int; room int; made uuid;
begin
  if p_need is null or p_need not between 1 and 1000000 or coalesce(p_generosity, '') not in ('lean', 'normal', 'generous') or coalesce(p_line, '') = '' then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  select * into l from public.supply_listings s where s.owner_id = p_seller and s.company_key = p_seller_key and s.line_id = p_line and not s.stopped;
  if not found then raise exception 'no_listing' using errcode = 'P0001'; end if;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id)
        + coalesce((select sum(k.units_per_week) from public.supply_contracts k
                     where k.listing_id = l.id and k.buyer_id = uid and k.buyer_company_key = p_buyer_key and k.ended_at is null), 0)::int;
  units := greatest(greatest(1, l.min_order), least(private.supply_order_units(p_need, p_generosity), room));
  made := public.send_desk_request('supply', p_seller, p_seller_key, p_buyer_key, p_line, units, private.supply_unit_price(l), 0, 0, 156, 0, 0.8, 0, '');
  update public.desk_requests set generosity = p_generosity, need = p_need where id = made;
  return made;
end $$;

create or replace function public.update_supply_contract(p_buyer_key text, p_line text, p_need int, p_generosity text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.supply_contracts; l public.supply_listings; room int; units int;
begin
  if p_need is null or p_need not between 1 and 1000000 or coalesce(p_generosity, '') not in ('lean', 'normal', 'generous') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.supply_limit(uid, 'contract_update', 120);
  select * into c from public.supply_contracts k where k.buyer_id = uid and k.buyer_company_key = p_buyer_key and k.line_id = p_line and k.ended_at is null for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.supply_listings where id = c.listing_id for update;
  room := private.supply_effective_capacity(l) - private.supply_committed(l.id) + c.units_per_week;
  units := greatest(greatest(1, l.min_order), least(private.supply_order_units(p_need, p_generosity), room));
  update public.supply_contracts set units_per_week = units, need = p_need, generosity = p_generosity where id = c.id returning * into c;
  return private.supply_contract_json(c);
end $$;

create or replace function public.end_desk_supply(p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.desk_requests; n int;
begin
  select * into r from public.desk_requests where id = p_request and seller_id = uid and kind = 'supply' for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'accepted' then return jsonb_build_object('ended', 0, 'repeated', true); end if;
  update public.supply_contracts set ended_at = now(), end_reason = 'stopped'
   where listing_id = r.listing_id and buyer_id = r.buyer_id and buyer_company_key = r.buyer_key and line_id = r.product and ended_at is null;
  get diagnostics n = row_count;
  update public.desk_requests set changed_at = clock_timestamp(), seller_seen_at = clock_timestamp() where id = r.id;
  perform private.pulse('u:' || r.buyer_id::text, 'desk', r.id::text);
  return jsonb_build_object('ended', n, 'repeated', n = 0);
end $$;

create or replace function private.bot_supply_offer(c public.bot_companies, ln text, lid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare l public.supply_listings; need numeric; urgency numeric; units int; g text;
begin
  select * into l from public.supply_listings where id = lid and not stopped and not paused;
  if not found then return; end if;
  if exists (select 1 from public.desk_requests where buyer_id = c.owner_id and buyer_key = c.company_key and kind = 'supply' and product = ln and status in ('pending', 'countered')) then
    return;
  end if;
  need := coalesce(private.bot_weekly_need(c.id, ln), 0);
  if need < 1 then return; end if;
  urgency := private.bot_urgency(c.id, ln);
  if urgency <= 0 then return; end if;
  units := least(ceil(need - private.bot_contracted(c.id, ln))::int, floor(greatest(0, c.cash) / nullif(private.supply_unit_price(l), 0) / 4)::int);
  if units < 1 then return; end if;
  g := case when urgency >= 0.67 then 'generous' when urgency < 0.34 then 'lean' else 'normal' end;
  perform public.send_supply_offer(l.owner_id, l.company_key, c.company_key, ln, units, g);
end $$;

revoke all on function public.send_supply_offer(uuid, text, text, text, int, text), public.update_supply_contract(text, text, int, text), public.end_desk_supply(uuid) from public, anon;
grant execute on function public.send_supply_offer(uuid, text, text, text, int, text), public.update_supply_contract(text, text, int, text), public.end_desk_supply(uuid) to authenticated;
revoke all on function private.supply_generosity_share(text), private.supply_order_units(int, text), private.supply_follow_listing_price(),
  private.desk_sign_supply(public.desk_requests, numeric), private.bot_supply_offer(public.bot_companies, text, uuid) from public, anon, authenticated;
