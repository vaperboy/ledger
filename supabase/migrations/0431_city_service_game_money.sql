create function private.rewrite(fn text, pairs text[]) returns void language plpgsql set search_path = '' as $$
declare def text; i int := 1;
begin
  select pg_get_functiondef(p.oid) into strict def from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname || '.' || p.proname = fn;
  while i < array_length(pairs, 1) loop
    if position(pairs[i] in def) = 0 then raise exception '% has changed: %', fn, pairs[i]; end if;
    def := replace(def, pairs[i], pairs[i + 1]);
    i := i + 2;
  end loop;
  execute def;
end $$;

select private.rewrite('private.city_service_close', array[
  'round(o.price / private.market_fx(private.wallet_currency(provider)))', 'o.price',
  'round(o.price / private.market_fx(private.wallet_currency(payer)))', 'o.price']);
select private.rewrite('public.city_service_advertise', array['/ 100 / private.market_fx(private.wallet_currency(uid))', '/ 100']);
select private.rewrite('public.city_service_approach', array[
  'round(private.city_num(''serviceOfferFee'') / private.market_fx(private.wallet_currency(uid)))', 'round(private.city_num(''serviceOfferFee''))']);
select private.rewrite('private.city_service_deal_tick', array[
  'round(d.price / private.market_fx(private.wallet_currency(d.payer_id)))', 'd.price',
  'round(d.price / private.market_fx(private.wallet_currency(d.provider_id)))', 'd.price']);
select private.rewrite('private.city_agent_sold', array[
  'base := l.price * private.market_fx(l.currency) * m.fee_mille / 1000;', 'base := l.price * m.fee_mille / 1000;',
  'floor(base / private.market_fx(private.wallet_currency(l.seller_id)))', 'floor(base)',
  'floor(base / private.market_fx(private.wallet_currency(m.agent_id)))', 'floor(base)']);
select private.rewrite('public.goods_deal_offer', array[
  'round(private.city_num(''serviceOfferFee'') / private.market_fx(private.wallet_currency(uid)))', 'round(private.city_num(''serviceOfferFee''))']);
select private.rewrite('private.warehouse_space_charge', array[
  'round(p_space.price / private.market_fx(private.wallet_currency(p_tenant)))', 'p_space.price',
  'round(p_space.price / private.market_fx(private.wallet_currency(p_space.owner_id)))', 'p_space.price']);

drop function private.rewrite(text, text[]);
