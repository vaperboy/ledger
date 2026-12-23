do $$
declare def text := pg_get_functiondef('public.player_market_buy(uuid, uuid, integer, boolean)'::regprocedure);
        buyer text := 'private.debit_player(uid, total, l.currency,';
        seller text := 'private.credit_player(l.seller_id, net, l.currency,';
begin
  if position(buyer in def) = 0 or position(seller in def) = 0 then raise exception 'player_market_buy has changed'; end if;
  execute replace(replace(def, buyer, 'private.debit_player(uid, total, private.wallet_currency(uid),'), seller, 'private.credit_player(l.seller_id, net, private.wallet_currency(l.seller_id),');
end $$;

do $$
declare def text := pg_get_functiondef('private.market_settle(public.market_offers, numeric)'::regprocedure);
        sale text := 'private.settle(l.seller_id, final, l.currency,';
begin
  if position(sale in def) = 0 then raise exception 'market_settle has changed'; end if;
  execute replace(def, sale, 'private.settle(l.seller_id, round(private.fx_convert(final, l.currency, ''NOK''), 2), private.wallet_currency(l.seller_id),');
end $$;

create or replace function private.auction_pay(uid uuid, gm bigint, k text, ref text, label text, meta jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.profiles where id = uid) then return; end if;
  perform private.settle(uid, gm, private.wallet_currency(uid), k, ref, label, meta || jsonb_build_object('gameMoney', gm));
end $$;

create or replace function public.buy_company_listing(p_listing uuid, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; o public.company_offers; fee numeric; tax numeric; cc text; bc text; sc text; buyer_name text; seller_name text; stake boolean;
begin
  perform private.require_free(uid, 'trade');
  if p_listing is null or p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  bc := private.wallet_currency(uid);
  select * into o from public.company_offers where buyer_id = uid and request_id = p_request;
  if found then
    select * into l from public.company_listings where id = o.listing_id;
    return jsonb_build_object('offerID', o.id, 'status', o.status, 'price', o.price, 'fee', o.fee, 'transferTax', o.tax_paid, 'currency', bc, 'share', l.share,
      'name', l.company_name, 'seller', private.display_name(l.owner_id), 'snapshot', l.snapshot, 'repeated', true);
  end if;
  if (select count(*) from public.company_offers where buyer_id = uid and request_id is not null and created_at > now() - interval '1 hour') >= private.pm_num('company.rate_hour') then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  perform private.company_expire();
  select * into l from public.company_listings where id = p_listing for update;
  if not found or private.is_blocked_between(uid, l.owner_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'open' or l.expires_at <= now() then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if l.owner_id = uid or private.linked(uid, l.owner_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if not private.pm_in_band(l.ask, l.value) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  cc := private.company_tax_country(l);
  fee := private.pm_fee(l.ask);
  tax := round(l.ask * private.transfer_tax_rate(cc), 2);
  if not private.wallet_can_pay(uid, l.ask + tax, bc) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  stake := l.share < 1;
  sc := private.wallet_currency(l.owner_id);
  buyer_name := private.display_name(uid);
  seller_name := private.display_name(l.owner_id);
  insert into public.company_offers (listing_id, buyer_id, price, status, request_id, fee, tax_paid, answered_at, delivered_at)
    values (l.id, uid, l.ask, 'accepted', p_request, fee, tax, now(), now()) returning * into o;
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  perform private.settle(uid, -(o.price + tax), bc, case when stake then 'company_stake_purchase' else 'company_purchase' end, o.id::text,
    case when stake then 'Bought ' || round(l.share * 100) || '% of ' || l.company_name || ' from ' || seller_name else 'Bought ' || l.company_name || ' from ' || seller_name end,
    jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'share', l.share, 'snapshot', l.snapshot));
  perform private.settle(l.owner_id, o.price - fee, sc, case when stake then 'company_stake_sale' else 'company_sale' end, o.id::text,
    case when stake then 'Sold ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name else 'Sold ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('offerID', o.id, 'listingKey', l.company_key, 'price', o.price, 'fee', fee, 'received', o.price - fee, 'buyer', buyer_name, 'name', l.company_name,
                       'share', l.share, 'transferTax', tax));
  perform private.treasury_post(cc, tax, 'company_transfer_tax', l.id::text);
  return jsonb_build_object('offerID', o.id, 'status', 'accepted', 'price', o.price, 'fee', fee, 'transferTax', tax, 'currency', bc, 'share', l.share,
    'name', l.company_name, 'seller', seller_name, 'snapshot', l.snapshot, 'repeated', false);
end $$;
