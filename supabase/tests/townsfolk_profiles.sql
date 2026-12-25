\ir fixtures/market.sql
\ir fixtures/town.sql

do $$
declare t uuid; ann uuid := pg_temp.mk('Ann Reads'); ben uuid := pg_temp.mk('Ben Reads'); j jsonb; a jsonb; b jsonb;
begin
  perform pg_temp.world();
  t := pg_temp.resident(0);
  perform pg_temp.hold(t, 'Bakery');
  perform pg_temp.as_user(ann);
  j := public.view_profile(t);
  if j ->> 'lastSeen' is not null or (j ->> 'placesHeld')::int <> 1 or j ->> 'about' <> 'Trades in Oslo: bakery.' or (j ->> 'level')::int < 1 then raise exception 'profile %', j; end if;
  if j ?| array['computer', 'resident', 'isBot'] then raise exception 'the profile gives it away: %', j; end if;
  a := public.city_companies('NO');
  if not exists (select 1 from jsonb_array_elements(a) x where x ->> 'trade' = 'Bakery' and x ->> 'city' = 'Oslo' and x ->> 'owner' = private.display_name(t)) then raise exception 'the rival is missing: %', a; end if;
  if exists (select 1 from jsonb_array_elements(a) x where x ?| array['computer', 'resident', 'cash', 'profit']) then raise exception 'private figure shown'; end if;
  perform pg_temp.as_user(ben);
  b := public.city_companies('NO');
  if a <> b then raise exception 'two players read different rivals: % %', a, b; end if;
end $$;
