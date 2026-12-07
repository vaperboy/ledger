create or replace function public.desk_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.desk_expire();
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', q.id, 'role', q.role, 'kind', q.kind, 'status', q.status, 'companyKey', q.mine, 'partyKey', q.party, 'otherName', q.other, 'fromBot', q.bot,
      'otherID', q.other_id, 'otherPerson', private.display_name(q.other_id),
      'product', q.product, 'currency', q.currency, 'quantity', q.quantity, 'price', q.price, 'counter', q.counter_price,
      'units', q.units, 'discount', q.discount, 'weeks', q.weeks, 'generosity', q.generosity, 'need', q.need, 'payWeeks', q.pay_weeks, 'reliability', q.reliability, 'share', q.share, 'trade', q.trade)
      order by q.changed_at)
    from (select r.*, 'seller' as role, r.seller_key as mine, r.buyer_id::text || ':' || r.buyer_key as party, r.buyer_name as other, bp.is_bot as bot, r.buyer_id as other_id
            from public.desk_requests r join public.profiles bp on bp.id = r.buyer_id
           where r.seller_id = uid and (r.seller_seen_at is null or r.seller_seen_at < r.changed_at) and bp.deleted_at is null
          union all
          select r.*, 'buyer', r.buyer_key, r.seller_id::text || ':' || r.seller_key,
                 coalesce((select c.name from public.companies_public c where c.owner_id = r.seller_id and c.company_key = r.seller_key), private.display_name(r.seller_id)), sp.is_bot,
                 r.seller_id
            from public.desk_requests r join public.profiles sp on sp.id = r.seller_id
           where r.buyer_id = uid and r.buyer_seen_at < r.changed_at
          order by changed_at limit 100) q), '[]'::jsonb);
end $$;
