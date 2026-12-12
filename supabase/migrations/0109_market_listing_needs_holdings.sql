insert into public.player_market_rules (key, value, minimum, maximum) values ('holdings.enforce', 0, 0, 1) on conflict (key) do nothing;

create function private.listing_holdings_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare synced timestamptz; held bigint; sold bigint; listed bigint; k text; kp text[];
begin
  if private.pm_num('holdings.enforce') < 1 then return new; end if;
  select a.updated_at into synced from public.player_accounts a where a.owner_id = new.seller_id;
  if synced is null then raise exception 'not_held' using errcode = 'P0001'; end if;
  if new.kind = 'goods' then
    select coalesce(sum(h.quantity), 0) into held from public.player_holdings h where h.owner_id = new.seller_id and h.kind = 'stockLot' and h.good = new.good;
    select coalesce(sum(t.quantity), 0) into sold from public.player_market_trades t
     where t.seller_id = new.seller_id and t.kind = 'goods' and t.subject = 'good:' || new.good and t.created_at >= synced;
    select coalesce(sum(l.quantity), 0) into listed from public.player_market_listings l
     where l.seller_id = new.seller_id and l.status = 'live' and l.kind = 'goods' and l.good = new.good and l.id <> new.id;
    if new.quantity > held - sold - listed then raise exception 'not_held' using errcode = 'P0001'; end if;
  else
    foreach k in array new.asset_keys loop
      kp := string_to_array(k, ':');
      if not exists (select 1 from public.player_holdings h where h.owner_id = new.seller_id and h.kind = kp[1] and h.item_id = kp[2]::bigint) then
        raise exception 'not_held' using errcode = 'P0001';
      end if;
    end loop;
    if exists (select 1 from public.player_market_listings l where l.seller_id = new.seller_id and l.status = 'sold' and l.asset_keys && new.asset_keys and l.closed_at >= synced) then
      raise exception 'not_held' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;
revoke all on function private.listing_holdings_guard() from public, anon, authenticated;

create trigger player_market_listings_holdings before insert on public.player_market_listings
  for each row execute function private.listing_holdings_guard();
