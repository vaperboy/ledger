\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000000);
  return u;
end $$;

create function pg_temp.seen(p_after bigint, p_ref text) returns boolean language sql as $$
  select exists (select 1 from jsonb_array_elements(public.live_since(p_after, array['city:NO.oslo']) -> 'events') e where e ->> 'topic' = 'city:NO.oslo' and e ->> 'ref' = p_ref);
$$;

do $$
declare ann uuid := pg_temp.mk('Ann Street'); ben uuid := pg_temp.mk('Ben Street'); cat uuid := pg_temp.mk('Cat Street'); eve uuid := pg_temp.mk('Eve Street');
  places text[]; street text; got jsonb; u uuid; i int := 0;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select array_agg(id) into places from (select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds x where x.place_id = p.id) order by p.block, p.lot limit 3) f;
  select private.city_street_of(address) into street from public.city_places where id = places[1];
  if street = '' or street ~ '[0-9]' then raise exception 'street name: %', street; end if;
  begin
    perform public.city_street_vote('NO', 'oslo', street);
    raise exception 'a player with no place voted';
  exception when others then if sqlerrm <> 'no_place_here' then raise; end if; end;
  foreach u in array array[ann, ben, cat] loop
    i := i + 1;
    perform pg_temp.as_user(u);
    perform public.city_buy(gen_random_uuid(), places[i]);
    perform public.city_street_vote('NO', 'oslo', street);
    perform public.city_street_vote('NO', 'oslo', street);
  end loop;
  got := public.city_street('NO', 'oslo');
  if (got -> 'tally' -> 0 ->> 'votes')::int <> 3 then raise exception 'one vote each: %', got; end if;
  if got ->> 'winner' is not null then raise exception 'winner before the month ends: %', got; end if;
  begin
    perform public.city_street_vote('NO', 'oslo', 'No Such Street');
    raise exception 'voted for a street that is not there';
  exception when others then if sqlerrm <> 'not_found' then raise; end if; end;
  update public.city_street_votes set month = (date_trunc('month', now() at time zone 'utc') - interval '1 month')::date;
  perform pg_temp.as_user(eve);
  got := public.city_street('NO', 'oslo');
  if got -> 'winner' ->> 'street' <> street or (got ->> 'canVote')::boolean then raise exception 'last month: %', got; end if;
end $$;
