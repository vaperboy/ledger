insert into public.player_market_rules (key, value, minimum, maximum) values ('grace.block_big', 1, 0, 1) on conflict (key) do nothing;

create function private.in_grace(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select a.grace_week > 0 from public.player_accounts a where a.owner_id = uid), false);
$$;

create function private.grace_trade_guard() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.buyer_id is not null and new.kind <> 'goods' and private.pm_num('grace.block_big') >= 1 and private.in_grace(new.buyer_id) then
    raise exception 'in_grace' using errcode = 'P0001';
  end if;
  return new;
end $$;

create function private.grace_lease_guard() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if private.pm_num('grace.block_big') >= 1 and private.in_grace(new.tenant_id) then
    raise exception 'in_grace' using errcode = 'P0001';
  end if;
  return new;
end $$;

revoke all on function private.in_grace(uuid), private.grace_trade_guard(), private.grace_lease_guard() from public, anon, authenticated;

create trigger player_market_trades_grace before insert on public.player_market_trades for each row execute function private.grace_trade_guard();
create trigger player_market_leases_grace before insert on public.player_market_leases for each row execute function private.grace_lease_guard();
