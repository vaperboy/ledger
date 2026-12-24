do $$
begin
  if (select count(*) from public.city_trades) <> (select count(distinct trade) from public.city_trades) then raise exception 'a trade has two places'; end if;
  if (select count(*) from public.city_trades where trade in ('pharmacy', 'optician', 'vet', 'nursery', 'carehome', 'florist', 'butcher', 'bookshop', 'jeweller', 'bikeshop', 'phonerepair', 'pub', 'icecream', 'cinema', 'theatre', 'recycling', 'moving', 'solar', 'printer')) <> 19 then raise exception 'a new trade has no place in the city'; end if;
  if (select count(*) from public.player_market_base_prices where country_code = 'NO' and subject like 'model:eq.cinema.%') <> 5 then raise exception 'cinema equipment has no price'; end if;
  if not exists (select 1 from private.market_goods where good = 'model:eq.pharmacy.dispense' and class = 'durable') then raise exception 'new equipment is not a market good'; end if;
end $$;
