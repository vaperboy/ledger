create or replace function private.goods_import_landed(p_price numeric, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select round(p_price + coalesce((select t.volume * private.pm_num('trade.freight_regional') + p_price * private.pm_num('trade.handling') + p_price * private.pm_num('trade.duty_' || m.class)
                                      from private.trade_goods t join private.market_goods m on m.good = t.good where t.good = g), 0), 4);
$$;
revoke all on function private.goods_import_landed(numeric, text) from public, anon, authenticated;

do $$
declare def text := pg_get_functiondef('public.goods_market(text)'::regprocedure); marker text := 'private.goods_import_price(x.price, x.import_share)';
begin
  if position('private.goods_import_landed(x.price, x.good)' in def) > 0 then return; end if;
  if position(marker in def) = 0 then raise exception 'goods_market has changed'; end if;
  execute replace(def, marker, 'private.goods_import_landed(x.price, x.good)');
end $$;
