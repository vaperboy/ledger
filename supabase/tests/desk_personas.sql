create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, last_seen_at) values (u, nm, true, now() - interval '40 days', now());
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Works', 'Factory', 'Oslo', 'NO');
  return u;
end $$;

create temp table persona_cast (k text primary key, id uuid);
grant select on persona_cast to authenticated;
insert into persona_cast select 's', pg_temp.mk_player('Sela Seller');
insert into persona_cast select 'b', pg_temp.mk_player('Bram Buyer');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from persona_cast where k = $1 $$;

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b'); r jsonb; vid uuid; e jsonb;
begin
  perform pg_temp.as_user(b);
  vid := public.send_desk_request('volume', s, 'own.1', 'own.1', '', 0, null, 6, 0.05, 8, 0, 0.9, 0, '');
  perform pg_temp.as_user(s);
  r := public.desk_inbox();
  select x into e from jsonb_array_elements(r) x where x ->> 'id' = vid::text;
  if e is null then raise exception 'request missing: %', r; end if;
  if e ->> 'otherID' <> b::text then raise exception 'seller sees the wrong buyer id: %', e; end if;
  if e ->> 'otherPerson' <> 'Bram Buyer' then raise exception 'seller sees no buyer person: %', e; end if;
  if e ->> 'otherName' <> 'Bram Buyer Works' then raise exception 'company name changed: %', e; end if;
  if exists (select 1 from jsonb_array_elements(r) x where coalesce(x ->> 'otherPerson', '') = '' or coalesce(x ->> 'otherID', '') = '') then
    raise exception 'an anonymous row: %', r;
  end if;
  perform public.answer_desk_request(vid, 'accept');
  perform pg_temp.as_user(b);
  select x into e from jsonb_array_elements(public.desk_inbox()) x where x ->> 'id' = vid::text and x ->> 'role' = 'buyer';
  if e ->> 'otherID' <> s::text or e ->> 'otherPerson' <> 'Sela Seller' then raise exception 'buyer sees no seller person: %', e; end if;
end $$;
