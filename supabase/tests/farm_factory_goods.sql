do $$
declare new_goods text[] := array['potatoes','fruit','rice','citrus','coffee','vegetables','greens','dates','tea','avocados','sugarcane','wool','soybeans','maize','machineParts','boat'];
begin
  if (select count(*) from private.market_goods where good = any(new_goods)) <> 16 then raise exception 'new farm and factory goods are missing'; end if;
  if (select class from private.market_goods where good = 'wool') <> 'raw' or (select class from private.market_goods where good = 'machineParts') <> 'processed'
     or (select class from private.market_goods where good = 'boat') <> 'finished' then raise exception 'new goods have the wrong price class'; end if;
  if exists (select 1 from public.player_market_countries c cross join unnest(new_goods) g
              where not exists (select 1 from public.player_market_base_prices b where b.country_code = c.code and b.subject = 'good:' || g and b.price > 0)
                 or not exists (select 1 from private.goods_prices p where p.country_code = c.code and p.good = g and p.baseline >= 1)) then
    raise exception 'a new good has no price or demand in some country';
  end if;
  if (select price from public.player_market_base_prices where country_code = 'NO' and subject = 'good:machineParts') <> 380 then raise exception 'server base price differs from the catalogue'; end if;
  if (select baseline from private.goods_prices where country_code = 'NO' and good = 'potatoes') <> trunc(40000 * 5.5 / 4) then raise exception 'server demand differs from household demand in the game'; end if;
  if (select output_quantity from private.computer_player_recipes where output = 'machineParts') <> 105 then raise exception 'computer players lack the new recipes'; end if;
end $$;
