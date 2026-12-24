create table if not exists public.private_offers (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  seller_id uuid references public.profiles (id) on delete set null,
  kind text not null check (kind in ('company', 'business')),
  target text not null check (char_length(target) between 1 and 64),
  title text not null check (char_length(title) between 1 and 60),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount numeric(18, 2) not null check (amount > 0 and amount <= 1250000000),
  counter numeric(18, 2) check (counter is null or (counter > 0 and counter <= 1250000000)),
  status text not null default 'open' check (status in ('open', 'countered', 'agreed', 'accepted', 'declined', 'withdrawn', 'expired')),
  tax_rate numeric not null default 0 check (tax_rate >= 0 and tax_rate <= 1),
  held numeric(20, 2) not null default 0 check (held >= 0),
  holds int not null default 0,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  answered_at timestamptz
);
create unique index if not exists private_offers_one_open on public.private_offers (buyer_id, seller_id, kind, target) where status in ('open', 'countered', 'agreed');
create index if not exists private_offers_seller on public.private_offers (seller_id, status);
create index if not exists private_offers_buyer on public.private_offers (buyer_id, status);

alter table public.private_offers enable row level security;
revoke all on public.private_offers from anon, authenticated;
grant select on public.private_offers to authenticated;
drop policy if exists private_offers_party on public.private_offers;
create policy private_offers_party on public.private_offers for select to authenticated using (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()));

create or replace function private.offer_tell(p_user uuid, p_offer uuid, p_event text, p_title text, p_body text, p_tone text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null or not exists (select 1 from public.profiles where id = p_user and deleted_at is null) then return; end if;
  perform private.pm_note(p_user, 0, private.wallet_currency(p_user), 'offer_note', p_offer::text || ':' || p_event, p_body,
    jsonb_build_object('title', p_title, 'tone', p_tone, 'offerID', p_offer));
  perform private.queue_push(p_user, 'bid', p_title, p_body, 'offer:' || p_offer::text || ':' || p_event);
end $$;

create or replace function private.offer_money(p_user uuid, p_amount numeric) returns text language sql stable security definer set search_path = '' as $$
  select private.market_money(p_amount / private.market_fx(private.wallet_currency(p_user)), private.wallet_currency(p_user));
$$;

create or replace function private.offer_hold(p_offer uuid, p_amount numeric) returns void language plpgsql security definer set search_path = '' as $$
declare o public.private_offers; taken numeric;
begin
  select * into o from public.private_offers where id = p_offer for update;
  taken := private.debit_player(o.buyer_id, round(p_amount * (1 + o.tax_rate), 2), private.wallet_currency(o.buyer_id), 'offer_hold', o.id::text || ':' || (o.holds + 1),
    jsonb_build_object('offerID', o.id));
  update public.private_offers set held = taken, holds = holds + 1 where id = o.id;
end $$;

create or replace function private.offer_release(p_offer uuid) returns void language plpgsql security definer set search_path = '' as $$
declare o public.private_offers;
begin
  select * into o from public.private_offers where id = p_offer for update;
  if not found or o.held <= 0 then return; end if;
  perform private.money_post(private.money_wallet(o.buyer_id), o.held, 'offer_release', o.id::text || ':' || o.holds, null, jsonb_build_object('offerID', o.id));
  update public.private_offers set held = 0 where id = o.id;
end $$;

create or replace function private.offer_close(p_offer uuid, p_status text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.offer_release(p_offer);
  update public.private_offers set status = p_status, answered_at = now() where id = p_offer and status in ('open', 'countered', 'agreed');
end $$;

create or replace function private.offer_expire() returns int language plpgsql security definer set search_path = '' as $$
declare o public.private_offers; n int := 0;
begin
  for o in select * from public.private_offers x
            where x.status in ('open', 'countered', 'agreed')
              and (x.expires_at <= now() or x.seller_id is null
                   or exists (select 1 from public.profiles p where p.id in (x.buyer_id, x.seller_id) and p.deleted_at is not null)
                   or private.is_blocked_between(x.buyer_id, x.seller_id)
                   or (x.kind = 'business' and not exists (select 1 from public.company_listings l where l.id::text = x.target and l.status = 'open')))
            for update skip locked loop
    perform private.offer_close(o.id, 'expired');
    perform private.offer_tell(o.buyer_id, o.id, 'expired', 'Your offer ended', 'Your offer for ' || o.title || ' ended. The money is back in your account.', 'n');
    n := n + 1;
  end loop;
  return n;
end $$;

create or replace function private.offer_execute(p_offer uuid, p_sale jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare o public.private_offers; l public.company_listings; r jsonb; lid uuid; other record; sold bigint;
begin
  select * into o from public.private_offers where id = p_offer for update;
  perform private.offer_release(o.id);
  if o.kind = 'business' then
    select * into l from public.company_listings where id = o.target::uuid and owner_id = o.seller_id and status = 'open' for update;
    if not found then raise exception 'listing_closed' using errcode = 'P0001'; end if;
    lid := l.id;
  else
    if p_sale is null or jsonb_typeof(p_sale) <> 'object' or jsonb_typeof(p_sale -> 'company_id') is distinct from 'number' or jsonb_typeof(p_sale -> 'snapshot') is distinct from 'object'
       or jsonb_typeof(p_sale -> 'package') is distinct from 'object' or coalesce(p_sale ->> 'currency', '') !~ '^[A-Z]{3}$' then
      raise exception 'invalid_listing' using errcode = 'P0001';
    end if;
    sold := (p_sale ->> 'company_id')::numeric::bigint;
    if p_sale ->> 'name' is distinct from o.title or (o.target like 'own.%' and o.target <> 'own.' || sold) then raise exception 'changed_meanwhile' using errcode = 'P0001'; end if;
    if exists (select 1 from public.company_listings x where x.owner_id = o.seller_id and x.status = 'open' and (x.company_key = p_sale ->> 'key' or x.company_id = sold)) then
      raise exception 'company_listed' using errcode = 'P0001';
    end if;
    r := public.publish_company_listing(p_sale ->> 'key', sold, p_sale ->> 'name', p_sale ->> 'trade', p_sale ->> 'country', p_sale ->> 'currency', o.amount, 1,
                                        p_sale -> 'snapshot', 1, coalesce((p_sale ->> 'ownership')::numeric, 0), p_sale -> 'package');
    lid := (r ->> 'id')::uuid;
  end if;
  perform private.company_buy_private(lid, o.buyer_id, o.amount, md5(o.id::text)::uuid);
  update public.private_offers set status = 'accepted', answered_at = now() where id = o.id;
  for other in select x.id, x.buyer_id from public.private_offers x
                where x.id <> o.id and x.seller_id = o.seller_id and x.kind = o.kind and x.target = o.target and x.status in ('open', 'countered', 'agreed') for update loop
    perform private.offer_close(other.id, 'declined');
    perform private.offer_tell(other.buyer_id, other.id, 'declined', 'Offer not accepted', o.title || ' was sold to another player. Your money is back.', 'n');
  end loop;
end $$;

create or replace function public.make_private_offer(p_kind text, p_seller uuid, p_target text, p_amount numeric) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; c public.companies_public; s public.profiles;
        cur text; name text; rate numeric; price numeric; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'private_offer', 20);
  if p_kind is null or p_kind not in ('company', 'business') or p_seller is null or p_target is null or char_length(p_target) not between 1 and 64 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1250000000 or round(p_amount, 2) <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  price := round(p_amount, 2);
  if p_seller = uid then raise exception 'own_listing' using errcode = 'P0001'; end if;
  select * into s from public.profiles where id = p_seller and deleted_at is null;
  if not found or s.is_bot or private.is_computer(p_seller) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, p_seller) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  if private.same_device(uid, p_seller) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  perform private.offer_expire();
  if p_kind = 'business' then
    select * into l from public.company_listings where id::text = p_target and owner_id = p_seller and status = 'open' and expires_at > now();
    if not found then raise exception 'listing_closed' using errcode = 'P0001'; end if;
    if not private.company_in_band(price, l.value) then raise exception 'company_band' using errcode = 'P0001'; end if;
    cur := l.currency;
    name := l.company_name;
    rate := private.transfer_tax_rate(private.company_tax_country(l));
  else
    select * into c from public.companies_public where owner_id = p_seller and company_key = p_target;
    if not found or not private.are_friends(uid, p_seller) or s.privacy = 'private' then raise exception 'not_found' using errcode = 'P0001'; end if;
    cur := private.wallet_currency(uid);
    name := left(c.name, 60);
    rate := private.transfer_tax_rate(c.country);
  end if;
  if exists (select 1 from public.private_offers where buyer_id = uid and seller_id = p_seller and kind = p_kind and target = p_target and status in ('open', 'countered', 'agreed')) then
    raise exception 'already_offered' using errcode = 'P0001';
  end if;
  if (select count(*) from public.private_offers where buyer_id = uid and status in ('open', 'countered', 'agreed')) >= 10 then
    raise exception 'too_many_offers' using errcode = 'P0001';
  end if;
  if (select count(*) from public.private_offers where seller_id = p_seller and kind = p_kind and target = p_target and status in ('open', 'countered', 'agreed')) >= 6 then
    raise exception 'offers_full' using errcode = 'P0001';
  end if;
  insert into public.private_offers (buyer_id, seller_id, kind, target, title, currency, amount, tax_rate, expires_at)
    values (uid, p_seller, p_kind, p_target, name, cur, price, rate, now() + interval '7 days') returning id into made;
  perform private.offer_hold(made, price);
  perform private.offer_tell(p_seller, made, 'new', 'New private offer',
    private.display_name(uid) || ' offers ' || private.offer_money(p_seller, price) || ' for ' || name || '.', 'good');
  return jsonb_build_object('id', made, 'status', 'open');
end $$;

create or replace function public.answer_private_offer(p_offer uuid, p_action text, p_counter numeric default null, p_sale jsonb default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.private_offers; l public.company_listings; k public.company_profit_records; selling boolean; me text; price numeric;
begin
  if p_offer is null or p_action is null or p_action not in ('accept', 'decline', 'counter', 'accept_counter', 'decline_counter', 'withdraw') then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  select * into o from public.private_offers where id = p_offer and (buyer_id = uid or seller_id = uid);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || o.buyer_id::text, 0));
  perform private.offer_expire();
  select * into o from public.private_offers where id = p_offer for update;
  selling := o.seller_id = uid;
  if selling <> (p_action in ('accept', 'decline', 'counter')) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not (case p_action
       when 'accept' then o.status in ('open', 'agreed')
       when 'decline' then o.status in ('open', 'agreed')
       when 'counter' then o.status = 'open' and o.counter is null
       when 'withdraw' then o.status in ('open', 'countered', 'agreed')
       else o.status = 'countered' end) then
    return jsonb_build_object('status', o.status, 'repeated', true);
  end if;
  me := private.display_name(uid);
  if p_action = 'decline' then
    perform private.offer_close(o.id, 'declined');
    perform private.offer_tell(o.buyer_id, o.id, 'declined', 'Offer declined', me || ' declined your offer for ' || o.title || '. Your money is back.', 'n');
  elsif p_action = 'withdraw' then
    perform private.offer_close(o.id, 'withdrawn');
    perform private.offer_tell(o.seller_id, o.id, 'withdrawn', 'Offer taken back', me || ' took back the offer for ' || o.title || '.', 'n');
  elsif p_action = 'decline_counter' then
    perform private.offer_close(o.id, 'declined');
    perform private.offer_tell(o.seller_id, o.id, 'declined', 'Counter offer declined', me || ' declined your price for ' || o.title || '.', 'n');
  else
    perform private.require_free(uid, 'trade');
    if private.is_blocked_between(o.buyer_id, o.seller_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
    if private.linked(o.buyer_id, o.seller_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
    if p_action = 'counter' then
      if p_counter is null or p_counter <= 0 or p_counter > 1250000000 or round(p_counter, 2) = o.amount or round(p_counter, 2) <= 0 then
        raise exception 'invalid_amount' using errcode = 'P0001';
      end if;
      price := round(p_counter, 2);
      if o.kind = 'business' then
        select * into l from public.company_listings where id::text = o.target;
        if not private.company_in_band(price, l.value) then raise exception 'company_band' using errcode = 'P0001'; end if;
      elsif o.target ~ '^own\.[0-9]{1,18}$' then
        select * into k from public.company_profit_records where owner_id = o.seller_id and company_id = substr(o.target, 5)::bigint;
        if found and not private.company_in_band(price, private.company_value(k)) then raise exception 'company_band' using errcode = 'P0001'; end if;
      end if;
      update public.private_offers set status = 'countered', counter = price where id = o.id;
      perform private.offer_tell(o.buyer_id, o.id, 'countered', 'Counter offer',
        me || ' asks ' || private.offer_money(o.buyer_id, price) || ' for ' || o.title || '.', 'good');
    elsif p_action = 'accept_counter' and o.kind = 'company' then
      perform private.offer_release(o.id);
      update public.private_offers set amount = counter, status = 'agreed' where id = o.id;
      perform private.offer_hold(o.id, o.counter);
      perform private.offer_tell(o.seller_id, o.id, 'agreed', 'Price agreed',
        me || ' accepted your price for ' || o.title || '. The sale completes when you open Offers.', 'good');
    else
      if p_action = 'accept_counter' then update public.private_offers set amount = counter where id = o.id; end if;
      perform private.offer_execute(o.id, p_sale);
      perform private.offer_tell(o.buyer_id, o.id, 'accepted', 'Offer accepted', 'You now own what you offered for: ' || o.title || '.', 'good');
      perform private.offer_tell(o.seller_id, o.id, 'accepted', 'Sold', 'You sold ' || o.title || '.', 'good');
    end if;
  end if;
  select * into o from public.private_offers where id = p_offer;
  return jsonb_build_object('status', o.status, 'repeated', false);
end $$;

create or replace function public.read_private_offers() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.offer_expire();
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', o.id, 'kind', o.kind, 'target', o.target, 'title', o.title, 'selling', o.seller_id = uid, 'status', o.status, 'currency', o.currency,
      'amount', o.amount, 'counter', o.counter, 'otherID', p.id, 'otherName', coalesce(p.display_name, 'A player'),
      'daysLeft', greatest(0, ceil(extract(epoch from o.expires_at - now()) / 86400.0))) order by o.created_at desc)
    from public.private_offers o
    left join public.profiles p on p.id = case when o.seller_id = uid then o.buyer_id else o.seller_id end
   where (o.buyer_id = uid or o.seller_id = uid) and (p.id is null or not private.is_blocked_between(uid, p.id))
     and (o.status in ('open', 'countered', 'agreed') or o.answered_at > now() - interval '7 days')), '[]'::jsonb);
end $$;

create or replace function public.offer_targets(p_player uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.profiles; cur text;
begin
  select * into s from public.profiles where id = p_player and deleted_at is null;
  if not found or p_player = uid or s.is_bot or private.is_computer(p_player) or private.is_blocked_between(uid, p_player) or private.linked(uid, p_player) then
    return jsonb_build_object('currency', private.wallet_currency(uid), 'targets', '[]'::jsonb);
  end if;
  cur := private.wallet_currency(uid);
  return jsonb_build_object('currency', cur, 'targets',
    coalesce((select jsonb_agg(jsonb_build_object('kind', 'business', 'id', l.id::text, 'name', l.company_name, 'trade', l.trade, 'currency', l.currency, 'ask', l.ask,
                                                  'share', l.share) order by l.company_name)
                from public.company_listings l where l.owner_id = p_player and l.status = 'open' and l.expires_at > now()), '[]'::jsonb)
    || case when private.are_friends(uid, p_player) and s.privacy <> 'private' then
       coalesce((select jsonb_agg(jsonb_build_object('kind', 'company', 'id', c.company_key, 'name', left(c.name, 60), 'trade', c.trade, 'currency', cur, 'ask', null,
                                                     'share', 1) order by c.name)
                   from public.companies_public c where c.owner_id = p_player), '[]'::jsonb) else '[]'::jsonb end);
end $$;

create or replace function private.offer_on_block() returns trigger language plpgsql security definer set search_path = '' as $$
declare o public.private_offers;
begin
  for o in select * from public.private_offers
            where status in ('open', 'countered', 'agreed')
              and ((buyer_id = new.blocker_id and seller_id = new.blocked_id) or (buyer_id = new.blocked_id and seller_id = new.blocker_id)) for update loop
    perform private.offer_close(o.id, 'expired');
  end loop;
  return new;
end $$;
drop trigger if exists offer_on_block on public.blocks;
create trigger offer_on_block after insert on public.blocks for each row execute function private.offer_on_block();

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('make_private_offer', 10, 60, true, true), ('answer_private_offer', 20, 200, true, true),
  ('read_private_offers', 30, 2000, false, false), ('offer_targets', 30, 1000, false, false)
on conflict (rpc) do nothing;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$array['buy_company_listing', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'make_private_offer' then r := public.make_private_offer(a ->> 'kind', (a ->> 'seller')::uuid, a ->> 'target', (a ->> 'amount')::numeric);
    when 'answer_private_offer' then r := public.answer_private_offer((a ->> 'offer')::uuid, a ->> 'action', (a ->> 'counter')::numeric, (a ->> 'sale')::jsonb);
$a$;
        exp text := pg_get_functiondef('public.export_my_data()'::regprocedure); emarker text := $a$'pushPlanned', $a$;
begin
  if position('make_private_offer' in ops) = 0 then
    if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
    execute replace(ops, marker, $a$array['make_private_offer', 'answer_private_offer', 'buy_company_listing', $a$);
  end if;
  if position('make_private_offer' in def) = 0 then
    if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
    execute replace(def, dmarker, dadded || dmarker);
  end if;
  if position('privateOffers' in exp) = 0 then
    if position(emarker in exp) = 0 then raise exception 'export_my_data has changed'; end if;
    execute replace(exp, emarker, $a$'privateOffers', private.acct_rows('select * from public.private_offers where buyer_id = $1 or seller_id = $1', uid),
    $a$ || emarker);
  end if;
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-offers', '*/15 * * * *', 'select private.offer_expire()');
  end if;
exception when others then
  raise notice 'pg_cron could not be scheduled: %', sqlerrm;
end $$;

revoke all on function private.offer_money(uuid, numeric), private.offer_tell(uuid, uuid, text, text, text, text), private.offer_hold(uuid, numeric),
  private.offer_release(uuid), private.offer_close(uuid, text), private.offer_expire(), private.offer_execute(uuid, jsonb), private.offer_on_block()
  from public, anon, authenticated;
revoke execute on function public.make_private_offer(text, uuid, text, numeric), public.answer_private_offer(uuid, text, numeric, jsonb), public.read_private_offers(),
  public.offer_targets(uuid) from public, anon;
grant execute on function public.make_private_offer(text, uuid, text, numeric), public.answer_private_offer(uuid, text, numeric, jsonb), public.read_private_offers(),
  public.offer_targets(uuid) to authenticated;
