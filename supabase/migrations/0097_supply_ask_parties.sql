create or replace function public.send_desk_request(p_kind text, p_seller uuid, p_seller_key text, p_buyer_key text, p_product text, p_quantity int, p_price numeric,
    p_units numeric, p_discount numeric, p_weeks int, p_pay int, p_reliability numeric, p_share numeric, p_trade text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); me public.companies_public; l public.supply_listings; made uuid; why text; buyer text;
begin
  if p_kind not in ('supply', 'volume', 'account') or p_seller is null or coalesce(p_seller_key, '') = '' or coalesce(p_buyer_key, '') = '' then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p_seller = uid then raise exception 'own_company' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'desk_request', 60);
  perform private.desk_expire();
  if private.is_blocked_between(uid, p_seller) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, p_seller) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  select * into me from public.companies_public where owner_id = uid and company_key = p_buyer_key;
  if not found and p_kind <> 'supply' then raise exception 'not_found' using errcode = 'P0001'; end if;
  buyer := left(coalesce(me.name, private.display_name(uid), ''), 60);
  if p_kind = 'supply' then
    if not exists (select 1 from public.profiles p where p.id = p_seller and p.deleted_at is null) then raise exception 'not_found' using errcode = 'P0001'; end if;
  elsif not exists (select 1 from public.companies_public c join public.profiles p on p.id = c.owner_id
                     where c.owner_id = p_seller and c.company_key = p_seller_key and p.deleted_at is null) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  if (select count(*) from public.desk_requests where buyer_id = uid and status in ('pending', 'countered')) >= 30 then raise exception 'too_many_requests' using errcode = 'P0001'; end if;
  if exists (select 1 from public.desk_requests where buyer_id = uid and buyer_key = p_buyer_key and seller_id = p_seller and seller_key = p_seller_key
                and kind = p_kind and product = coalesce(case when p_kind = 'supply' then p_product end, '') and status in ('pending', 'countered')) then
    raise exception 'already_requested' using errcode = 'P0001';
  end if;
  if p_kind = 'supply' then
    if p_quantity is null or p_quantity not between 1 and 1000000 or p_price is null or p_price <= 0 or p_weeks is null or p_weeks not between 1 and 156 then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
    select * into l from public.supply_listings s where s.owner_id = p_seller and s.company_key = p_seller_key and s.line_id = p_product and not s.stopped;
    if not found then raise exception 'no_listing' using errcode = 'P0001'; end if;
    if p_price < private.supply_unit_price(l) * 0.5 or p_price > private.supply_unit_price(l) * 2 then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if exists (select 1 from public.supply_contracts k where k.buyer_id = uid and k.supplier_id = p_seller and k.end_reason = 'buyerEnded'
                                                         and k.ended_at > now() - interval '14 days') then
      raise exception 'too_soon' using errcode = 'P0001';
    end if;
    why := private.supply_availability(l, uid, p_quantity);
    if why <> 'available' then raise exception 'listing_%', why using errcode = 'P0001'; end if;
    insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, product, currency, quantity, price, weeks, listing_id)
      values ('supply', p_seller, p_seller_key, uid, p_buyer_key, buyer, p_product, l.currency, p_quantity, round(p_price, 2), p_weeks, l.id)
      returning id into made;
  else
    if (select count(*) from public.desk_requests where seller_id = p_seller and seller_key = p_seller_key and kind <> 'supply' and status = 'pending') >= 3 then
      raise exception 'requests_full' using errcode = 'P0001';
    end if;
    if p_kind = 'volume' then
      if p_units is null or p_units < 1 or p_units > 100000 or p_weeks is null or p_weeks not between 1 and 156 or p_pay is null or p_pay not between 0 and 26
         or p_discount is null or p_discount not between -0.2 and 0.4 or p_reliability is null or p_reliability not between 0 and 1 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, units, discount, weeks, pay_weeks, reliability)
        values ('volume', p_seller, p_seller_key, uid, p_buyer_key, buyer, round(p_units, 1), round(p_discount, 2), p_weeks, p_pay, round(p_reliability, 2))
        returning id into made;
    else
      if p_share is null or p_share <= 0 or p_share > 0.3 or coalesce(p_trade, '') = '' or char_length(p_trade) > 40 then
        raise exception 'invalid_request' using errcode = 'P0001';
      end if;
      insert into public.desk_requests (kind, seller_id, seller_key, buyer_id, buyer_key, buyer_name, share, trade)
        values ('account', p_seller, p_seller_key, uid, p_buyer_key, buyer, round(p_share, 2), p_trade)
        returning id into made;
    end if;
  end if;
  perform private.pulse('u:' || p_seller::text, 'desk', made::text);
  return made;
end $$;
