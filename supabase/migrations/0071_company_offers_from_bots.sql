alter table public.company_listings add column if not exists share numeric(5, 4) not null default 1;
alter table public.company_listings drop constraint if exists company_listings_share_check;
alter table public.company_listings add constraint company_listings_share_check check (share > 0 and share <= 1);

drop function if exists public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb);
create or replace function public.publish_company_listing(p_company_key text, p_name text, p_trade text, p_country text, p_currency text, p_value numeric,
    p_ask numeric, p_days int, p_snapshot jsonb, p_share numeric) returns void
language plpgsql security definer set search_path = '' as $$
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

create or replace function public.company_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.company_expire();
  return jsonb_build_object(
    'myLinkKey', coalesce((select link_key from public.profiles where id = uid), ''),
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'linkKey', coalesce(p.link_key, ''),
        'isFriend', private.are_friends(uid, l.owner_id), 'currency', l.currency, 'value', l.value, 'ask', l.ask, 'share', l.share,
        'daysLeft', greatest(0, ceil(extract(epoch from l.expires_at - now()) / 86400.0)), 'snapshot', l.snapshot) order by l.ask, l.id)
      from public.company_listings l join public.profiles p on p.id = l.owner_id
     where l.status = 'open' and l.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, l.owner_id)), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object(
        'id', o.id, 'companyKey', l.company_key, 'name', p.display_name, 'profileCode', p.code, 'price', o.price, 'currency', l.currency) order by o.created_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id join public.profiles p on p.id = o.buyer_id
     where l.owner_id = uid and o.status = 'pending' and o.delivered_at is null), '[]'::jsonb),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', l.company_name, 'price', o.price, 'currency', l.currency) order by o.answered_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id
     where o.buyer_id = uid and o.status in ('declined', 'expired') and o.seen_at is null), '[]'::jsonb),
    'sold', coalesce((select jsonb_agg(l.company_key) from public.company_listings l
                       where l.owner_id = uid and l.status = 'sold' and l.share >= 1 and l.sold_seen_at is null), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(l.company_key) from public.company_listings l where l.owner_id = uid and l.status = 'open'), '[]'::jsonb),
    'offered', coalesce((select jsonb_agg(o.listing_id) from public.company_offers o where o.buyer_id = uid and o.status = 'pending'), '[]'::jsonb));
end $$;

create or replace function private.real_players() returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.profiles where not is_bot and adult_confirmed and deleted_at is null and last_seen_at > now() - interval '14 days';
$$;

create or replace function private.bot_offer_rate(base numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select base / (1 + private.real_players() / 30.0);
$$;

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

create or replace function private.bot_trade(hour_key bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.bot_company_offers(hour_key);
end $$;

revoke execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb, numeric), public.company_market() from public, anon;
grant execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb, numeric), public.company_market() to authenticated;
