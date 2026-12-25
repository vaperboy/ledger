create or replace function private.pm_rent_cash(tenant uuid, cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select case
    when exists (select 1 from private.computer_players where user_id = tenant and resident) then greatest(0, round(private.town_cash(tenant) / private.market_fx(cur), 2))
    when private.is_computer(tenant) then null
    else greatest(0, private.money_balance(tenant)) end;
$$;

create function private.town_rent_paid() returns trigger language plpgsql security definer set search_path = '' as $$
declare nok numeric;
begin
  if new.amount < 0 and new.kind = 'pm_rent_paid' and exists (select 1 from private.computer_players where user_id = new.recipient_id and resident) then
    nok := round(-new.amount * private.market_fx(new.currency), 2);
    update private.computer_players set cash = greatest(0, cash - round(nok / private.town_fx(new.recipient_id), 2)) where user_id = new.recipient_id;
    insert into private.town_ledger (user_id, kind, nok) values (new.recipient_id, 'rent', -nok);
    perform private.town_board(new.recipient_id);
  end if;
  return new;
end $$;
create trigger town_rent_paid after insert on public.settlements for each row execute function private.town_rent_paid();

create function private.town_rent() returns int language plpgsql security definer set search_path = '' as $$
declare l public.player_market_listings; who uuid; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_role text := current_setting('request.jwt.claim.role', true);
begin
  for l in select * from public.player_market_listings m
            where m.status = 'live' and m.kind = 'buildingForRent' and m.design is not null and m.quantity > 0 and m.expires_at > now()
              and m.created_at <= now() - make_interval(hours => private.city_num('townRentWaitHours')::int)
              and m.unit_price <= m.base_price * 1.1 and not private.is_computer(m.seller_id)
              and not exists (select 1 from public.player_market_leases s join private.computer_players c on c.user_id = s.tenant_id where s.landlord_id = m.seller_id and s.status = 'active')
            order by m.created_at, m.id loop
    select c.user_id into who from private.computer_players c
     where c.resident and not c.paused and c.country_code = l.country_code
       and private.town_cash(c.user_id) >= 3 * l.unit_price * private.market_fx(l.currency)
       and not exists (select 1 from public.player_market_leases s where s.tenant_id = c.user_id and s.status = 'active')
     order by private.city_hash(l.id::text || c.cp_key), c.cp_key limit 1;
    continue when who is null;
    continue when exists (select 1 from public.player_market_leases s join private.computer_players c on c.user_id = s.tenant_id where s.landlord_id = l.seller_id and s.status = 'active');
    begin
      perform set_config('request.jwt.claim.sub', who::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
      perform public.player_market_start_lease(l.id, gen_random_uuid());
      n := n + 1;
    exception when sqlstate 'P0001' then
      raise notice 'town rent skipped: %', sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claim.role', coalesce(was_role, ''), true);
  return n;
end $$;

revoke all on function private.pm_rent_cash(uuid, text), private.town_rent_paid(), private.town_rent() from public, anon, authenticated;
