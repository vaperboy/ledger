create or replace function private.cp_try_list(p_kind text, cc text, g text, assets jsonb, qty int, price numeric, term int, bundle jsonb, base numeric) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if p_kind = 'goods' then return false; end if;
  perform public.player_market_create(p_kind, cc, g, assets, qty, price, term, bundle, base, gen_random_uuid());
  return true;
exception when others then
  if sqlerrm in ('too_many_listings', 'outside_band', 'not_held', 'already_listed') then
    raise warning 'computer player listing skipped: %', sqlerrm;
    return false;
  end if;
  raise;
end $$;

update public.player_market_listings set status = 'withdrawn'
 where kind = 'goods' and status = 'live' and private.is_computer(seller_id);

create function public.goods_deal_take(p_company text, p_listing uuid, p_quantity int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings; mine text; d public.goods_deals;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  mine := private.city_service_company(uid, p_company);
  select * into l from public.player_market_listings where id = p_listing and kind = 'goods' for update;
  if not found or private.is_computer(l.seller_id) then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  if l.seller_id = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  select * into d from public.goods_deals where buyer_id = uid and buyer_company = p_company and good = l.good and seller_id = l.seller_id and status = 'live';
  if found then return private.goods_deal_json(d); end if;
  if l.status <> 'live' or l.expires_at <= now() then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, l.seller_id) then raise exception 'muted' using errcode = 'P0001'; end if;
  if private.linked(uid, l.seller_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if p_quantity is null or p_quantity < 1 then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_quantity > l.quantity then raise exception 'cannot_deliver' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.city_trade_uses u where u.trade = mine and u.good = l.good) then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  perform private.goods_deal_end(g.id, 'buyer') from public.goods_deals g where g.buyer_id = uid and g.buyer_company = p_company and g.good = l.good and g.status = 'live';
  insert into public.goods_deals (seller_id, seller_company, buyer_id, buyer_company, good, quantity, unit_price, currency, status, answered_at, next_due)
    values (l.seller_id,
            coalesce((select c.company_key from public.companies_public c where c.owner_id = l.seller_id order by c.company_key limit 1), 'own'),
            uid, p_company, l.good, p_quantity, l.unit_price, l.currency, 'live', now(), now() + make_interval(days => private.city_num('dealDeliveryDays')::int))
    returning * into d;
  if not private.goods_deal_deliver(d.id) then raise exception 'cannot_deliver' using errcode = 'P0001'; end if;
  perform private.city_service_tell(l.seller_id, 'city_service_answer', 'Weekly supply agreed', 'A business now buys from you every week. Keep the goods listed.', d.id::text || ':take', 'bid');
  select * into d from public.goods_deals where id = d.id;
  return private.goods_deal_json(d);
end $$;

revoke all on function public.goods_deal_take(text, uuid, int) from public, anon;
grant execute on function public.goods_deal_take(text, uuid, int) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest)
  select 'goods_deal_take', per_minute, per_day, needs_apple, needs_attest from private.gate_rules where rpc = 'goods_deal_answer';

do $$
declare def text := pg_get_functiondef('public.goods_market(text)'::regprocedure);
        head text := 'declare uid uuid := private.require_player(); cur text;';
begin
  if position(head in def) = 0 then raise exception 'goods_market has changed'; end if;
  def := replace(replace(def, 'public.goods_market(', 'public.goods_prices_public('), head, 'declare cur text;');
  execute def;
end $$;

revoke all on function public.goods_prices_public(text) from public;
grant execute on function public.goods_prices_public(text) to anon, authenticated;
