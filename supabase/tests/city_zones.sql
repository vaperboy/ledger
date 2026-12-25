\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age interval default '40 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - age, now());
  perform pg_temp.fund(u, 1000000000000);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.mix(h bigint, line text) returns bigint language plpgsql as $$
declare b bytea := convert_to(line || E'\n', 'UTF8'); i int;
begin
  for i in 0 .. length(b) - 1 loop h := (h * 131 + get_byte(b, i)) % 2147483647; end loop;
  return h;
end $$;

create function pg_temp.verdicts(expected bigint) returns void language plpgsql as $$
declare h bigint := 7; c record; a int; cat record; m int;
begin
  for c in select * from (values (1, 'NO', 'oslo'), (2, 'NO', 'small'), (3, 'DE', 'muc'), (4, 'JP', 'tyo'), (5, 'UK', 'lon')) v (n, cc, city) order by n loop
    for a in 0 .. 5 loop
      for cat in select category from public.city_categories order by category collate "C" loop
        foreach m in array array[40, 250, 650, 5000] loop
          h := pg_temp.mix(h, coalesce(private.city_refusal(c.cc, c.city, a, cat.category, m, private.city_side(m)), 'ok'));
        end loop;
      end loop;
    end loop;
  end loop;
  if h <> expected then raise exception 'server verdicts differ from the app: %', h; end if;
end $$;

create function pg_temp.computers(cc text) returns void language sql as $$
  insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash)
    select pg_temp.mk('Computer ' || cc || n), 'cp-' || cc || '-' || n, cc, n - 1, 0.5, 0 from generate_series(1, 2) n;
$$;

create function pg_temp.firms(cc text, p_city text, expected bigint) returns void language plpgsql as $$
declare h bigint := 7; f record;
begin
  perform private.city_fill_one(cc, p_city);
  for f in select k.place_id, t.trade from private.city_fake k join public.city_places p on p.id = k.place_id join public.city_holds d on d.place_id = k.place_id
             join public.companies_public c on c.owner_id = d.owner_id and c.company_key = k.company_key join public.city_trades t on t.name = c.trade
            where p.country_code = cc and p.city_id = p_city order by k.place_id collate "C" loop
    h := pg_temp.mix(h, f.place_id || ':' || f.trade);
  end loop;
  if h <> expected then raise exception 'server firms of % differ from the app: %', p_city, h; end if;
end $$;

create function pg_temp.put(u uuid, place text) returns void language sql as $$
  insert into public.city_holds (place_id, owner_id, tenure, source, billed_until, empty_since) values (place, u, 'own', (select case when p.starter then 'saved' else 'city' end from public.city_places p where p.id = place), now() + interval '400 days', now());
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Zone'); boss uuid := pg_temp.mk('Zone Boss'); old text; home text; yard text; beside text; s1 text; s2 text; said text; r jsonb; a int; n int; m int;
  bal numeric; town record; blocks int; border int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.verdicts(1983805675);
  perform pg_temp.computers('NO');
  perform pg_temp.computers('UK');
  perform pg_temp.firms('NO', 'oslo', 1960863717);
  perform private.city_open('UK', 'lon', 0);
  perform pg_temp.firms('UK', 'lon', 1723035569);

  for town in select * from public.city_cities loop
    for a in 0 .. 5 loop perform private.city_open(town.country_code, town.city_id, a); end loop;
    for r in select jsonb_build_object('area', p.area, 'blocks', x.blocks, 'used', count(*) filter (where p.role in ('home', 'public', 'firm')),
                      'ready', count(*) filter (where p.role = 'ready'), 'plot', count(*) filter (where p.role = 'plot'), 'all', count(*))
               from public.city_places p join public.city_areas x on x.country_code = p.country_code and x.city_id = p.city_id and x.area = p.area
              where p.country_code = town.country_code and p.city_id = town.city_id and p.block < private.city_initial(town.country_code, town.city_id, p.area) group by p.area, x.blocks loop
      if (r ->> 'used')::int * 100 <> (r ->> 'all')::int * 45 or (r ->> 'ready')::int * 100 <> (r ->> 'all')::int * 25 or (r ->> 'plot')::int * 100 <> (r ->> 'all')::int * 30 then
        raise exception 'shares of % % differ %', town.country_code, town.city_id, r;
      end if;
    end loop;
    exit when town.city_id <> 'oslo' and town.population < 100000;
  end loop;

  select p.id into old from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 1 and p.role = 'plot' order by p.block, p.lot limit 1;
  said := private.city_place_refusal((select p from public.city_places p where p.id = old), 'factory');
  if said not like 'Factories: not allowed in Old town.% Try Harbour and industry.' then raise exception 'factory in old town: %', said; end if;
  if private.city_refusal('NO', 'oslo', 3, 'house', 120, 1) not like 'Houses: not allowed in Harbour and industry.%' then raise exception 'home by industry'; end if;
  select p.id into beside from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 0 and p.kind <> 'house' and p.role = 'plot'
     and exists (select 1 from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.area = 0 and q.block = p.block and q.kind = 'house') order by p.block, p.lot limit 1;
  if private.city_noise((select p from public.city_places p where p.id = beside), 'nightclub') <> 'Nightclubs: needs distance to homes, and a home is next door.' then raise exception 'nightclub beside homes'; end if;

  perform pg_temp.as_user(ann);
  perform public.city_buy(gen_random_uuid(), old);
  perform pg_temp.fails(format('select public.city_build(%L, ''factory'', 1)', old), 'zone_refused');
  perform pg_temp.fails(format('select public.city_build(%L, ''house'', 9)', old), 'zone_refused');
  perform pg_temp.fails(format('select public.city_build(%L, ''palace'', 1)', old), 'invalid_request');
  if public.city_build(old, 'house', 2) ->> 'builtKind' <> 'house' then raise exception 'a house in the old town'; end if;
  perform public.city_buy(gen_random_uuid(), beside);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    select ann, 'own.club', 'Club', name, 'Oslo', 'NO' from public.city_trades where trade = 'nightclub';
  begin
    perform public.city_use(beside, 'own.club');
    raise exception 'a nightclub beside homes was accepted';
  exception when others then
    if sqlerrm not in ('zone_refused', 'unsuitable_place') then raise; end if;
  end;

  select p.id into home from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.role = 'home' and not exists (select 1 from public.city_holds h where h.place_id = p.id) limit 1;
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', home), 'state_place');
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', home), 'state_place');
  select p.id into s1 from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.starter and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.id limit 1;
  select p.id into s2 from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.starter and p.id <> s1 and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.id limit 1;
  perform public.city_lease(gen_random_uuid(), s1);
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', s2), 'starter_used');
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', s2), 'starter_used');

  delete from public.city_holds;
  delete from private.city_fake;
  select a2.blocks into blocks from public.city_areas a2 where a2.country_code = 'NO' and a2.city_id = 'oslo' and a2.area = 4;
  perform pg_temp.as_user(boss);
  for yard in select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.role in ('firm', 'ready', 'plot') order by p.block, p.lot loop
    perform pg_temp.put(boss, yard);
  end loop;
  select count(*) into n from public.city_places where country_code = 'NO' and city_id = 'oslo' and area = 4;
  if private.city_grow('NO', 'oslo', 4) <> blocks then raise exception 'grew before the date'; end if;
  if (select grow_at from public.city_areas where country_code = 'NO' and city_id = 'oslo' and area = 4) is distinct from now() + private.game_days(28) then
    raise exception 'growth was not announced four weeks ahead';
  end if;
  if (select count(*) from public.city_places where country_code = 'NO' and city_id = 'oslo' and area = 4) <> n then raise exception 'grew before the date'; end if;
  update public.city_areas set grow_at = now() where country_code = 'NO' and city_id = 'oslo' and area = 4;
  if private.city_grow_due() <> 1 then raise exception 'the street did not come'; end if;
  if (select count(*) from public.city_places where country_code = 'NO' and city_id = 'oslo' and area = 4) <= n then raise exception 'no new places'; end if;

  for a in 0 .. 5 loop
    select private.city_border('NO', 'oslo', a) into border from public.city_cities c where c.country_code = 'NO' and c.city_id = 'oslo';
    select a2.blocks into blocks from public.city_areas a2 where a2.country_code = 'NO' and a2.city_id = 'oslo' and a2.area = a;
    perform private.city_make('NO', 'oslo', a, blocks, border);
    update public.city_areas set blocks = border, grow_at = null where country_code = 'NO' and city_id = 'oslo' and area = a;
  end loop;
  if private.city_open_next('NO') is not null or exists (select 1 from public.city_next) then raise exception 'an empty town opened the next'; end if;
  delete from public.city_holds;
  perform private.city_fill_one('NO', 'oslo');
  if private.city_occupancy('NO', 'oslo') >= 85 or private.city_open_next('NO') is not null or exists (select 1 from public.city_next) then raise exception 'game companies opened a town'; end if;
  for a in 0 .. 5 loop
    update public.city_areas set grow_at = null where country_code = 'NO' and city_id = 'oslo' and area = a;
    select private.city_grow('NO', 'oslo', a) into blocks;
    if (select grow_at from public.city_areas where country_code = 'NO' and city_id = 'oslo' and area = a) is not null then raise exception 'growth past the border'; end if;
  end loop;
  for yard in select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by private.city_hash(p.id) loop
    exit when private.city_occupancy('NO', 'oslo') >= 85;
    perform pg_temp.put(boss, yard);
  end loop;
  if private.city_open_next('NO') is not null then raise exception 'opened without notice'; end if;
  if (select city_id from public.city_next where country_code = 'NO' and opens_at = now() + private.game_days(7)) is distinct from 'bergen' then raise exception 'no seven day notice'; end if;
  if (public.city_list('NO') -> 'next' ->> 'city') <> 'bergen' then raise exception 'the list hides the next town'; end if;
  if exists (select 1 from public.city_opened where country_code = 'NO' and city_id = 'bergen') then raise exception 'opened early'; end if;
  update public.city_next set opens_at = now() where country_code = 'NO';
  if private.city_open_next('NO') is distinct from 'bergen' or private.city_open_next('NO') is not null then raise exception 'the next town did not open once'; end if;
end $$;
