alter policy player_market_listings_read on public.player_market_listings
  using (seller_id = (select auth.uid())
         or (status = 'live' and expires_at > now() and (method <> 'private' or to_id = (select auth.uid()))));

revoke select on public.player_market_listings from anon, authenticated;
grant select (id, seller_id, request_id, kind, country_code, currency, good, assets, bundle, asset_keys, base_price, quantity_listed, quantity, unit_price,
  lease_term_months, status, created_at, expires_at, renewed_at, closed_at, age_years, design, home, method, to_id, top_bid, leader_offer, ends_at, due_at,
  forced, package, debt, bargain, bargain_company) on public.player_market_listings to authenticated;
