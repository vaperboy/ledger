create or replace function public.answer_company_offer(p_offer uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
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
  elsif o.buyer_cash < o.price + tax or o.cash_at < now() - interval '3 days' then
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

revoke execute on function public.answer_company_offer(uuid, boolean) from public, anon;
grant execute on function public.answer_company_offer(uuid, boolean) to authenticated;
