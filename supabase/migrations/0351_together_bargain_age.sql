do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.pm_listing_json(public.player_market_listings)'::regprocedure);
  a := '''good'', l.good,';
  if position(a in def) = 0 then raise exception 'pm_listing_json changed'; end if;
  execute replace(def, a, a || ' ''ageYears'', l.age_years,');

  def := pg_get_functiondef('public.player_market_buy(uuid, uuid, integer, boolean)'::regprocedure);
  a := '''assetIDs'', mapping';
  if position(a in def) = 0 then raise exception 'player_market_buy changed'; end if;
  execute replace(def, a, '''ageYears'', l.age_years, ' || a);
end $$;
