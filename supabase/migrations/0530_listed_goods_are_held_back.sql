create or replace function private.pm_trim_goods_listings(uid uuid, g text, excess bigint) returns void language plpgsql security definer set search_path = '' as $$
declare l public.player_market_listings; need bigint := excess; cut bigint;
begin
  for l in select * from public.player_market_listings where seller_id = uid and status = 'live' and kind = 'goods' and good = g order by created_at desc, id desc for update loop
    exit when need <= 0;
    cut := least(need, l.quantity);
    update public.player_market_listings set quantity = quantity - cut,
      status = case when quantity - cut = 0 then 'withdrawn' else status end,
      closed_at = case when quantity - cut = 0 then now() else closed_at end where id = l.id;
    perform private.pm_note(uid, 0, l.currency, 'offer_note', l.id::text || ':trim:' || txid_current(), 'Your listing got smaller. You no longer have all the goods.',
      jsonb_build_object('listingID', l.id, 'good', l.good, 'quantity', cut, 'title', 'Listing changed', 'tone', 'n'));
    need := need - cut;
  end loop;
end $$;
revoke all on function private.pm_trim_goods_listings(uuid, text, bigint) from public, anon, authenticated;

create or replace function private.holdings_reconcile(uid uuid, items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e jsonb; k text; iid bigint; g text; val numeric; h public.player_holdings; fresh jsonb := '[]'::jsonb; n_removed int := 0;
        phone_total numeric; server_total numeric; listed numeric; pending numeric; allowed numeric; goods text[]; reg jsonb;
begin
  update public.player_holdings x set trade_id = null
   where x.owner_id = uid and x.trade_id is not null
     and exists (select 1 from public.settlements s where s.recipient_id = uid and s.ref = x.trade_id::text || ':buy' and s.claimed_at is not null);
  for e in select * from jsonb_array_elements(items) loop
    k := e ->> 'kind';
    continue when k = 'stockLot';
    iid := (e ->> 'id')::numeric::bigint;
    val := coalesce((e ->> 'value')::numeric, 0);
    select * into h from public.player_holdings where owner_id = uid and kind = k and item_id = iid;
    if found then
      if h.model is null and private.holding_model(e) is not null then update public.player_holdings set model = private.holding_model(e) where owner_id = uid and kind = k and item_id = iid; end if;
      if val < h.value then update public.player_holdings set value = round(val, 2) where owner_id = uid and kind = k and item_id = iid; end if;
    else
      fresh := fresh || jsonb_build_array(e);
    end if;
  end loop;
  for h in select * from public.player_holdings x where x.owner_id = uid and x.kind <> 'stockLot' and x.trade_id is null loop
    continue when exists (select 1 from jsonb_array_elements(items) y where y ->> 'kind' = h.kind and (y ->> 'id')::numeric::bigint = h.item_id);
    continue when exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status in ('live', 'agreed') and l.asset_keys && array[h.kind || ':' || h.item_id]);
    delete from public.player_holdings where owner_id = uid and kind = h.kind and item_id = h.item_id;
    insert into public.holding_retired (owner_id, kind, item_id) values (uid, h.kind, h.item_id) on conflict do nothing;
    n_removed := n_removed + 1;
  end loop;
  select coalesce(array_agg(distinct x.g), '{}') into goods from (
    select e2 ->> 'good' as g from jsonb_array_elements(items) e2 where e2 ->> 'kind' = 'stockLot'
    union select h2.good from public.player_holdings h2 where h2.owner_id = uid and h2.kind = 'stockLot' union select d.good from private.delivered_out d where d.owner_id = uid) x where x.g is not null;
  foreach g in array goods loop
    select coalesce(sum((y ->> 'quantity')::numeric), 0) into phone_total from jsonb_array_elements(items) y where y ->> 'kind' = 'stockLot' and y ->> 'good' = g;
    select coalesce(sum(quantity), 0) into server_total from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g;
    select coalesce(sum(quantity), 0) into pending from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g and trade_id is not null;
    select coalesce(sum(l.quantity), 0) into listed from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.kind = 'goods' and l.good = g;
    allowed := private.delivered_net(uid, g, phone_total + pending, server_total);
    if listed > allowed then perform private.pm_trim_goods_listings(uid, g, (listed - greatest(allowed, 0))::bigint); end if;
    if allowed < server_total then
      perform private.holding_take_stock(uid, g, (server_total - allowed)::bigint);
    elsif allowed > server_total then
      val := coalesce((select sum((y ->> 'value')::numeric) / nullif(sum((y ->> 'quantity')::numeric), 0) from jsonb_array_elements(items) y where y ->> 'kind' = 'stockLot' and y ->> 'good' = g), 0);
      fresh := fresh || jsonb_build_array(jsonb_build_object('kind', 'stockLot', 'id', nextval('private.holding_ids'), 'good', g, 'quantity', allowed - server_total, 'value', round(val * (allowed - server_total), 2)));
    end if;
  end loop;
  reg := case when jsonb_array_length(fresh) > 0 then private.holdings_register(uid, fresh) else jsonb_build_object('accepted', 0, 'rejected', 0) end;
  return reg || jsonb_build_object('removed', n_removed);
end $function$;
