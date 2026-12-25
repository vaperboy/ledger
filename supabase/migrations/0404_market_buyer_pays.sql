CREATE OR REPLACE FUNCTION private.market_settle(o market_offers, final numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.market_listings; seller_name text; buyer_name text; other public.market_offers; amount numeric; pays boolean;
begin
  select * into l from public.market_listings where id = o.listing_id for update;
  if l.status <> 'active' then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  seller_name := private.display_name(l.seller_id);
  buyer_name := private.display_name(o.buyer_id);
  amount := round(private.fx_convert(final, l.currency, 'NOK'), 2);
  pays := amount > 0 and not private.is_computer(o.buyer_id) and not exists (select 1 from public.profiles p where p.id = o.buyer_id and p.is_bot);
  if pays then
    perform pg_advisory_xact_lock(hashtextextended('wallet:' || o.buyer_id::text, 0));
    if not private.wallet_can_pay(o.buyer_id, amount, 'NOK') then
      raise exception '%', case when auth.uid() = o.buyer_id then 'insufficient_funds' else 'buyer_cannot_pay' end using errcode = 'P0001';
    end if;
    perform private.settle(o.buyer_id, -amount, private.wallet_currency(o.buyer_id), 'property_hold', o.id::text || ':market', 'Marketplace: ' || l.title,
      jsonb_build_object('amount', amount, 'dealID', o.id, 'listingID', l.id));
    perform private.settle(o.buyer_id, 0, private.wallet_currency(o.buyer_id), 'property_release', o.id::text || ':market', 'Marketplace: held money used',
      jsonb_build_object('amount', amount, 'dealID', o.id, 'listingID', l.id));
  end if;
  update public.market_listings set status = 'sold', buyer_id = o.buyer_id, sold_price = final, closed_at = now() where id = l.id;
  update public.market_offers set status = 'accepted', final_price = final, answered_at = coalesce(answered_at, now()), closed_at = now() where id = o.id;
  perform private.settle(l.seller_id, amount, private.wallet_currency(l.seller_id), 'market_sale', o.id::text || ':sale',
    buyer_name || ' bought ' || l.title || ' for ' || private.market_money(final, l.currency) || '.',
    jsonb_build_object('dealID', o.id, 'listingID', l.id, 'itemID', l.item ->> 'id', 'title', 'Sold: ' || l.title, 'tone', 'good'));
  perform private.settle(o.buyer_id, 0, l.currency, 'market_purchase', o.id::text || ':buy',
    'You bought ' || l.title || ' from ' || seller_name || ' for ' || private.market_money(final, l.currency) || '. It is in your inventory.',
    jsonb_build_object('dealID', o.id, 'listingID', l.id, 'price', final, 'item', l.item || jsonb_build_object('title', l.title, 'kind', l.kind),
                       'title', 'Bought: ' || l.title, 'tone', 'good', 'seller', seller_name));
  for other in select * from public.market_offers where listing_id = l.id and status in ('pending', 'discussing') and id <> o.id for update loop
    update public.market_offers set status = 'closed', closed_at = now() where id = other.id;
    perform private.market_refund(other, l.title || ' was sold to someone else. Your money is back.', 'sold');
  end loop;
  return jsonb_build_object('status', 'accepted', 'dealID', o.id, 'price', final);
end $function$;
