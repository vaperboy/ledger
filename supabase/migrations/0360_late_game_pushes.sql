create function private.push_on_sponsorship() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_to(new.recipient_id, 'money', private.push_safe(private.display_name(new.sponsor_id), 'A player') || ' sponsors you',
    'Open Rankings to see it.', 'sponsor:' || new.id, 'rankings');
  return new;
end $$;
create trigger push_on_sponsorship after insert on public.sponsorships for each row execute function private.push_on_sponsorship();

create function private.push_on_event_stand() returns trigger language plpgsql security definer set search_path = '' as $$
declare host uuid;
begin
  select host_id into host from public.hosted_events where id = new.event_id;
  if host is not null and host <> new.owner_id then
    perform private.push_to(host, 'city', 'A stand was taken at your event', private.push_safe(new.name, 'A company') || ' will be there.',
      'stand:' || new.event_id || ':' || new.owner_id, 'map');
  end if;
  return new;
end $$;
create trigger push_on_event_stand after insert on public.event_stands for each row execute function private.push_on_event_stand();

create function private.push_on_landmark_open() returns trigger language plpgsql security definer set search_path = '' as $$
declare funder uuid;
begin
  for funder in select distinct m.funder_id from private.city_pledges m where m.funding_id = new.funding_id and m.refunded_at is null and m.funder_id is not null loop
    perform private.push_to(funder, 'city', 'The ' || new.kind || ' you funded is open', 'Open the Map to see it.', 'landmark:' || new.id, 'map');
  end loop;
  return new;
end $$;
create trigger push_on_landmark_open after update on public.landmarks for each row
  when (old.opened_at is null and new.opened_at is not null) execute function private.push_on_landmark_open();

create function private.push_on_museum_visit() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_to(new.owner_id, 'property', 'A visitor came to your museum', 'Open My home to see it.', 'museumvisit:' || new.day, 'homes');
  return new;
end $$;
create trigger push_on_museum_visit after insert on public.museum_visits for each row execute function private.push_on_museum_visit();

revoke all on function private.push_on_sponsorship(), private.push_on_event_stand(), private.push_on_landmark_open(), private.push_on_museum_visit() from public, anon, authenticated;
