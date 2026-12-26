do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.goods_deal_offer(text, uuid, text, uuid, integer)'::regprocedure);
  a := 'round(private.city_num(''serviceOfferFee'') / private.market_fx(private.wallet_currency(uid)))';
  if position(a in def) = 0 then raise exception 'goods_deal_offer changed'; end if;
  execute replace(def, a, 'round(private.city_num(''serviceOfferFee''))');
end $$;
