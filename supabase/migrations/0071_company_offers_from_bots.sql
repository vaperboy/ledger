
create table if not exists public.order_requests (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('volume', 'account')),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  requester_company_key text not null check (char_length(requester_company_key) between 1 and 64),
  requester_name text not null check (char_length(requester_name) between 1 and 60),
  target_id uuid not null references public.profiles (id) on delete cascade,
  target_company_key text not null check (char_length(target_company_key) between 1 and 64),
  trade text not null default '' check (char_length(trade) <= 40),
  units numeric(8, 1) not null default 0 check (units >= 0 and units <= 100000),
  discount numeric(4, 2) not null default 0 check (discount between -0.2 and 0.4),
  weeks int not null default 0 check (weeks between 0 and 156),
  pay_weeks int not null default 0 check (pay_weeks between 0 and 26),
  reliability numeric(3, 2) not null default 0.8 check (reliability between 0 and 1),
  share numeric(3, 2) not null default 0 check (share between 0 and 0.3),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'expired')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  delivered_at timestamptz,
  seen_at timestamptz,
  check ((kind = 'volume' and units >= 1 and weeks >= 1) or (kind = 'account' and share > 0 and trade <> ''))
);
create unique index if not exists order_request_open on public.order_requests (requester_id, requester_company_key, target_id, target_company_key, kind) where status = 'pending';
create index if not exists order_requests_target on public.order_requests (target_id, status);
create index if not exists order_requests_requester on public.order_requests (requester_id, status);

alter table public.order_requests enable row level security;
revoke all on public.order_requests from anon, authenticated;
grant select on public.order_requests to authenticated;
drop policy if exists order_requests_party on public.order_requests;
create policy order_requests_party on public.order_requests for select to authenticated using (requester_id = auth.uid() or target_id = auth.uid());

create or replace function private.order_request_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.order_requests set status = 'expired', answered_at = now() where status = 'pending' and created_at < now() - interval '7 days';
end $$;

create or replace function private.real_players() returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.profiles where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days';
$$;

create or replace function private.bot_offer_rate(base numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select base / (1 + private.real_players() / 30.0);
$$;

create or replace function public.make_order_request(p_kind text, p_company_key text, p_target uuid, p_target_key text, p_trade text, p_units numeric, p_discount numeric,
    p_weeks int, p_pay int, p_reliability numeric, p_share numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); me public.companies_public; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'order_request', 20);
  perform private.order_request_expire();
  if p_kind not in ('volume', 'account') or p_target is null or coalesce(p_company_key, '') = '' or coalesce(p_target_key, '') = '' then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_target = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, p_target) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_target) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  select * into me from public.companies_public where owner_id = uid and company_key = p_company_key;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.companies_public c join public.profiles p on p.id = c.owner_id
                  where c.owner_id = p_target and c.company_key = p_target_key and p.deleted_at is null) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if p_kind = 'volume' then
    if p_units is null or p_units < 1 or p_units > 100000 or p_weeks is null or p_weeks not between 1 and 156 or p_pay is null or p_pay not between 0 and 26
       or p_discount is null or p_discount not between -0.2 and 0.4 or p_reliability is null or p_reliability not between 0 and 1 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
  elsif p_share is null or p_share <= 0 or p_share > 0.3 or coalesce(p_trade, '') = '' or char_length(p_trade) > 40 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.order_requests where requester_id = uid and requester_company_key = p_company_key and target_id = p_target
                and target_company_key = p_target_key and kind = p_kind and status = 'pending') then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if (select count(*) from public.order_requests where target_id = p_target and target_company_key = p_target_key and status = 'pending') >= 3 then
    raise exception 'requests_full' using errcode = 'P0001';
  end if;
  if (select count(*) from public.order_requests where requester_id = uid and status = 'pending') >= 10 then raise exception 'too_many_requests' using errcode = 'P0001'; end if;
  insert into public.order_requests (kind, requester_id, requester_company_key, requester_name, target_id, target_company_key, trade, units, discount, weeks, pay_weeks, reliability, share)
    values (p_kind, uid, p_company_key, me.name, p_target, p_target_key, case when p_kind = 'account' then p_trade else '' end,
            case when p_kind = 'volume' then round(p_units, 1) else 0 end, case when p_kind = 'volume' then round(p_discount, 2) else 0 end,
            case when p_kind = 'volume' then p_weeks else 0 end, case when p_kind = 'volume' then p_pay else 0 end,
            case when p_kind = 'volume' then round(p_reliability, 2) else 0.8 end, case when p_kind = 'account' then round(p_share, 2) else 0 end)
    returning id into made;
  return jsonb_build_object('id', made);
end $$;

create or replace function public.answer_order_request(p_request uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r public.order_requests;
begin
  select * into r from public.order_requests where id = p_request and target_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'pending' then return jsonb_build_object('status', r.status, 'repeated', true); end if;
  if p_accept and private.is_blocked_between(uid, r.requester_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  update public.order_requests set status = case when p_accept then 'accepted' else 'declined' end, answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = r.id;
  return jsonb_build_object('status', case when p_accept then 'accepted' else 'declined' end, 'repeated', false);
end $$;

create or replace function public.order_requests_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.order_request_expire();
  return jsonb_build_object(
    'incoming', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'kind', r.kind, 'companyKey', r.target_company_key, 'name', r.requester_name, 'fromBot', p.is_bot, 'trade', r.trade, 'units', r.units,
        'discount', r.discount, 'weeks', r.weeks, 'payWeeks', r.pay_weeks, 'reliability', r.reliability, 'share', r.share) order by r.created_at)
      from public.order_requests r join public.profiles p on p.id = r.requester_id
     where r.target_id = uid and r.status = 'pending' and r.delivered_at is null and p.deleted_at is null), '[]'::jsonb),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.requester_name, 'status', r.status) order by r.answered_at)
      from public.order_requests r where r.requester_id = uid and r.status <> 'pending' and r.seen_at is null), '[]'::jsonb));
end $$;

create or replace function public.ack_order_requests(p_incoming uuid[], p_answers uuid[]) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if coalesce(cardinality(p_incoming), 0) > 100 or coalesce(cardinality(p_answers), 0) > 100 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.order_requests set delivered_at = coalesce(delivered_at, now()) where target_id = uid and id = any (coalesce(p_incoming, '{}'));
  update public.order_requests set seen_at = coalesce(seen_at, now()) where requester_id = uid and status <> 'pending' and id = any (coalesce(p_answers, '{}'));
end $$;

create or replace function private.bot_company_offers(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; b public.bots; price numeric; made int := 0; salt text; rate numeric := private.bot_offer_rate(0.06);
begin
  perform private.company_expire();
  for l in select cl.* from public.company_listings cl join public.profiles o on o.id = cl.owner_id
            where cl.status = 'open' and o.deleted_at is null and not o.is_bot and cl.updated_at < now() - interval '2 hours' loop
    salt := l.id::text || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 10000 then continue; end if;
    if exists (select 1 from public.company_offers co join public.profiles bp on bp.id = co.buyer_id where co.listing_id = l.id and co.status = 'pending' and bp.is_bot) then continue; end if;
    if (select count(*) from public.company_offers where listing_id = l.id and status = 'pending') >= 6 then continue; end if;
    select bt.* into b from public.bots bt
     where bt.active and not bt.supplier and private.bot_awake(bt.user_id) and bt.user_id <> l.owner_id
       and not private.is_blocked_between(bt.user_id, l.owner_id)
       and (select count(*) from public.company_offers where buyer_id = bt.user_id and status = 'pending') < 10
     order by hashtext(salt || bt.user_id::text) limit 1;
    if not found then continue; end if;
    price := round(l.value * (0.86 + (abs(hashtext(salt || 'price')) % 1000) / 1000.0 * 0.22), 2);
    if price < l.value * private.rule_num('band.startup_low') + 0.01 or price > l.value * private.rule_num('band.startup_high') - 0.01 then continue; end if;
    insert into public.company_offers (listing_id, buyer_id, price, buyer_cash, cash_at)
      values (l.id, b.user_id, price, round(price * 1.2, 2), now())
      on conflict do nothing;
    made := made + 1;
  end loop;
  update public.company_offers o set buyer_cash = round(o.price * 1.2, 2), cash_at = now()
   where o.status = 'pending' and exists (select 1 from public.profiles p where p.id = o.buyer_id and p.is_bot);
  return made;
end $$;

create or replace function private.bot_order_requests(hour_key bigint) returns int language plpgsql security definer set search_path = '' as $$
declare t public.companies_public; b public.bots; bc public.companies_public; salt text; made int := 0; rate numeric := private.bot_offer_rate(0.03); account boolean;
  catalog text[] := array['cleaning', 'hardware', 'trucking', 'courier', 'bakery', 'brewery', 'farm', 'furniture', 'webdev', 'mktg', 'staffing', 'law', 'acctfirm', 'engcons', 'factory'];
  terms int[] := array[4, 8, 13]; pays int[] := array[0, 2, 4];
begin
  perform private.order_request_expire();
  for t in select c.* from public.companies_public c join public.profiles o on o.id = c.owner_id
            where not o.is_bot and o.deleted_at is null and o.adult_confirmed and o.last_seen_at > now() - interval '14 days' loop
    salt := t.owner_id::text || ':' || t.company_key || ':' || hour_key;
    if abs(hashtext(salt || 'roll')) % 10000 >= rate * 10000 then continue; end if;
    if (select count(*) from public.order_requests where target_id = t.owner_id and target_company_key = t.company_key and status = 'pending') >= 2 then continue; end if;
    select bt.* into b from public.bots bt
     where bt.active and not bt.supplier and private.bot_awake(bt.user_id) and not private.is_blocked_between(bt.user_id, t.owner_id)
       and (select count(*) from public.order_requests where requester_id = bt.user_id and status = 'pending') < 10
     order by hashtext(salt || bt.user_id::text) limit 1;
    if not found then continue; end if;
    select * into bc from public.companies_public where owner_id = b.user_id order by company_key limit 1;
    if not found then continue; end if;
    account := abs(hashtext(salt || 'kind')) % 10 < 3;
    insert into public.order_requests (kind, requester_id, requester_company_key, requester_name, target_id, target_company_key, trade, units, discount, weeks, pay_weeks, reliability, share)
      values (case when account then 'account' else 'volume' end, b.user_id, bc.company_key, bc.name, t.owner_id, t.company_key,
              case when account then catalog[1 + abs(hashtext(salt || 'trade')) % cardinality(catalog)] else '' end,
              case when account then 0 else 2 + abs(hashtext(salt || 'units')) % 11 end,
              case when account then 0 else 0.02 + (abs(hashtext(salt || 'disc')) % 11) / 100.0 end,
              case when account then 0 else terms[1 + abs(hashtext(salt || 'weeks')) % 3] end,
              case when account then 0 else pays[1 + abs(hashtext(salt || 'pay')) % 3] end,
              case when account then 0.8 else 0.5 + (abs(hashtext(salt || 'rel')) % 51) / 100.0 end,
              case when account then 0.08 + (abs(hashtext(salt || 'share')) % 21) / 100.0 else 0 end)
      on conflict do nothing;
    made := made + 1;
  end loop;
  return made;
end $$;

do $$
begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'private' and p.proname = 'bot_tick_world') then
    alter function private.bot_tick() rename to bot_tick_world;
  end if;
end $$;

create or replace function private.bot_tick() returns int language plpgsql security definer set search_path = '' as $$
declare n int; hour_key bigint := floor(extract(epoch from now()) / 3600)::bigint;
begin
  n := private.bot_tick_world();
  if private.fakes_removed() then return n; end if;
  begin
    perform private.bot_company_offers(hour_key);
    perform private.bot_order_requests(hour_key);
  exception when others then
    raise warning 'bot offers failed: %', sqlerrm;
  end;
  return n;
end $$;

revoke execute on function public.make_order_request(text, text, uuid, text, text, numeric, numeric, int, int, numeric, numeric), public.answer_order_request(uuid, boolean),
  public.order_requests_inbox(), public.ack_order_requests(uuid[], uuid[]) from public, anon;
grant execute on function public.make_order_request(text, text, uuid, text, text, numeric, numeric, int, int, numeric, numeric), public.answer_order_request(uuid, boolean),
  public.order_requests_inbox(), public.ack_order_requests(uuid[], uuid[]) to authenticated;
