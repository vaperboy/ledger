insert into public.player_market_rules (key, value, minimum, maximum) values ('bargain.share', 0.7, 0.5, 1), ('bargain.days', 3, 1, 14) on conflict (key) do nothing;
alter table public.player_market_listings add column bargain boolean not null default false;

create table private.city_gifts (gift text primary key, price bigint not null check (price > 0));
insert into private.city_gifts (gift, price) values ('flowers', 500), ('balloons', 800), ('cake', 1200), ('plant', 2000);
create table private.city_party (
  place_id text not null references public.city_places (id) on delete cascade,
  opened_at timestamptz not null,
  guest_id uuid not null references public.profiles (id) on delete cascade,
  gift text references private.city_gifts (gift),
  at timestamptz not null default now(),
  primary key (place_id, opened_at, guest_id)
);
create index city_party_guest on private.city_party (guest_id);
create table private.city_rivalries (
  id uuid primary key default gen_random_uuid(),
  a_place text not null references public.city_places (id) on delete cascade,
  b_place text not null references public.city_places (id) on delete cascade,
  a_owner uuid not null references public.profiles (id) on delete cascade,
  b_owner uuid not null references public.profiles (id) on delete cascade,
  trade text not null,
  status text not null default 'asked' check (status in ('asked', 'running', 'done', 'declined')),
  a_guests bigint not null default 0,
  b_guests bigint not null default 0,
  winner uuid,
  asked_at timestamptz not null default now(),
  ends_at timestamptz,
  counted int not null default 0,
  check (a_owner <> b_owner)
);
create index city_rivalries_a on private.city_rivalries (a_owner, status);
create index city_rivalries_b on private.city_rivalries (b_owner, status);
create index city_rivalries_a_place on private.city_rivalries (a_place);
create index city_rivalries_b_place on private.city_rivalries (b_place);
create index city_party_gift on private.city_party (gift);
alter table private.city_gifts enable row level security;
alter table private.city_party enable row level security;
alter table private.city_rivalries enable row level security;
revoke all on private.city_gifts, private.city_party, private.city_rivalries from public, anon, authenticated;

create function private.opening(uid uuid, p_place text) returns public.city_holds language plpgsql stable security definer set search_path = '' as $$
declare h public.city_holds; p public.city_places;
begin
  select * into h from public.city_holds where place_id = p_place;
  if not found or h.company_since is null or h.company_since < now() - make_interval(days => private.city_num('partyDays')::int) then
    raise exception 'no_party' using errcode = 'P0001';
  end if;
  select * into p from public.city_places where id = p_place;
  if h.owner_id = uid or private.linked(uid, h.owner_id) or private.same_device(uid, h.owner_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, h.owner_id) or not exists (select 1 from public.city_holds m join public.city_places q on q.id = m.place_id
       where m.owner_id = uid and q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  return h;
end $$;

create function public.party_list(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); fresh timestamptz := now() - make_interval(days => private.city_num('partyDays')::int);
begin
  return jsonb_build_object(
    'near', (select coalesce(jsonb_agg(jsonb_build_object('placeID', p.id, 'address', p.address, 'company', f.name, 'trade', private.city_trade_id(f.trade),
          'owner', private.display_name(h.owner_id), 'openedAt', extract(epoch from h.company_since), 'visited', g.guest_id is not null, 'gift', g.gift) order by h.company_since desc, p.id), '[]'::jsonb)
        from public.city_holds h join public.city_places p on p.id = h.place_id
        join public.companies_public f on f.owner_id = h.owner_id and f.company_key = h.company_key
        left join private.city_party g on g.place_id = h.place_id and g.opened_at = h.company_since and g.guest_id = uid
       where p.country_code = p_country and p.city_id = p_city and h.company_since > fresh and h.owner_id <> uid and h.source <> 'saved'
         and not private.is_blocked_between(uid, h.owner_id) and not private.linked(uid, h.owner_id)
         and p.area in (select q.area from public.city_holds m join public.city_places q on q.id = m.place_id where m.owner_id = uid and q.country_code = p_country and q.city_id = p_city)),
    'mine', (select coalesce(jsonb_agg(jsonb_build_object('placeID', h.place_id,
          'visits', (select count(*) from private.city_party g where g.place_id = h.place_id and g.opened_at = h.company_since),
          'gifts', (select coalesce(jsonb_agg(jsonb_build_object('name', private.display_name(g.guest_id), 'gift', g.gift) order by g.at), '[]'::jsonb)
                     from private.city_party g where g.place_id = h.place_id and g.opened_at = h.company_since and g.gift is not null)) order by h.place_id), '[]'::jsonb)
        from public.city_holds h join public.city_places p on p.id = h.place_id where h.owner_id = uid and p.country_code = p_country and p.city_id = p_city and h.company_since > fresh),
    'gifts', (select jsonb_agg(jsonb_build_object('gift', gift, 'price', price) order by price) from private.city_gifts));
end $$;

create function public.party_visit(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds;
begin
  h := private.opening(uid, p_place);
  insert into private.city_party (place_id, opened_at, guest_id) values (p_place, h.company_since, uid) on conflict do nothing;
  return jsonb_build_object('placeID', p_place, 'visits', (select count(*) from private.city_party where place_id = p_place and opened_at = h.company_since));
end $$;

create function public.party_gift(p_key uuid, p_place text, p_gift text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; g private.city_gifts; done jsonb; args jsonb := jsonb_build_object('place', p_place, 'gift', p_gift);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'party_gift', args);
  if done is not null then return done; end if;
  h := private.opening(uid, p_place);
  select * into g from private.city_gifts where gift = p_gift;
  if not found then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if exists (select 1 from private.city_party where place_id = p_place and opened_at = h.company_since and guest_id = uid and gift is not null) then
    raise exception 'already_sent' using errcode = 'P0001';
  end if;
  if not private.city_can_pay(uid, g.price) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  insert into private.city_party (place_id, opened_at, guest_id, gift) values (p_place, h.company_since, uid, p_gift)
    on conflict (place_id, opened_at, guest_id) do update set gift = excluded.gift;
  perform private.city_note(uid, -g.price, 'city_gift', 'Opening gift sent', p.address || '.', p_place, jsonb_build_object('tone', 'n'));
  perform private.treasury_post(p.country_code, g.price, 'city_gift', p_place);
  perform private.city_note(h.owner_id, 0, 'city_news', 'An opening gift', private.display_name(uid) || ' sent ' || p_gift || ' to ' || p.address || '.', p_place, jsonb_build_object('tone', 'good'));
  return private.city_remember(uid, p_key, 'party_gift', args, jsonb_build_object('placeID', p_place, 'gift', p_gift, 'charged', g.price));
end $$;

create function private.rival_trade(p_place text, p_owner uuid) returns text language sql stable security definer set search_path = '' as $$
  select private.city_trade_id(f.trade) from public.city_holds h join public.companies_public f on f.owner_id = h.owner_id and f.company_key = h.company_key
   where h.place_id = p_place and h.owner_id = p_owner;
$$;

create function private.rivalry_guests(p_rivalry uuid, p_place text, p_owner uuid, p_trade text, p_day int) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce((select p.footfall::bigint * 3 * case f.price_level when -1 then 115 when 1 then 85 else 100 end
        * (85 + private.city_hash(p_rivalry::text || p_place || p_day) % 31) / 1000000
      from public.city_holds h join public.city_places p on p.id = h.place_id
      join public.companies_public f on f.owner_id = h.owner_id and f.company_key = h.company_key
     where h.place_id = p_place and h.owner_id = p_owner and private.city_trade_id(f.trade) = p_trade), 0);
$$;

create function private.rivalry_count(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r private.city_rivalries; d int; upto int;
begin
  select * into r from private.city_rivalries where id = p_id for update;
  if not found or r.status <> 'running' then return; end if;
  upto := least(7, floor(extract(epoch from now() - (r.ends_at - private.game_days(7))) / extract(epoch from private.game_days(1))))::int;
  for d in r.counted + 1 .. upto loop
    update private.city_rivalries set counted = d, a_guests = a_guests + private.rivalry_guests(r.id, r.a_place, r.a_owner, r.trade, d),
      b_guests = b_guests + private.rivalry_guests(r.id, r.b_place, r.b_owner, r.trade, d) where id = r.id;
  end loop;
end $$;

create function private.rivalry_close(p_id uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r private.city_rivalries; won uuid; who uuid;
begin
  perform private.rivalry_count(p_id);
  select * into r from private.city_rivalries where id = p_id for update;
  if not found or r.status <> 'running' or r.ends_at > now() then return; end if;
  won := case when r.a_guests > r.b_guests then r.a_owner when r.b_guests > r.a_guests then r.b_owner end;
  update private.city_rivalries set status = 'done', winner = won where id = r.id;
  foreach who in array array[r.a_owner, r.b_owner] loop
    perform private.city_note(who, 0, 'city_news', 'Contest over',
      case when won is null then 'The contest ended level.' when won = who then 'You won. A window sticker is yours.' else 'The other shop had more guests.' end,
      case when who = r.a_owner then r.a_place else r.b_place end, jsonb_build_object('tone', case when won = who then 'good' else 'n' end)) where private.together_alive(who);
  end loop;
end $$;

create function private.rivalry_json(uid uuid, r private.city_rivalries) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', r.id, 'status', r.status, 'trade', r.trade, 'mine', case when uid = r.a_owner then r.a_place else r.b_place end,
    'theirs', case when uid = r.a_owner then r.b_place else r.a_place end, 'them', private.display_name(case when uid = r.a_owner then r.b_owner else r.a_owner end),
    'myGuests', case when uid = r.a_owner then r.a_guests else r.b_guests end, 'theirGuests', case when uid = r.a_owner then r.b_guests else r.a_guests end,
    'asked', uid = r.b_owner and r.status = 'asked', 'endsAt', extract(epoch from r.ends_at), 'won', r.winner = uid,
    'stickerUntil', case when r.winner = uid then extract(epoch from r.ends_at + private.game_days(private.city_num('stickerDays')::int)) end);
$$;

create function public.rivalry_ask(p_my_place text, p_their_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); them uuid; mine text; r private.city_rivalries; a public.city_places; b public.city_places;
begin
  perform private.city_user_lock(uid);
  select owner_id into them from public.city_holds where place_id = p_their_place;
  mine := private.rival_trade(p_my_place, uid);
  select * into a from public.city_places where id = p_my_place;
  select * into b from public.city_places where id = p_their_place;
  if them is null or mine is null or a.city_id is distinct from b.city_id or a.country_code is distinct from b.country_code or private.rival_trade(p_their_place, them) is distinct from mine then
    raise exception 'not_same_trade' using errcode = 'P0001';
  end if;
  if private.is_computer(them) then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform private.sale_people(them, uid);
  select * into r from private.city_rivalries where status in ('asked', 'running') and a_place = p_my_place and b_place = p_their_place;
  if found then return private.rivalry_json(uid, r); end if;
  if exists (select 1 from private.city_rivalries x where (x.status = 'running' or (x.status = 'asked' and x.asked_at > now() - interval '3 days'))
              and (p_my_place in (x.a_place, x.b_place) or p_their_place in (x.a_place, x.b_place))) then
    raise exception 'rivalry_busy' using errcode = 'P0001';
  end if;
  insert into private.city_rivalries (a_place, b_place, a_owner, b_owner, trade) values (p_my_place, p_their_place, uid, them, mine) returning * into r;
  perform private.city_note(them, 0, 'city_news', 'A contest', private.display_name(uid) || ' asks for a week of most guests.', p_their_place, jsonb_build_object('tone', 'n', 'rivalryID', r.id));
  return private.rivalry_json(uid, r);
end $$;

create function public.rivalry_answer(p_id uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r private.city_rivalries;
begin
  select * into r from private.city_rivalries where id = p_id and b_owner = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if r.status <> 'asked' then return private.rivalry_json(uid, r); end if;
  if r.asked_at < now() - interval '3 days' then raise exception 'closed' using errcode = 'P0001'; end if;
  if p_accept then
    update private.city_rivalries set status = 'running', ends_at = now() + private.game_days(7) where id = r.id returning * into r;
  else
    update private.city_rivalries set status = 'declined' where id = r.id returning * into r;
  end if;
  return private.rivalry_json(uid, r);
end $$;

create function public.rivalry_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); x record;
begin
  for x in select id from private.city_rivalries where uid in (a_owner, b_owner) and status = 'running' loop
    perform private.rivalry_close(x.id);
  end loop;
  return coalesce((select jsonb_agg(private.rivalry_json(uid, r) order by r.asked_at desc) from
    (select * from private.city_rivalries where uid in (a_owner, b_owner) and status <> 'declined' order by asked_at desc limit 20) r), '[]'::jsonb);
end $$;

create function public.bargain_sell(p_request uuid, p_company_key text, p_kind text, p_country text, p_good text, p_assets jsonb, p_quantity int, p_price numeric, p_age_years numeric default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made uuid; l public.player_market_listings; reference numeric;
begin
  if p_request is null or p_company_key is null or p_kind is null or p_kind not in ('goods', 'equipmentOrVehicle') then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  if exists (select 1 from public.companies_public where owner_id = uid and company_key = p_company_key) then raise exception 'company_open' using errcode = 'P0001'; end if;
  select * into l from public.player_market_listings where seller_id = uid and request_id = p_request;
  if found then return private.pm_listing_json(l) || jsonb_build_object('duplicate', true); end if;
  made := (public.player_market_create(p_kind, p_country, p_good, p_assets, p_quantity, p_price, null,
    case when p_kind = 'equipmentOrVehicle' and coalesce(p_age_years, 0) > 0 then jsonb_build_object('ageYears', p_age_years) end, null, p_request) ->> 'id')::uuid;
  select * into l from public.player_market_listings where id = made;
  reference := private.pm_reference_server(l.country_code, private.pm_subject(l.kind, l.good), l.age_years);
  if l.kind = 'equipmentOrVehicle' then reference := reference * jsonb_array_length(l.assets); end if;
  if l.unit_price > reference * private.pm_num('bargain.share') + 0.005 then
    raise exception 'not_a_bargain' using errcode = 'P0001', detail = round(reference * private.pm_num('bargain.share'), 2)::text;
  end if;
  update public.player_market_listings set bargain = true, expires_at = now() + make_interval(days => private.pm_num('bargain.days')::int) where id = made returning * into l;
  return private.pm_listing_json(l) || jsonb_build_object('duplicate', false);
end $$;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.pm_listing_json(public.player_market_listings)'::regprocedure);
  a := '''status'', l.status,';
  if position(a in def) = 0 then raise exception 'pm_listing_json changed'; end if;
  execute replace(def, a, a || ' ''bargain'', l.bargain,');
end $$;

revoke all on function private.opening(uuid, text), private.rival_trade(text, uuid), private.rivalry_guests(uuid, text, uuid, text, int), private.rivalry_count(uuid), private.rivalry_close(uuid), private.rivalry_json(uuid, private.city_rivalries) from public, anon, authenticated;
revoke execute on function public.party_list(text, text), public.party_visit(text), public.party_gift(uuid, text, text), public.rivalry_ask(text, text), public.rivalry_answer(uuid, boolean),
  public.rivalry_mine(), public.bargain_sell(uuid, text, text, text, text, jsonb, int, numeric, numeric) from public, anon, authenticated;
grant execute on function public.party_list(text, text), public.party_visit(text), public.party_gift(uuid, text, text), public.rivalry_ask(text, text), public.rivalry_answer(uuid, boolean),
  public.rivalry_mine(), public.bargain_sell(uuid, text, text, text, text, jsonb, int, numeric, numeric) to authenticated;
