create function private.push_quiet(p_user uuid, p_at timestamptz) returns boolean language sql stable security definer set search_path = '' as $$
  select extract(hour from p_at at time zone private.push_zone(p_user)) >= 22 or extract(hour from p_at at time zone private.push_zone(p_user)) < 8;
$$;

create or replace function public.claim_push_batch(p_limit int default 100) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n int := least(greatest(coalesce(p_limit, 100), 1), 500); out jsonb;
begin
  perform private.push_release(now());
  with picked as (
    select o.id from public.push_outbox o
     where o.sent_at is null and o.released_at > now() - interval '1 day' and o.attempts < 3
       and (o.claimed_at is null or o.claimed_at < now() - interval '5 minutes')
       and not private.push_quiet(o.user_id, now())
     order by o.id limit n for update skip locked),
  marked as (
    update public.push_outbox o set claimed_at = now(), attempts = o.attempts + 1
      from picked where o.id = picked.id
    returning o.id, o.user_id, o.category, o.title, o.body, o.page)
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'user_id', m.user_id, 'category', m.category, 'title', m.title, 'body', m.body, 'page', m.page) order by m.id), '[]'::jsonb)
    into out from marked m;
  return out;
end $$;

create function private.push_event(p_user uuid, p_category text, p_title text, p_body text, p_key text, p_page text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null or p_user is not distinct from auth.uid() or private.is_computer(p_user) or not private.together_alive(p_user) then return; end if;
  perform private.push_to(p_user, p_category, p_title, p_body, p_key, p_page);
end $$;

create function private.push_on_look_bid() returns trigger language plpgsql security definer set search_path = '' as $$
declare l public.look_listings;
begin
  select * into l from public.look_listings where id = new.listing_id;
  if l.seller_id is distinct from new.bidder_id then
    perform private.push_event(l.seller_id, 'auction', 'A bid on your ' || private.look_noun(l.look_id), new.amount || ' gold. Open Marketplace to see it.', 'lookbid:' || l.id);
  end if;
  return new;
end $$;
create trigger push_on_look_bid after insert on private.look_bids for each row execute function private.push_on_look_bid();

create function private.push_on_funded() returns trigger language plpgsql security definer set search_path = '' as $$
declare who uuid; what text;
begin
  select label into what from private.funding_kinds where kind = new.kind;
  for who in select g.funder_id from private.city_pledges g where g.funding_id = new.id and g.refunded_at is null and g.funder_id is not null
             union select new.owner_id where new.owner_id is not null loop
    perform private.push_event(who, 'city', 'Funding goal reached', what || ': work starts. Open Map to see it.', 'funded:' || new.id, 'map');
  end loop;
  return new;
end $$;
create trigger push_on_funded after update of status on private.city_funding for each row
  when (old.status = 'open' and new.status = 'funded') execute function private.push_on_funded();

create function private.push_funding_invite(p_to uuid, p_from uuid, p_ref text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_event(p_to, 'city', private.push_safe(private.display_name(p_from), 'A player') || ' invites you to fund', 'Open Map to see the project.',
    'fundinvite:' || p_ref || ':' || p_from, 'map');
end $$;

create function private.push_on_funding_invite() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_funding_invite(new.to_id, new.from_id, new.ref);
  return new;
end $$;
create trigger push_on_funding_invite after insert on private.funding_invites for each row execute function private.push_on_funding_invite();

do $$
declare
  def text := pg_get_functiondef('public.funding_invite(uuid,uuid)'::regprocedure);
  marker text := $a$return jsonb_build_object('id', f.id, 'invited', p_friend);$a$;
begin
  if position(marker in def) = 0 then raise exception 'funding_invite has changed: the answer was not found'; end if;
  execute replace(def, marker, E'perform private.push_funding_invite(p_friend, uid, f.id::text);\n  ' || marker);
end $$;

create function private.push_on_floor() returns trigger language plpgsql security definer set search_path = '' as $$
declare spot text;
begin
  if tg_op = 'DELETE' then
    if old.tenant_id is not null then
      spot := old.place_id || ':' || old.level || ':' || old.part || ':' || extract(epoch from old.since)::bigint;
      perform private.push_event(old.tenant_id, 'contracts', 'Your floor lease ended', 'Open Map to find another.', 'floorend:' || spot, 'map');
      perform private.push_event(old.landlord_id, 'contracts', 'A tenant has left', 'A floor is empty. Open Map to let it again.', 'floorend:' || spot, 'map');
    end if;
    return old;
  end if;
  spot := new.place_id || ':' || new.level || ':' || new.part || ':' || extract(epoch from new.since)::bigint;
  if old.tenant_id is null and new.tenant_id is not null then
    perform private.push_event(new.landlord_id, 'contracts', 'A floor was rented', 'A player moved in. Open Map to see it.', 'floorin:' || spot, 'map');
  end if;
  if old.notice_at is null and new.notice_at is not null then
    perform private.push_event(new.tenant_id, 'contracts', 'Notice on your floor', 'Your landlord gave notice. Open Map to see the date.', 'floornotice:' || spot, 'map');
  end if;
  if new.tenant_id is not null and new.missed > old.missed then
    perform private.push_event(new.tenant_id, 'contracts', 'Rent not paid', 'You owe floor rent. Open Map to see it.', 'floorrent:' || spot || ':' || new.missed, 'map');
    perform private.push_event(new.landlord_id, 'contracts', 'A tenant did not pay', 'Floor rent is unpaid. Open Map to see it.', 'floorrent:' || spot || ':' || new.missed, 'map');
  end if;
  return new;
end $$;
create trigger push_on_floor after update or delete on private.building_floors for each row execute function private.push_on_floor();

create function private.push_on_centre_unit() returns trigger language plpgsql security definer set search_path = '' as $$
declare unit private.city_centre_units; owner uuid; spot text;
begin
  if tg_op = 'DELETE' then unit := old; else unit := new; end if;
  select owner_id into owner from public.city_holds where place_id = unit.place_id;
  spot := unit.place_id || ':' || unit.unit || ':' || extract(epoch from unit.since)::bigint;
  if tg_op = 'DELETE' then
    perform private.push_event(unit.tenant_id, 'contracts', 'You left a shopping centre', 'Open Map to find another place.', 'centreend:' || spot, 'map');
    perform private.push_event(owner, 'contracts', 'A centre tenant has left', 'Open Map to see the empty unit.', 'centreend:' || spot, 'map');
  elsif new.missed > old.missed then
    perform private.push_event(unit.tenant_id, 'contracts', 'Rent not paid', 'You owe centre rent. Open Map to see it.', 'centrerent:' || spot || ':' || new.missed, 'map');
    perform private.push_event(owner, 'contracts', 'A tenant did not pay', 'Centre rent is unpaid. Open Map to see it.', 'centrerent:' || spot || ':' || new.missed, 'map');
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
create trigger push_on_centre_unit after update or delete on private.city_centre_units for each row execute function private.push_on_centre_unit();

create function private.push_on_rent_missed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_event(new.tenant_id, 'contracts', 'Rent not paid', 'You owe rent. Open Marketplace to see the lease.', 'leaserent:' || new.id || ':' || new.periods_settled);
  perform private.push_event(new.landlord_id, 'contracts', 'A tenant did not pay', 'Rent is unpaid. Open Marketplace to see the lease.', 'leaserent:' || new.id || ':' || new.periods_settled);
  return new;
end $$;
create trigger push_on_rent_missed after update on public.player_market_leases for each row
  when (new.missed_payments > old.missed_payments) execute function private.push_on_rent_missed();

create function private.push_on_city_rent() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.push_event(new.owner_id, 'contracts', 'Rent not paid', 'You owe rent on a leased place. Open Map to see it.',
    'cityrent:' || new.place_id || ':' || extract(epoch from new.since)::bigint || ':' || new.missed, 'map');
  return new;
end $$;
create trigger push_on_city_rent after update of missed on public.city_holds for each row
  when (new.missed > old.missed) execute function private.push_on_city_rent();

create function private.push_on_opening() returns trigger language plpgsql security definer set search_path = '' as $$
declare p public.city_places; who uuid;
begin
  if new.company_since is null or new.source = 'saved' or new.company_since < now() - interval '1 day' then return new; end if;
  if tg_op = 'UPDATE' and new.company_since is not distinct from old.company_since then return new; end if;
  select * into p from public.city_places where id = new.place_id;
  for who in select distinct h.owner_id from public.city_holds h join public.city_places q on q.id = h.place_id
              where q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.block = p.block and h.owner_id <> new.owner_id loop
    continue when private.is_blocked_between(who, new.owner_id) or private.linked(who, new.owner_id);
    perform private.push_event(who, 'city', 'An opening party next door', 'Open Map to visit it.', 'opening:' || new.place_id || ':' || extract(epoch from new.company_since)::bigint, 'map');
  end loop;
  return new;
end $$;
create trigger push_on_opening after insert or update on public.city_holds for each row execute function private.push_on_opening();

create function private.push_on_road_verdict() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if private.together_alive(new.owner_id) and not private.is_computer(new.owner_id) then
    perform private.push_to(new.owner_id, 'property', 'Your case is decided', 'Open Map to see the result.', 'verdict:' || new.id, 'map');
  end if;
  return new;
end $$;
create trigger push_on_road_verdict after update on private.road_takings for each row
  when (old.status = 'sued' and new.status in ('paid', 'more')) execute function private.push_on_road_verdict();

revoke all on function private.push_quiet(uuid, timestamptz), private.push_event(uuid, text, text, text, text, text), private.push_on_look_bid(), private.push_on_funded(),
  private.push_funding_invite(uuid, uuid, text), private.push_on_funding_invite(), private.push_on_floor(), private.push_on_centre_unit(),
  private.push_on_rent_missed(), private.push_on_city_rent(), private.push_on_opening(), private.push_on_road_verdict() from public, anon, authenticated;
