create function private.push_on_rivalry() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid;
begin
  if tg_op = 'INSERT' then
    if new.b_owner is distinct from auth.uid() and not private.is_computer(new.b_owner) then
      perform private.push_to(new.b_owner, 'city', 'A contest for your shop', 'Open Map to answer it.', 'rivalry:' || new.id, 'map');
    end if;
    return new;
  end if;
  if old.status = 'asked' and new.status = 'running' and new.a_owner is distinct from auth.uid() and not private.is_computer(new.a_owner) then
    perform private.push_to(new.a_owner, 'city', 'Your contest has started', 'Open Map to follow the week.', 'rivalry:' || new.id || ':on', 'map');
  end if;
  if old.status = 'running' and new.status = 'done' then
    foreach who in array array[new.a_owner, new.b_owner] loop
      if who is distinct from auth.uid() and not private.is_computer(who) and private.together_alive(who) then
        perform private.push_to(who, 'city', case when new.winner = who then 'You won the contest' else 'The contest is over' end, 'Open Map to see the week.', 'rivalry:' || new.id || ':done', 'map');
      end if;
    end loop;
  end if;
  return new;
end $$;
create trigger push_on_rivalry after insert or update on private.city_rivalries for each row execute function private.push_on_rivalry();

create function private.push_on_party_gift() returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid;
begin
  if new.gift is null or (tg_op = 'UPDATE' and old.gift is not null) then return new; end if;
  select owner_id into owner from public.city_holds where place_id = new.place_id;
  if owner is not null and owner is distinct from auth.uid() and not private.is_computer(owner) then
    perform private.push_to(owner, 'city', 'A gift for your opening', 'Open Map to see it.', 'party:' || new.place_id || ':' || extract(epoch from new.opened_at)::bigint, 'map');
  end if;
  return new;
end $$;
create trigger push_on_party_gift after insert or update on private.city_party for each row execute function private.push_on_party_gift();

revoke all on function private.push_on_rivalry(), private.push_on_party_gift() from public, anon, authenticated;
