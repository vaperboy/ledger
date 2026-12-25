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

select private.rewrite('public.goods_deal_offer', array[
  'round(private.city_num(''serviceOfferFee'') / private.market_fx(private.wallet_currency(uid)))', 'round(private.city_num(''serviceOfferFee''))']);

drop function private.rewrite(text, text[]);
