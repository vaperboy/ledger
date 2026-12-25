create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  return u;
end $$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if position(code in msg) = 0 then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare bad text;
begin
  foreach bad in array array[E'fu\u0441k you', E'you c\u200bunt', E'\uff46\uff55\uff43\uff4b off', E'sh\u00adit', E'n\u0430zi'] loop
    if not private.bad_text(bad) then raise exception 'slipped past: %', bad; end if;
  end loop;
  foreach bad in array array['Good morning', 'Scunthorpe bakery', 'Привет, как дела', 'Blåbær og fløte'] loop
    if private.bad_text(bad) then raise exception 'wrongly refused: %', bad; end if;
  end loop;
  if private.name_problem(E'\u0430dmin') is null then raise exception 'a look-alike admin name passed'; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Tess Text'); b uuid := pg_temp.mk('Tom Text'); t text;
begin
  insert into public.association_clubs (id, name, monthly_fee, discount_cap, standards, owner_id, owner_name, needs_approval, min_level)
    values ('pg.test000002', 'Open Group', 0, 0.05, '{}', b, 'Tom', false, 0);
  perform pg_temp.as_user(a);
  perform pg_temp.fails('select public.join_club(''pg.test000002'', ''own.1'', ''Fuck shop'', ''Oslo'', ''NO'')', 'text_not_allowed');
  perform pg_temp.fails('select public.join_club(''pg.test000002'', ''own.1'', ''Bakery'', ''Cuntville, you cunt'', ''NO'')', 'text_not_allowed');
  perform pg_temp.fails(format('insert into public.hosted_events (host_id, country_code, city_id, kind, colour, place, held_on, stands, cost) values (%L, ''NO'', ''oslo'', ''gala'', 1, ''fuck this hall'', current_date + 5, 1, 1)', a), 'text_not_allowed');
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (a, 'k1', 'Firm', 'fuck', 'you cunt', 'NO');
  if exists (select 1 from public.companies_public where owner_id = a and (private.bad_text(city) or private.bad_text(trade))) then raise exception 'company words shown to others'; end if;

  insert into public.friendships (requester_id, addressee_id, status) values (a, b, 'accepted');
  t := 'friend:' || least(a, b) || ':' || greatest(a, b);
  perform public.send_chat(t, 'figures', 'meet me outside', '{}'::jsonb, 'cheat-text-001');
  if not exists (select 1 from jsonb_array_elements(private.written_by(a, b)) e where e ->> 'kind' = 'chat' and e ->> 'text' = 'meet me outside') then
    raise exception 'a moderator cannot see the reported message';
  end if;
end $$;
